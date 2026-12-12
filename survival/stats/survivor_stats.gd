class_name SurvivorStats
extends Node
## Statistiques d'un survivant (nœud « SurvivorStats » sous Players/<id>, chez tous).
## Hôte = autorité : effets (EffectStack), santé, satiété, fatigue, endurance ; il résout le profil
## (PerceptionProfile) que SurvivalSync envoie au propriétaire. Chez le propriétaire client, profil et
## valeurs vitales sont ceux reçus (apply_remote) ; chez les autres, ce nœud reste inerte.
## Endurance : l'hôte déduit la course de la vitesse du joueur (même pour un joueur distant) ;
## à bout de souffle, plus de course jusqu'à tuning.stamina_recover_fraction.

signal profile_changed(profile: PerceptionProfile)
signal vitals_changed
## Liste des effets actifs (ids ou piles) modifiée (hôte, et propriétaire client à la réception).
signal effects_changed

const NODE_NAME: StringName = &"SurvivorStats"

var tuning: SurvivalTuning
var effects: EffectStack = EffectStack.new()
var profile: PerceptionProfile = PerceptionProfile.new()
var health: float = 100.0
var satiety: float = 100.0
var fatigue: float = 0.0
var stamina: float = 100.0
## Hôte : profil ou valeurs vitales modifiés depuis le dernier envoi (lu par SurvivalSync).
var profile_dirty: bool = true
var vitals_dirty: bool = true

var _exhausted: bool = false
var _since_sprint: float = 999.0
var _sent_vitals: PackedFloat32Array = PackedFloat32Array()
var _badge_sig: String = ""
## Propriétaire client : effets reçus de l'hôte et instant de réception (s).
var _remote_badges: Array = []
var _remote_at: float = 0.0
var _remote_cap: float = -1.0


## Stats du joueur donné (null s'il n'en a pas encore).
static func of(player: Node) -> SurvivorStats:
	return player.get_node_or_null(NodePath(String(NODE_NAME))) as SurvivorStats if player != null else null


func _init(t: SurvivalTuning = null) -> void:
	name = NODE_NAME
	tuning = t if t != null else SurvivalRegistry.tuning()
	health = tuning.max_health
	satiety = tuning.max_satiety
	stamina = tuning.max_stamina


## Le joueur (parent) : CharacterBody3D de player.gd.
func player() -> CharacterBody3D:
	return get_parent() as CharacterBody3D


## Id du pair propriétaire (nom du nœud joueur).
func owner_peer() -> int:
	var p: Node = get_parent()
	return int(String(p.name)) if p != null and String(p.name).is_valid_int() else 1


func is_host() -> bool:
	return NetPeers.is_host(self)


# --------------------------------------------------------------------------- API hôte

## Hôte : applique un effet (id du registre ou StatusEffect). Renvoie l'instance, null si refusé.
func apply_effect(effect: Variant, count: int = 1) -> EffectInstance:
	if not is_host():
		return null
	var def: StatusEffect = effect as StatusEffect if effect is StatusEffect else SurvivalRegistry.effect(StringName(str(effect)))
	if def == null:
		push_warning("Effet inconnu : %s" % str(effect))
		return null
	var before: Array[EffectInstance] = effects.instances.duplicate()
	var inst: EffectInstance = effects.apply(def, count)
	if inst != null and inst.behavior != null and not before.has(inst):
		inst.behavior.on_apply(self, inst)
	_refresh_profile()
	return inst


## Hôte : retire un effet (descente progressive sauf immediate).
func remove_effect(id: StringName, immediate: bool = false) -> void:
	if is_host():
		effects.remove(id, immediate)
		_refresh_profile()


func remove_effects_tagged(tag: StringName, immediate: bool = false) -> void:
	if is_host():
		effects.remove_tag(tag, immediate)
		_refresh_profile()


func stat(stat_id: StringName) -> float:
	return effects.resolve_stat(stat_id)


## Endurance maximale (chez le propriétaire client : celle reçue de l'hôte).
func stamina_cap() -> float:
	if _remote_cap > 0.0 and not is_host():
		return _remote_cap
	return tuning.max_stamina * stat(Stat.STAMINA_MAX)


func add_health(delta: float) -> void:
	health = clampf(health + delta, 0.0, tuning.max_health)


func add_satiety(delta: float) -> void:
	satiety = clampf(satiety + delta, 0.0, tuning.max_satiety)


func add_fatigue(delta: float) -> void:
	fatigue = clampf(fatigue + delta, 0.0, tuning.max_fatigue)


func is_exhausted() -> bool:
	return _exhausted


# --------------------------------------------------------------------------- simulation (hôte)

func _physics_process(dt: float) -> void:
	if not is_host():
		return
	var gone: Array[EffectInstance] = effects.tick(dt)
	for inst: EffectInstance in gone:
		if inst.behavior != null:
			inst.behavior.on_remove(self, inst)
	for inst: EffectInstance in effects.instances:
		if inst.behavior != null:
			inst.behavior.tick(self, inst, dt)
	_tick_stamina(dt)
	_tick_hunger(dt)
	add_health(stat(Stat.HEALTH_REGEN) * dt)
	_refresh_profile()
	_check_vitals()


