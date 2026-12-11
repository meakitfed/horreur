class_name LightBehaviour
extends Archetype
## Comportement d'un circuit électrique (archétype) : ce que fait la lumière quand on l'allume.
## Tiré une fois par circuit (feature lighting), selon l'état de la maison : poids `weight` pour
## une installation saine (santé 1), `weight_bad` pour une installation ruinée (santé 0),
## interpolé entre les deux.
## La version de base est paramétrique et couvre : retard, montée lente, clignotements au
## démarrage, amorçages de néon, scintillement, coupures, bourdonnement, grésillement, faible
## intensité teintée, ampoule qui claque, extinction spontanée, circuit mort.
## Ajouter un comportement = 1 fichier .tres dans archetypes/lighting/behaviours/ + 1 ligne dans
## LightingRegistry.BEHAVIOURS. Pour une mécanique nouvelle : un script qui étend LightBehaviour
## et surcharge start() et/ou advance(), référencé par le .tres.
##
## Indices sonores émis (cues) : &"pop" (claquement), &"tink" (tintement d'amorçage de néon),
## &"crackle" (grésillement), &"flick" (petit clic de contact).

## Poids de tirage pour une installation ruinée (santé 0) ; `weight` vaut pour la santé 1.
@export var weight_bad: float = 1.0
## Types de luminaires acceptés (LightFixture.kind : bulb, tube, pendant...) ; vide = tous.
@export var kinds: PackedStringArray = PackedStringArray()
## Types de luminaires exclus.
@export var exclude_kinds: PackedStringArray = PackedStringArray()

@export_group("Allumage")
## Circuit mort : l'interrupteur claque, rien ne s'allume.
@export var dead: bool = false
## Délai avant la première lueur (s), tiré dans l'intervalle.
@export var start_delay: Vector2 = Vector2.ZERO
## Montée jusqu'au plein régime (s), tirée dans l'intervalle (filament froid, ballast fatigué).
@export var warmup: Vector2 = Vector2.ZERO
## Niveau au début de la montée.
@export var warmup_from: float = 0.0
## Clignotements avant stabilisation (nombre tiré).
@export var start_flickers: Vector2i = Vector2i.ZERO
## Amorçages ratés d'un tube (flash + tintement), nombre tiré.
@export var strikes: Vector2i = Vector2i.ZERO

@export_group("Régime")
## Intensité (multiplie l'énergie du luminaire) et teinte (multiplie sa couleur).
@export var energy_scale: float = 1.0
@export var tint: Color = Color.WHITE
## Scintillement continu : amplitude (0..1) et fréquence des changements (Hz).
@export_range(0.0, 1.0) var flicker: float = 0.0
@export var flicker_rate: float = 9.0
## Coupures brèves : nombre moyen par seconde, durée (s).
@export var dropout_rate: float = 0.0
@export var dropout_length: Vector2 = Vector2(0.04, 0.18)
## Bourdonnement (volume relatif 0..1) et grésillements par seconde.
@export_range(0.0, 1.0) var buzz: float = 0.0
@export var crackle_rate: float = 0.0

@export_group("Pannes")
## Probabilité que l'ampoule claque à cet allumage (elle reste grillée ensuite).
@export_range(0.0, 1.0) var burnout_chance: float = 0.0
## Délai avant le claquement, après la fin de l'allumage (s).
@export var burnout_delay: Vector2 = Vector2(0.3, 3.0)
## Extinction spontanée au bout de (s) après l'allumage ; (0, 0) = jamais.
@export var auto_off: Vector2 = Vector2.ZERO


## Poids pour une santé (0 ruinée .. 1 saine) et un type de luminaire (0 si non accepté).
func weight_for(health: float, kind: StringName) -> float:
	if not kinds.is_empty() and not kinds.has(String(kind)):
		return 0.0
	if exclude_kinds.has(String(kind)):
		return 0.0
	return maxf(lerpf(weight_bad, weight, clampf(health, 0.0, 1.0)), 0.0)


