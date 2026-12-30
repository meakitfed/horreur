class_name Director
extends DirectorBase
## Directeur d'événements (nœud « Director » de SurvivalGame ; décisions sur l'hôte seulement).
## Toutes les tuning.director_tick_seconds pendant la partie : photo de la situation
## (DirectorContext), budget d'intensité qui croît chaque jour, tirage pondéré parmi les
## événements éligibles (SurvivalRegistry.EVENTS : jour, nuit/jour, recharge, max par journée,
## conditions ; une condition non requise multiplie le poids), puis déclenchement dès que le budget
## couvre le coût de l'événement retenu. Escalade : budget/min, poids par jour, min_day, et rythme
## des apparitions ambiantes du PMSpawner (« ProcMonsters » de main), que le directeur pilote
## (intervalle par jour, coupé soleil levé) au lieu d'avoir un second système d'apparitions.
## Effets exécutés par les actions via spawn_proc / spawn_def / set_weather / play_sound /
## apply_effect ; le réseau passe par SurvivalSync (diffusions « dir_sound », « dir_monster »).

const NODE_NAME := &"Director"

signal fired(event: DirectorEvent, who: Node3D)

var game: SurvivalGame
var tuning: SurvivalTuning
var events: Array[DirectorEvent] = []
## Apparitions procédurales (null : cherché sous main, « ProcMonsters »).
var spawner: PMSpawner
## Météo (null : WeatherController.active).
var weather: WeatherController
## Temps de partie vu par le directeur (s) et budget d'intensité courant.
var time: float = 0.0
var budget: float = 0.0
## Événement retenu, déclenché quand le budget suffit.
var pending: DirectorEvent
## Journal : [temps, jour, id, pair visé (0 : aucun)].
var history: Array[Array] = []

var _rng := RandomNumberGenerator.new()
var _last: Dictionary[StringName, float] = {}
var _today: Dictionary[StringName, int] = {}
var _count_day: int = 0
var _tick_left: float = 0.0
var _weather_back: WeatherPreset
var _weather_until: float = INF
var _fx: DirectorFx


func _init(t: SurvivalTuning = null) -> void:
	name = NODE_NAME
	tuning = t if t != null else SurvivalRegistry.tuning()
	events.assign(SurvivalRegistry.all_lists()["EVENTS"])
	_rng.randomize()  # aléatoire de jeu de l'hôte (comme PMSpawner)
	_fx = DirectorFx.new()
	add_child(_fx)


func _ready() -> void:
	if game != null and game.sync != null:
		_fx.bind(game.sync)


## Tests : RNG fixée.
func set_seed(s: int) -> void:
	_rng.seed = s


func is_host() -> bool:
	return not is_inside_tree() or NetPeers.is_host(self)


## Nouveau monde : monstres du directeur retirés (chez tous), état remis à zéro.
func reset() -> void:
	_fx.clear_monsters()
	time = 0.0
	budget = 0.0
	pending = null
	_last.clear()
	_today.clear()
	_weather_until = INF


func _physics_process(dt: float) -> void:
	if game == null or game.cycle == null or not game.cycle.running or not is_host():
		return
	if game.run != null and game.run.is_over:
		return
	_tick_left -= dt
	if _tick_left > 0.0:
		return
	var step_dt: float = tuning.director_tick_seconds - _tick_left
	_tick_left = tuning.director_tick_seconds
	step(snapshot(), step_dt)


# --------------------------------------------------------------------------- décision

## Budget gagné par minute un jour donné.
func budget_rate(day: int) -> float:
	return tuning.director_budget_per_min + tuning.director_budget_per_min_per_day * float(maxi(day - 1, 0))


## Intervalle des apparitions ambiantes un jour donné (s).
func ambient_interval(day: int) -> float:
	var s: float = tuning.ambient_spawn_seconds * pow(tuning.ambient_spawn_day_mul, float(maxi(day - 1, 0)))
	return maxf(s, tuning.ambient_spawn_min_seconds)