func _tick_stamina(dt: float) -> void:
	var cap: float = stamina_cap()
	if is_sprinting():
		stamina -= tuning.sprint_stamina_per_s * dt
		_since_sprint = 0.0
	else:
		_since_sprint += dt
		if _since_sprint >= tuning.stamina_regen_delay:
			stamina += tuning.stamina_regen_per_s * stat(Stat.STAMINA_REGEN) * dt
	stamina = clampf(stamina, 0.0, cap)
	if stamina <= 0.0:
		_exhausted = true
	elif _exhausted and stamina >= cap * tuning.stamina_recover_fraction:
		_exhausted = false


## Faim : la satiété baisse (× hunger_rate) ; à 0, famine : perte de PV (tuning.starving_dps).
## Le multiplicateur de fatigue de la famine (starving_fatigue_mul) s'applique avec la fatigue.
func _tick_hunger(dt: float) -> void:
	add_satiety(-tuning.hunger_per_min / 60.0 * stat(Stat.HUNGER_RATE) * dt)
	if is_starving():
		add_health(-tuning.starving_dps * dt)


func is_starving() -> bool:
	return satiety <= 0.0


## Vrai si le joueur court (déduit de sa vitesse horizontale, valable pour un joueur distant).
func is_sprinting() -> bool:
	var p: CharacterBody3D = player()
	if p == null or not ("walk_speed" in p):
		return false
	var move: float = stat(Stat.MOVE_MUL)
	var walk: float = float(p.get(&"walk_speed")) * move
	var sprint: float = float(p.get(&"sprint_speed")) * move * stat(Stat.SPRINT_MUL)
	if sprint <= walk * 1.05:
		return false
	return Vector2(p.velocity.x, p.velocity.z).length() > (walk + sprint) * 0.5


func _refresh_profile() -> void:
	var p: PerceptionProfile = effects.resolve_profile()
	if _exhausted:
		p.values[Stat.CAN_SPRINT] = 0.0
	if not p.is_equal_approx_to(profile):
		profile = p
		profile_dirty = true
		profile_changed.emit(profile)
	var sig: String = str(effect_badges(effects).map(func(b: Array) -> String: return "%s:%d" % [b[0], b[1]]))
	if sig != _badge_sig:
		_badge_sig = sig
		profile_dirty = true
		effects_changed.emit()


## Effets actifs à afficher : [[id, piles, temps restant (s) ou -1 = jusqu'au retrait, nom,
## maladie (bool), teinte], ...] (les effets sans nom sont omis).
## Hôte : depuis la pile d'effets ; propriétaire client : reçus de l'hôte, temps décompté.
func badges() -> Array:
	if is_host():
		return effect_badges(effects)
	var dt: float = Time.get_ticks_msec() / 1000.0 - _remote_at
	var out: Array = []
	for b: Array in _remote_badges:
		var left: float = float(b[2])
		var row: Array = b.duplicate()
		row[2] = maxf(left - dt, 0.0) if left >= 0.0 else -1.0
		out.append(row)
	return out


## Effets d'une pile, regroupés par id (instances indépendantes additionnées), hors retraits.
static func effect_badges(stack: EffectStack) -> Array:
	var by_id: Dictionary[StringName, Array] = {}
	var out: Array = []
	for inst: EffectInstance in stack.instances:
		if inst.removing or inst.effect == null or inst.effect.name == "":
			continue
		var left: float = inst.remaining if inst.remaining < INF else -1.0
		var id: StringName = inst.effect.id
		if not by_id.has(id):
			var e: StatusEffect = inst.effect
			by_id[id] = [id, inst.stacks, left, e.name, e.tags.has(DiseaseDef.TAG), e.tint_color]
			out.append(by_id[id])
			continue
		var b: Array = by_id[id]
		b[1] = int(b[1]) + inst.stacks
		b[2] = -1.0 if float(b[2]) < 0.0 or left < 0.0 else maxf(float(b[2]), left)
	return out


func vitals() -> PackedFloat32Array:
	return PackedFloat32Array([health, satiety, fatigue, stamina, stamina_cap()])


func _check_vitals() -> void:
	if vitals_dirty:
		return
	var v: PackedFloat32Array = vitals()
	var moved: bool = _sent_vitals.size() != v.size()
	for i: int in mini(v.size(), _sent_vitals.size()):
		moved = moved or absf(v[i] - _sent_vitals[i]) >= 0.5
	if moved:
		vitals_dirty = true
		vitals_changed.emit()


## Hôte : les valeurs vitales viennent d'être envoyées.
func mark_vitals_sent() -> void:
	_sent_vitals = vitals()
	vitals_dirty = false


# --------------------------------------------------------------------------- propriétaire client

## Client propriétaire : profil et valeurs vitales reçus de l'hôte.
func apply_remote(profile_data: PackedFloat32Array, vitals_data: PackedFloat32Array, badge_data: Array = []) -> void:
	_remote_badges = badge_data
	_remote_at = Time.get_ticks_msec() / 1000.0
	effects_changed.emit()
	if not profile_data.is_empty():
		var p: PerceptionProfile = PerceptionProfile.from_packed(profile_data)
		if not p.is_equal_approx_to(profile):
			profile = p
			profile_changed.emit(profile)
	if vitals_data.size() >= 4:
		health = vitals_data[0]
		satiety = vitals_data[1]
		fatigue = vitals_data[2]
		stamina = vitals_data[3]
		if vitals_data.size() >= 5:
			_remote_cap = vitals_data[4]
		vitals_changed.emit()
