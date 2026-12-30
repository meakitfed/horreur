extends TestCase
## Directeur d'événements (RNG fixée, situation remplie à la main) : conditions (isolé dans une
## maison, météo, abri, effet), événement ciblé sur le joueur isolé avec un monstre filtré sur ses
## gènes, recharge et max par journée, rien hors allow_day le jour (et l'inverse), escalade mesurable
## du jour 2 au jour 7 (nombre d'événements, budget, rythme des apparitions ambiantes), pilotage du
## PMSpawner, intempérie appliquée puis retirée, son à la porte, monstre de base créé puis retiré.

const ENV: Environment = preload("res://env/environment.tres")
const STORM: WeatherPreset = preload("res://weather/presets/thunderstorm.tres")


## PMSpawner factice : enregistre les demandes d'apparition (hors arbre : pas de réseau).
class FakeSpawner extends PMSpawner:
	var calls: Array[Array] = []

	func spawn_near(target: Node3D, distance: float = SPAWN_DISTANCE, seed_value: int = -1) -> int:
		calls.append([target, distance, seed_value])
		return calls.size()


var _root: Node3D
var _a: Node3D
var _b: Node3D
var _c: Node3D
var _house: Node3D


func run(tree: SceneTree) -> void:
	_root = Node3D.new()
	tree.root.add_child(_root)
	_a = _node("A", Vector3.ZERO)
	_b = _node("B", Vector3(5, 0, 0))
	_c = _node("C", Vector3(60, 0, 0))
	_house = _node("Maison", Vector3(60, 0, 0))
	_check_conditions()
	_check_isolated_target()
	_check_day_night()
	_check_proc_disabled()
	_check_escalation()
	await _check_weather(tree)
	await _check_def_monster(tree)
	_root.queue_free()
	await tree.process_frame


func _check_proc_disabled() -> void:
	var t: SurvivalTuning = SurvivalRegistry.tuning().duplicate()
	t.proc_monsters_enabled = false
	var d := Director.new(t)
	var fake := FakeSpawner.new()
	d.spawner = fake
	var ctx: DirectorContext = _ctx(7, false)
	d.step(ctx, 1.0)
	check(not fake.auto_spawn, "apparitions ambiantes actives malgré le réglage")
	for c: Array in d.candidates(ctx):
		check(not (c[0] as DirectorEvent).needs_proc_monsters(), "événement à monstres procéduraux proposé")
	check(d.spawn_proc(_a, 20.0) == -1 and fake.calls.is_empty(), "monstre procédural créé malgré le réglage")
	fake.free()
	d.free()


func _node(n: String, pos: Vector3) -> Node3D:
	var p := Node3D.new()
	p.name = n
	_root.add_child(p)
	p.global_position = pos
	return p


## Situation : A et B ensemble, C seul à 55 m dans une maison sûre barricadée (porte connue).
func _ctx(day: int, sun_up: bool) -> DirectorContext:
	var ctx := DirectorContext.new()
	ctx.day = day
	ctx.sun_up = sun_up
	ctx.players = [_a, _b, _c]
	ctx.peers = {_a: 1, _b: 2, _c: 3}
	ctx.houses = {_c: _house}
	ctx.levels = {_c: ShelterQuery.Level.ABRI}
	ctx.doors = {_c: Vector3(58, 0, 0)}
	return ctx


func _director(day_events: Array[DirectorEvent], s: int = 7) -> Director:
	var t: SurvivalTuning = SurvivalRegistry.tuning().duplicate()
	t.proc_monsters_enabled = true
	t.director_grace_seconds = 0.0
	var d := Director.new(t)
	d.events = day_events
	d.set_seed(s)
	d.spawner = FakeSpawner.new()
	_root.add_child(d)
	return d


func _free(d: Director) -> void:
	d.spawner.free()
	d.queue_free()


## n pas de 2 s.
func _steps(d: Director, ctx_day: int, sun_up: bool, n: int) -> void:
	for i: int in n:
		d.step(_ctx(ctx_day, sun_up), 2.0)


# --------------------------------------------------------------------------- conditions

