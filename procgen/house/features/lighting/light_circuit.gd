class_name LightCircuit
extends RefCounted
## Un circuit d'éclairage d'une maison : ses luminaires, son interrupteur (mural, ou porté par le
## luminaire), son comportement (LightBehaviour) et son état.
## Décidé par la feature lighting (plan) et publié dans le HouseContext (&"lighting/circuits").
## L'état (interrupteur, ampoule grillée...) vit ici et non dans les nœuds : il survit au
## déchargement du détail streamé (on retrouve la lumière comme on l'a laissée).
## Repère : celui de la maison.

## Un luminaire posé.
class Fixture:
	var arch: LightFixture
	## Ancrage du modèle (repère de la maison) : origine au point de fixation, Y vers le haut,
	## Z vers la pièce pour une applique.
	var xf := Transform3D.IDENTITY
	## Longueur du fil ou de la tige (modèles procéduraux suspendus).
	var drop: float = 0.0
	## Position de la source lumineuse (repère de la maison).
	var light_pos := Vector3.ZERO
	## Lampe posée sur un meuble : position résolue au chargement du détail (plateaux du mobilier).
	var placed: bool = true
	## Variante de couleur et d'énergie propre à l'ampoule.
	var color := Color.WHITE
	var energy: float = 1.0


## Un interrupteur mural.
class Switch:
	var style: LightSwitchStyle
	## Centre de la plaque, posée sur la face du mur ; Z du repère = normale du mur vers la pièce.
	var xf := Transform3D.IDENTITY
	## Gaine apparente jusqu'au plafond : hauteur du plafond (NAN = pas de gaine).
	var conduit_top: float = NAN
	## Ouverture (porte, passage) près de laquelle il est posé.
	var opening: HousePlan.Opening


var id: int = 0
var level: int = 0
## Pièce : id dans le niveau et uid dans la maison.
var room: int = -1
var room_uid: int = -1
## &"main" (éclairage de la pièce, interrupteur mural) ou &"lamp" (lampe à son interrupteur).
var role: StringName = &"main"
var behaviour: LightBehaviour
var fixtures: Array[Fixture] = []
## null si l'interrupteur est porté par le luminaire (lampe, douille à tirette).
var wall_switch: Switch
## Graine propre au circuit (aléatoire du comportement à l'exécution, reproductible).
var circuit_seed: int = 0

# --- État ----------------------------------------------------------------------------------
## Position de l'interrupteur (allumé = vrai). Tout est éteint au départ.
var on: bool = false
## Ampoule grillée (après un claquement) : plus rien ne s'allume.
var broken: bool = false
## Nombre de manœuvres de l'interrupteur.
var presses: int = 0
## Niveau courant (0 = noir, 1 = plein régime) et temps depuis l'allumage.
var level_now: float = 0.0
var t: float = 0.0

# --- Exécution du comportement (LightBehaviour.start / advance) ----------------------------
var rng := RandomNumberGenerator.new()
var program := PackedVector2Array()
var program_end: float = 0.0
var cue_times := PackedFloat32Array()
var cue_names: Array[StringName] = []
var pending_cues: Array[StringName] = []
var die_at: float = INF
var off_at: float = INF
var no_light: bool = false
## Éteint tout seul (l'interrupteur reste sur « allumé »).
var dark: bool = false
var flick: float = 1.0
var flick_target: float = 1.0
var flick_timer: float = 0.0
var drop_left: float = 0.0


## Manœuvre l'interrupteur. Renvoie le nouvel état.
func toggle() -> bool:
	set_on(not on)
	return on


func set_on(value: bool) -> void:
	if value == on:
		return
	on = value
	presses += 1
	t = 0.0
	dark = false
	pending_cues.clear()
	flick = 1.0
	flick_target = 1.0
	flick_timer = 0.0
	drop_left = 0.0
	if on:
		rng.seed = hash("%d/%d" % [circuit_seed, presses]) & 0x7fffffff
		behaviour.start(self)
	else:
		no_light = true


## Avance de dt secondes ; renvoie le niveau (0 si éteint). Indices sonores : pending_cues.
func advance(dt: float) -> float:
	if not on:
		level_now = 0.0
		return 0.0
	level_now = behaviour.advance(self, dt)
	return level_now


## Vrai tant que le circuit a besoin d'être mis à jour à chaque image.
func is_animated() -> bool:
	return on and not no_light and not dark


func add_cue(at: float, cue: StringName) -> void:
	cue_times.append(at)
	cue_names.append(cue)


## Ajoute à pending_cues les indices du programme compris dans ]t0, t1].
func fire_cues(t0: float, t1: float) -> void:
	for i: int in cue_times.size():
		var ct: float = cue_times[i]
		if (ct > t0 or (t0 == 0.0 and ct == 0.0 and t1 > 0.0)) and ct <= t1:
			pending_cues.append(cue_names[i])


## Niveau du programme d'allumage à l'instant at (interpolation linéaire, sauts aux clés égales).
func program_level(at: float) -> float:
	var n: int = program.size()
	if n == 0:
		return 0.0
	if at <= program[0].x:
		return program[0].y
	for i: int in range(1, n):
		var b: Vector2 = program[i]
		if at < b.x:
			var a: Vector2 = program[i - 1]
			return lerpf(a.y, b.y, (at - a.x) / maxf(b.x - a.x, 0.0001))
	return program[n - 1].y


## Luminaire qui porte l'interrupteur (lampe, tirette) : le premier.
func owns_switch() -> bool:
	return wall_switch == null


## Empreinte texte (tests de déterminisme).
func describe() -> String:
	var parts: PackedStringArray = ["%d L%d R%d %s %s" % [id, level, room, role, behaviour.id]]
	for f: Fixture in fixtures:
		parts.append("%s %s %s" % [f.arch.id, f.xf.origin.snapped(Vector3.ONE * 0.001), f.placed])
	if wall_switch != null:
		parts.append("sw %s %s" % [wall_switch.style.id, wall_switch.xf.origin.snapped(Vector3.ONE * 0.001)])
	return " ".join(parts)