## Un pas de décision (hôte) : dt secondes écoulées depuis le précédent.
func step(ctx: DirectorContext, dt: float) -> void:
	ctx.director = self
	ctx.rng = _rng
	time += dt
	budget = minf(budget + budget_rate(ctx.day) * dt / 60.0, tuning.director_budget_max)
	if ctx.day != _count_day:
		_count_day = ctx.day
		_today.clear()
	_pilot_ambient(ctx)
	if time >= _weather_until:
		_restore_weather()
	if ctx.day <= 1 and time < tuning.director_grace_seconds:
		return
	var cands: Array[Array] = candidates(ctx)
	if pending != null and not _has_event(cands, pending):
		pending = null
	if pending == null:
		pending = _pick_event(cands)
	if pending != null and budget >= pending.cost:
		var who: Node3D = _pick_target(cands, pending, ctx)
		if pending.target == DirectorEvent.Target.PLAYER and who == null:
			pending = null
			return
		fire(pending, ctx, who)


## Événements éligibles maintenant : [événement, joueur visé ou null, poids].
func candidates(ctx: DirectorContext) -> Array[Array]:
	var out: Array[Array] = []
	if ctx.players.is_empty():
		return out
	for e: DirectorEvent in events:
		if not e.allowed_at(ctx.day, ctx.sun_up) or (not tuning.proc_monsters_enabled and e.needs_proc_monsters()):
			continue
		if time - float(_last.get(e.id, -INF)) < e.cooldown:
			continue
		if e.max_per_night > 0 and int(_today.get(e.id, 0)) >= e.max_per_night:
			continue
		if e.target == DirectorEvent.Target.PLAYER:
			for p: Node3D in ctx.players:
				var w: float = e.weight_for(ctx, p)
				if w > 0.0:
					out.append([e, p, w])
		else:
			var gw: float = e.weight_for(ctx, null)
			if gw > 0.0:
				out.append([e, null, gw])
	return out


## Déclenche un événement maintenant (budget débité, recharge, journal, actions).
func fire(e: DirectorEvent, ctx: DirectorContext, who: Node3D) -> void:
	ctx.director = self
	ctx.rng = _rng
	if who == null:
		who = ctx.any_player()
	budget = maxf(budget - e.cost, 0.0)
	_last[e.id] = time
	_today[e.id] = int(_today.get(e.id, 0)) + 1
	if pending == e:
		pending = null
	var peer: int = ctx.peer_of(who) if who != null else 0
	history.append([time, ctx.day, e.id, peer])
	if tuning.director_log:
		print("[Directeur] j%d %.0fs %s -> %s (budget %.1f)" % [ctx.day, time, e.id, peer, budget])
	e.run(ctx, who)
	fired.emit(e, who)


func _has_event(cands: Array[Array], e: DirectorEvent) -> bool:
	for c: Array in cands:
		if c[0] == e:
			return true
	return false


func _pick_event(cands: Array[Array]) -> DirectorEvent:
	var total: float = 0.0
	for c: Array in cands:
		total += float(c[2])
	if total <= 0.0:
		return null
	var r: float = _rng.randf() * total
	for c: Array in cands:
		r -= float(c[2])
		if r <= 0.0:
			return c[0]
	return cands[-1][0]


func _pick_target(cands: Array[Array], e: DirectorEvent, ctx: DirectorContext) -> Node3D:
	if e.target == DirectorEvent.Target.GROUP:
		return ctx.any_player()
	var mine: Array[Array] = []
	var total: float = 0.0
	for c: Array in cands:
		if c[0] == e:
			mine.append(c)
			total += float(c[2])
	var r: float = _rng.randf() * total
	for c: Array in mine:
		r -= float(c[2])
		if r <= 0.0:
			return c[1]
	return mine[-1][1] if not mine.is_empty() else null


## Le PMSpawner suit le rythme du jour ; coupé soleil levé (sauf réglage).
func _pilot_ambient(ctx: DirectorContext) -> void:
	var s: PMSpawner = _spawner()
	if s == null:
		return
	s.auto_spawn = tuning.proc_monsters_enabled and (tuning.ambient_spawn_in_daylight or not ctx.sun_up)
	s.spawn_interval = ambient_interval(ctx.day)


# --------------------------------------------------------------------------- situation