func _check_conditions() -> void:
	var ctx := _ctx(3, false)
	var iso := PlayerIsolatedCondition.new()
	iso.distance = 30.0
	iso.in_house = true
	check(iso.check(ctx, _c) and not iso.check(ctx, _a) and not iso.check(ctx, null), "isolé dans une maison : seul C")
	var solo := DirectorContext.new()
	solo.players = [_c]
	solo.houses = {_c: _house}
	check(not iso.check(solo, _c), "seul en vie : pas « isolé du groupe »")
	ctx.houses.clear()
	check(not iso.check(ctx, _c), "isolé dehors : refusé avec in_house")
	iso.in_house = false
	check(iso.check(ctx, _c), "isolé dehors : accepté sans in_house")
	var night := IsNightCondition.new()
	check(night.check(_ctx(1, false), null) and not night.check(_ctx(1, true), null), "IsNight")
	night.negate = true
	check(night.check(_ctx(1, true), null), "IsNight inversé = soleil levé")
	var storm := WeatherIsCondition.new()
	storm.presets = [STORM]
	var wctx := _ctx(2, false)
	check(not storm.check(wctx, null), "WeatherIs sans météo")
	wctx.weather = STORM
	check(storm.check(wctx, null), "WeatherIs orage")
	var shelter := PlayerShelteredCondition.new()
	check(shelter.check(_ctx(1, true), _c) and not shelter.check(_ctx(1, true), _a), "PlayerSheltered (ABRI)")
	var day4 := DayAtLeastCondition.new()
	day4.day = 4
	check(day4.check(_ctx(4, false), null) and not day4.check(_ctx(3, false), null), "DayAtLeast")
	var eff := PlayerHasEffectCondition.new()
	eff.effect = &"maladie"
	var ectx := _ctx(1, false)
	ectx.effects = {_a: [&"salmonelle/1", &"maladie"]}
	check(eff.check(ectx, _a) and not eff.check(ectx, _b), "PlayerHasEffect")
	# Bonus de poids : la vague est plus probable sous l'orage.
	var vague: DirectorEvent = SurvivalRegistry.event(&"vague")
	var calm: float = vague.weight_for(_ctx(5, false), null)
	var sctx := _ctx(5, false)
	sctx.weather = STORM
	check(calm > 0.0 and vague.weight_for(sctx, null) > calm * 2.0, "bonus d'orage sur la vague : %.2f / %.2f" % [calm, vague.weight_for(sctx, null)])


# --------------------------------------------------------------------------- isolé, recharge

func _check_isolated_target() -> void:
	var ev: DirectorEvent = SurvivalRegistry.event(&"rodeur_isole")
	var d := _director([ev])
	var fake: FakeSpawner = d.spawner as FakeSpawner
	_steps(d, 1, false, 120)
	check(d.history.is_empty(), "rôdeur au jour 1 (min_day 2)")
	var waited: int = 0
	while d.history.is_empty() and waited < 200:
		_steps(d, 2, false, 1)
		waited += 1
	check(d.history.size() == 1, "rôdeur jamais déclenché au jour 2")
	if d.history.size() >= 1:
		check(int(d.history[0][3]) == 3, "rôdeur ciblé sur le pair %d (3, isolé, attendu)" % int(d.history[0][3]))
	check(fake.calls.size() == 1, "rôdeur : %d apparition(s)" % fake.calls.size())
	if fake.calls.size() == 1:
		check(fake.calls[0][0] == _c and is_equal_approx(float(fake.calls[0][1]), 15.0), "rôdeur : près de C à 15 m")
		var spawn: SpawnProcMonsterAction = ev.actions[0] as SpawnProcMonsterAction
		var s: int = int(fake.calls[0][2])
		check(s >= 0 and spawn.genome_miss(PMGenome.from_seed(s)) == 0.0, "rôdeur : graine hors du filtre de gènes (%d)" % s)
	# Recharge (150 s) : rien pendant 140 s, puis de nouveau ; au plus 3 par journée.
	_steps(d, 2, false, 70)
	check(d.history.size() == 1, "rôdeur rejoué pendant la recharge")
	_steps(d, 2, false, 600)
	check(d.history.size() == 3, "max_per_night : %d rôdeurs au jour 2 (3 attendus)" % d.history.size())
	_steps(d, 3, false, 150)
	check(d.history.size() > 3, "nouvelle journée : compteur remis à zéro")
	# Plus personne d'isolé : plus de rôdeur.
	var n: int = d.history.size()
	_c.global_position = Vector3(10, 0, 0)
	_steps(d, 4, false, 300)
	check(d.history.size() == n, "rôdeur sans joueur isolé")
	_c.global_position = Vector3(60, 0, 0)
	_free(d)


# --------------------------------------------------------------------------- jour / nuit