## Prépare un allumage : programme de niveaux (c.program, clés (t, niveau), interpolées ; deux
## clés au même t = saut), indices sonores (c.cue_times / c.cue_names), claquement (c.die_at),
## extinction spontanée (c.off_at). Le temps c.t repart de 0.
func start(c: LightCircuit) -> void:
	var rng: RandomNumberGenerator = c.rng
	c.program = PackedVector2Array([Vector2(0.0, 0.0)])
	c.cue_times = PackedFloat32Array()
	c.cue_names = []
	c.die_at = INF
	c.off_at = INF
	if dead or c.broken:
		c.program_end = 0.0
		c.no_light = true
		return
	c.no_light = false
	var t: float = rng.randf_range(start_delay.x, start_delay.y)
	_key(c, t, 0.0)
	# Amorçages ratés (tube) : éclair bref, tintement du starter, retour au noir.
	for i: int in rng.randi_range(strikes.x, strikes.y):
		var peak: float = rng.randf_range(0.35, 1.0)
		var hold: float = rng.randf_range(0.03, 0.14)
		c.add_cue(t, &"tink")
		_key(c, t, peak)
		_key(c, t + hold, peak * rng.randf_range(0.6, 1.0))
		_key(c, t + hold, 0.0)
		t += hold + rng.randf_range(0.18, 0.75)
		_key(c, t, 0.0)
	# Clignotements au démarrage.
	for i: int in rng.randi_range(start_flickers.x, start_flickers.y):
		var on_len: float = rng.randf_range(0.03, 0.22)
		var lvl: float = rng.randf_range(0.5, 1.0)
		c.add_cue(t, &"flick")
		_key(c, t, lvl)
		_key(c, t + on_len, lvl)
		_key(c, t + on_len, 0.0)
		t += on_len + rng.randf_range(0.04, 0.3)
		_key(c, t, 0.0)
	if strikes.y > 0:
		c.add_cue(t, &"tink")
	# Montée jusqu'au plein régime.
	var w: float = rng.randf_range(warmup.x, warmup.y)
	_key(c, t, warmup_from if w > 0.0 else 1.0)
	t += w
	_key(c, t, 1.0)
	c.program_end = t
	if burnout_chance > 0.0 and rng.randf() < burnout_chance:
		c.die_at = t + rng.randf_range(burnout_delay.x, burnout_delay.y)
	if auto_off.y > 0.0:
		c.off_at = t + rng.randf_range(auto_off.x, auto_off.y)


## Avance le circuit allumé de dt secondes et renvoie son niveau (0..~1.5, avant energy_scale).
## Les indices sonores à jouer sont ajoutés à c.pending_cues.
func advance(c: LightCircuit, dt: float) -> float:
	var t0: float = c.t
	c.t += dt
	var t: float = c.t
	c.fire_cues(t0, t)
	if c.no_light or c.dark:
		return 0.0
	# Claquement : surtension brève puis noir définitif.
	if t >= c.die_at:
		if t0 < c.die_at:
			c.pending_cues.append(&"pop")
		if t < c.die_at + 0.06:
			return 1.6
		c.broken = true
		c.no_light = true
		return 0.0
	# Extinction spontanée : quelques hoquets, puis plus rien.
	if t >= c.off_at:
		var k: float = t - c.off_at
		if k > 0.7:
			c.dark = true
			return 0.0
		return (1.0 - k / 0.7) * (0.6 + 0.4 * sin(k * 55.0))
	if t < c.program_end:
		return c.program_level(t)
	var lvl: float = 1.0
	var rng: RandomNumberGenerator = c.rng
	if flicker > 0.0:
		c.flick_timer -= dt
		if c.flick_timer <= 0.0:
			c.flick_timer = rng.randf_range(0.5, 1.5) / maxf(flicker_rate, 0.1)
			c.flick_target = 1.0 - flicker * pow(rng.randf(), 2.0)
		c.flick = lerpf(c.flick, c.flick_target, clampf(dt * flicker_rate * 2.5, 0.0, 1.0))
		lvl *= c.flick
	if dropout_rate > 0.0:
		if c.drop_left > 0.0:
			c.drop_left -= dt
			lvl *= 0.04
		elif rng.randf() < dropout_rate * dt:
			c.drop_left = rng.randf_range(dropout_length.x, dropout_length.y)
			c.pending_cues.append(&"flick")
	if crackle_rate > 0.0 and rng.randf() < crackle_rate * dt:
		c.pending_cues.append(&"crackle")
		lvl *= rng.randf_range(0.55, 0.85)
	return lvl


func _key(c: LightCircuit, t: float, lvl: float) -> void:
	c.program.append(Vector2(t, lvl))