## Photo de la situation depuis SurvivalGame (hôte).
func snapshot() -> DirectorContext:
	var ctx := DirectorContext.new()
	ctx.director = self
	ctx.rng = _rng
	if game == null:
		return ctx
	ctx.day = game.cycle.day if game.cycle != null else 1
	ctx.sun_up = game.cycle != null and game.cycle.is_sun_up()
	for s: SurvivorStats in game.all_stats():
		var p: Node3D = s.player()
		var peer: int = s.owner_peer()
		if p == null or (game.run != null and game.run.is_dead(peer)):
			continue
		ctx.players.append(p)
		ctx.peers[p] = peer
		var tags: Array[StringName] = []
		for inst: EffectInstance in s.effects.instances:
			tags.append(inst.effect.id)
			tags.append_array(inst.effect.tags)
		ctx.effects[p] = tags
		if game.shelter == null:
			continue
		var h: ProceduralHouse = game.shelter.house_at(p.global_position)
		if h != null:
			ctx.houses[p] = h
			var door: FrontDoor = game.shelter.door_of(h.house_seed)
			if door != null:
				ctx.doors[p] = door.center()
		ctx.levels[p] = game.shelter.is_protected(p)
	var w: WeatherController = _weather()
	if w != null:
		ctx.weather = w.target
	return ctx


func _spawner() -> PMSpawner:
	if spawner == null and game != null and game.get_parent() != null:
		spawner = game.get_parent().get_node_or_null(^"ProcMonsters") as PMSpawner
	return spawner


func _weather() -> WeatherController:
	return weather if weather != null else WeatherController.active


# --------------------------------------------------------------------------- effets (actions)

## Monstre procédural près d'un joueur (graine -1 : aléatoire). Rend l'id PMSpawner ou -1.
func spawn_proc(who: Node3D, distance: float, seed_value: int = -1) -> int:
	var s: PMSpawner = _spawner()
	if s == null or who == null or not tuning.proc_monsters_enabled:
		return -1
	return s.spawn_near(who, distance, seed_value)


## Monstre de base près d'un joueur, chez tous. Rend son nom ("" : impossible).
func spawn_def(def: MonsterDef, who: Node3D, distance: float) -> String:
	if who == null:
		return ""
	var pos: Vector3 = who.global_position
	var s: PMSpawner = _spawner()
	var found: Array = [false]
	if s != null and s.pm_world != null:
		found = PMSpawnPoint.find(s.pm_world, pos, distance, _rng)
	if found[0]:
		pos = found[1]
	else:
		var a: float = _rng.randf() * TAU
		pos += Vector3(cos(a), 0.0, sin(a)) * distance
	var to: Vector3 = who.global_position - pos
	return _fx.spawn_def(def, pos, atan2(to.x, to.z))


## Intempérie : preset en `transition` s ; retour à la météo d'avant après `duration` s (0 : reste).
func set_weather(preset: WeatherPreset, transition: float, duration: float) -> void:
	var w: WeatherController = _weather()
	if w == null or preset == null:
		return
	if _weather_until == INF and w.target != null:
		_weather_back = w.target
	w.set_preset(preset, transition)
	_weather_until = time + duration if duration > 0.0 else INF
	if duration <= 0.0:
		_weather_back = null


func _restore_weather() -> void:
	_weather_until = INF
	var w: WeatherController = _weather()
	if w != null and _weather_back != null:
		w.set_preset(_weather_back)
	_weather_back = null


## Son positionné joué chez tous.
func play_sound(stream: AudioStream, pos: Vector3, repeats: int, interval: float, volume_db: float, pitch: float) -> void:
	_fx.play_sound(stream, pos, repeats, interval, volume_db, pitch)


## Effet (id du registre) sur un joueur (hôte).
func apply_effect(who: Node3D, effect_id: StringName, stacks: int) -> void:
	var s: SurvivorStats = SurvivorStats.of(who) if who != null else null
	if s != null and effect_id != &"":
		s.apply_effect(effect_id, stacks)


## Nombre de monstres de base créés par le directeur et encore là.
func def_monster_count() -> int:
	return _fx.monster_count()