func _check_day_night() -> void:
	var d := _director(SurvivalRegistry.EVENTS)
	_steps(d, 5, true, 150)  # 5 min de jour
	var ids: Dictionary = {}
	for h: Array in d.history:
		ids[h[2]] = true
	check(ids.keys() == [&"bruit_porte"], "le jour, seuls les événements allow_day : %s" % [ids.keys()])
	check(not d.history.is_empty() and int(d.history[0][3]) == 3, "bruit à la porte : vise le joueur à l'abri")
	var sounds: int = 0
	for c: Node in d.get_node("Fx").get_children():
		if c is AudioStreamPlayer3D:
			sounds += 1
			check((c as Node3D).global_position.distance_to(Vector3(58, 1.2, 0)) < 0.01, "son ailleurs que sur la porte")
	check(sounds >= 1, "aucun son joué à la porte")
	var fake: FakeSpawner = d.spawner as FakeSpawner
	check(not fake.auto_spawn, "apparitions ambiantes non coupées soleil levé")
	var before: int = d.history.size()
	_steps(d, 5, false, 150)
	var night_door: int = 0
	for i: int in range(before, d.history.size()):
		if d.history[i][2] == &"bruit_porte":
			night_door += 1
	check(night_door == 0, "bruit à la porte la nuit (allow_night faux)")
	check(fake.auto_spawn and is_equal_approx(fake.spawn_interval, d.ambient_interval(5)), "apparitions ambiantes non relancées la nuit")
	_free(d)


# --------------------------------------------------------------------------- escalade

func _count(day: int) -> Array[int]:
	var d := _director(SurvivalRegistry.EVENTS, 11)
	_steps(d, day, false, 300)  # 10 min de nuit
	var spawns: int = (d.spawner as FakeSpawner).calls.size()
	var out: Array[int] = [d.history.size(), spawns]
	_free(d)
	return out


func _check_escalation() -> void:
	var d2: Array[int] = _count(2)
	var d7: Array[int] = _count(7)
	print("escalade : jour 2 -> %d événements, %d monstres ; jour 7 -> %d événements, %d monstres" % [d2[0], d2[1], d7[0], d7[1]])
	check(d7[0] > d2[0] and d7[1] > d2[1], "pas d'escalade du jour 2 au jour 7 : %s / %s" % [d2, d7])
	var d := Director.new()
	check(d.budget_rate(7) > d.budget_rate(1), "budget par minute non croissant")
	check(is_equal_approx(d.ambient_interval(1), 30.0) and d.ambient_interval(7) < 20.0, "rythme ambiant : %.1f s / %.1f s" % [d.ambient_interval(1), d.ambient_interval(7)])
	d.free()


# --------------------------------------------------------------------------- météo

func _check_weather(tree: SceneTree) -> void:
	var holder := Node3D.new()
	var world_env := WorldEnvironment.new()
	world_env.environment = ENV
	holder.add_child(world_env)
	var moon := DirectionalLight3D.new()
	holder.add_child(moon)
	var wind := AudioStreamPlayer.new()
	holder.add_child(wind)
	var cam := Camera3D.new()
	holder.add_child(cam)
	var w := WeatherController.new()
	w.world_environment = world_env
	w.moon = moon
	w.wind_audio = wind
	holder.add_child(w)
	_root.add_child(holder)
	await tree.process_frame
	var calm: String = w.target.display_name if w.target != null else w.state.display_name
	var d := _director([SurvivalRegistry.event(&"orage")])
	d.weather = w
	var ctx := _ctx(2, false)
	ctx.weather = w.target
	d.budget = 10.0
	d.step(ctx, 2.0)
	check(d.history.size() == 1 and w.target != null and w.target.display_name == STORM.display_name, "orage non déclenché")
	var cond_ctx := _ctx(2, false)
	cond_ctx.weather = w.target
	check(SurvivalRegistry.event(&"orage").weight_for(cond_ctx, null) == 0.0, "orage éligible pendant l'orage")
	var duration: float = (SurvivalRegistry.event(&"orage").actions[0] as SetWeatherAction).duration
	_steps(d, 2, false, int(duration / 2.0) + 2)
	check(w.target != null and w.target.display_name == calm, "météo non rétablie après l'orage : %s" % (w.target.display_name if w.target != null else "?"))
	_free(d)
	holder.queue_free()
	await tree.process_frame


# --------------------------------------------------------------------------- monstre de base

func _check_def_monster(tree: SceneTree) -> void:
	var d := _director([])
	var act := SpawnMonsterDefAction.new()
	act.def = MonsterRegistry.DEFS[0]
	act.distance = 20.0
	var ctx := _ctx(3, false)
	ctx.director = d
	act.run(ctx, _a)
	await tree.process_frame
	check(d.def_monster_count() == 1, "monstre de base du directeur non créé")
	d.reset()
	await tree.process_frame
	check(d.def_monster_count() == 0, "monstres du directeur non retirés au nouveau monde")
	_free(d)
	await tree.process_frame
