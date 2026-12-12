extends TestCase
## Cycle jour/nuit (horloge accélérée) : enchaînement NUIT -> AUBE -> JOUR -> CRÉPUSCULE -> nuit
## suivante, compteur de jours, lumière du jour ; synchro de l'horloge d'un client (état diffusé
## appliqué puis extrapolé) ; soleil selon la protection (dehors > sous un toit > abri = 0,
## éblouissement dehors seulement, rien la nuit) ; fatigue (nuit, repos dans l'abri le jour,
## épuisement) ; mort -> spectateur, défaite si tous morts ; victoire à la fin du dernier jour ;
## rendu du jour (exposition, soleil) puis retour exact à la nuit.

const PLAYER := preload("res://player/player.tscn")


func _tuning() -> SurvivalTuning:
	var t: SurvivalTuning = SurvivalRegistry.tuning().duplicate()
	t.days_to_survive = 2
	t.night_seconds = 2.0
	t.day_seconds = 1.0
	t.dawn_warning_seconds = 0.5
	t.daylight_ramp_seconds = 0.2
	t.fatigue_night_per_min = 600.0
	t.rest_per_min = 1200.0
	t.hunger_per_min = 0.0
	return t


func run(tree: SceneTree) -> void:
	_check_clock()
	await _check_sun_and_fatigue(tree)
	await _check_death(tree)
	await _check_victory(tree)
	_check_day_light()


# --------------------------------------------------------------------------- horloge

func _check_clock() -> void:
	var c := DayCycle.new(_tuning())
	check(c.daylight() == 0.0 and not c.is_sun_up() and c.clock_text() == "", "avant le départ : nuit, horloge arrêtée")
	var seen: Array[int] = []
	var days: Array[int] = []
	c.phase_changed.connect(func(p: DayCycle.Phase, d: int) -> void:
		seen.append(p)
		days.append(d))
	var finished: Array[bool] = [false]
	c.finished.connect(func() -> void: finished[0] = true)
	c.start()
	check(c.running and c.day == 1 and c.phase == DayCycle.Phase.NUIT and c.is_night(), "départ : nuit 1")
	check(c.clock_text().begins_with("Jour 1/2"), "texte de l'horloge : %s" % c.clock_text())
	var light: Array[float] = []
	for i: int in 92:  # 4,6 s de jeu par pas de 0,05 s (journée de 3 s : aube du jour 2 à 4,5 s).
		c.advance(0.05)
		light.append(c.daylight())
	check(c.day == 2 and c.phase == DayCycle.Phase.AUBE, "après 4,6 s : jour 2, aube (jour %d, phase %d)" % [c.day, c.phase])
	var want: Array[int] = [DayCycle.Phase.NUIT, DayCycle.Phase.AUBE, DayCycle.Phase.JOUR, DayCycle.Phase.CREPUSCULE, DayCycle.Phase.NUIT, DayCycle.Phase.AUBE]
	# (départ forcé, puis les changements)
	check(seen == want, "enchaînement des phases : %s" % [seen])
	check(days.size() == 6 and days[3] == 1 and days[4] == 2, "compteur de jours : %s" % [days])
	check(light.max() > 0.99 and light[5] == 0.0, "lumière : plein soleil le jour, nulle la nuit")
	# Client : état reçu, puis il avance seul jusqu'à la même heure.
	var client := DayCycle.new(_tuning())
	client.apply_state(c.state())
	check(client.day == c.day and client.phase == c.phase and client.running, "client : horloge appliquée")
	client.advance(1.0)
	c.advance(1.0)
	check(client.day == c.day and client.phase == c.phase and is_equal_approx(client.elapsed, c.elapsed), "client : extrapolation identique")
	for i: int in 60:
		c.advance(0.05)
	check(finished[0] and c.over and not c.running and not c.is_sun_up(), "fin du dernier jour : finished, horloge arrêtée")
	c.free()
	client.free()


# --------------------------------------------------------------------------- soleil et fatigue

func _world(tree: SceneTree) -> Array:
	var root := Node3D.new()
	tree.root.add_child(root)
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(100.0, 1.0, 100.0)
	col.shape = box
	body.add_child(col)
	body.position = Vector3(0.0, -0.5, 0.0)
	root.add_child(body)
	var players := Node3D.new()
	players.name = "Players"
	root.add_child(players)
	var p1: CharacterBody3D = _player(players, 1, Vector3(0.0, 0.05, 0.0))
	var p2: CharacterBody3D = _player(players, 2, Vector3(5.0, 0.05, 0.0))
	var game: SurvivalGame = SurvivalGame.create(players, _tuning())
	root.add_child(game)
	await physics_frames(tree, 3)
	return [root, game, p1, p2]


func _check_sun_and_fatigue(tree: SceneTree) -> void:
	var w: Array = await _world(tree)
	var root: Node3D = w[0]
	var game: SurvivalGame = w[1]
	check(game.cycle != null and game.sun != null and game.fatigue != null and game.run != null, "systèmes de la phase 5 absents")
	check(not game.cycle.running and not game.cycle.watch_van, "hors partie : le cycle attend start()")
	var levels: Dictionary[int, int] = {1: ShelterQuery.Level.DEHORS, 2: ShelterQuery.Level.SOUS_TOIT}
	game.sun.level_provider = func(p: Node3D) -> ShelterQuery.Level: return levels[int(String(p.name))] as ShelterQuery.Level
	var s1: SurvivorStats = game.stats_of_peer(1)
	var s2: SurvivorStats = game.stats_of_peer(2)
	game.cycle.process_mode = Node.PROCESS_MODE_DISABLED  # Horloge tenue à la main.
	# Nuit : aucun dégât, la fatigue monte.
	game.cycle.set_clock(1, 0.1)
	await physics_frames(tree, 40)  # > shelter_check_seconds : niveaux du fournisseur de test
	check(s1.health == game.tuning.max_health and s2.health == game.tuning.max_health, "nuit : le soleil ne fait rien")
	check(s1.fatigue > 0.5, "nuit : la fatigue monte (%.2f)" % s1.fatigue)
	check(not s1.effects.has(&"ebloui"), "nuit : pas d'éblouissement")
	# Jour : dehors > sous un toit.
	game.cycle.set_clock(1, 2.2)
	check(game.cycle.is_sun_up(), "jour : soleil levé")
	var h1: float = s1.health
	var h2: float = s2.health
	await physics_frames(tree, 30)
	var lost1: float = h1 - s1.health
	var lost2: float = h2 - s2.health
	print("  soleil : dehors -%.2f PV, sous un toit -%.2f PV" % [lost1, lost2])
	check(lost1 > 0.5 and lost2 > 0.05 and lost1 > lost2 * 3.0, "dégâts dehors (%.2f) >> sous un toit (%.2f)" % [lost1, lost2])
	check(s1.effects.has(&"ebloui") and not s2.effects.has(&"ebloui"), "éblouissement dehors seulement")
	# Abri : aucun dégât, repos (immobile) -> la fatigue baisse ; l'éblouissement s'en va.
	levels[1] = ShelterQuery.Level.ABRI
	await physics_frames(tree, 40)  # > shelter_check_seconds
	h1 = s1.health
	s1.fatigue = 50.0
	await physics_frames(tree, 20)
	check(is_equal_approx(s1.health, h1), "abri : aucun dégât (%.2f -> %.2f)" % [h1, s1.health])
	check(s1.fatigue < 50.0, "abri, le jour, immobile : repos (%.2f)" % s1.fatigue)
	check(s1.effects.first(&"ebloui") == null or s1.effects.first(&"ebloui").removing, "abri : éblouissement retiré")
	# Épuisement au maximum de fatigue, retiré après repos.
	game.cycle.set_clock(1, 0.1)
	s1.fatigue = game.tuning.max_fatigue
	await physics_frames(tree, 3)
	check(s1.effects.has(game.tuning.exhaustion_effect), "fatigue au maximum : épuisement")
	game.cycle.set_clock(1, 2.2)
	s1.fatigue = 10.0
	await physics_frames(tree, 3)
	var ex: EffectInstance = s1.effects.first(game.tuning.exhaustion_effect)
	check(ex == null or ex.removing, "reposé : épuisement retiré")
	root.queue_free()
	await tree.process_frame


# --------------------------------------------------------------------------- mort, défaite

func _check_death(tree: SceneTree) -> void:
	var w: Array = await _world(tree)
	var root: Node3D = w[0]
	var game: SurvivalGame = w[1]
	var p1: CharacterBody3D = w[2]
	var p2: CharacterBody3D = w[3]
	game.cycle.start()
	game.stats_of_peer(1).health = 0.0
	await physics_frames(tree, 3)
	check(game.run.is_dead(1) and game.run.local_dead(), "PV à 0 : mort")
	check(not p1.visible and not p1.is_in_group(&"player") and p1.collision_layer == 0, "mort : corps caché, oublié des monstres")
	check(game.spectator.active and game.spectator.target == p2, "mort : spectateur du coéquipier")
	check(not game.run.is_over, "un survivant : la partie continue")
	await physics_frames(tree, 10)
	var cam: Camera3D = game.spectator.camera
	check(cam != null and cam.current, "caméra du spectateur active")
	check(p1.process_mode == Node.PROCESS_MODE_DISABLED, "joueur mort désactivé")
	game.stats_of_peer(2).health = 0.0
	await physics_frames(tree, 3)
	check(game.run.is_over and not game.run.won, "tous morts : défaite")
	check(game.end_screen.visible and game.end_screen.title.text == EndScreen.TITLE_LOST, "écran de défaite")
	check(not game.cycle.running, "fin de partie : horloge arrêtée")
	root.queue_free()
	await tree.process_frame


# --------------------------------------------------------------------------- victoire

func _check_victory(tree: SceneTree) -> void:
	var w: Array = await _world(tree)
	var root: Node3D = w[0]
	var game: SurvivalGame = w[1]
	game.sun.level_provider = func(_p: Node3D) -> ShelterQuery.Level: return ShelterQuery.Level.ABRI
	game.cycle.process_mode = Node.PROCESS_MODE_DISABLED
	game.cycle.start()
	for i: int in 130:
		game.cycle.advance(0.05)
	await physics_frames(tree, 2)
	check(game.run.is_over and game.run.won and game.run.end_day == 2, "fin du jour 2 : victoire (fini %s, gagné %s, jour %d)" % [game.run.is_over, game.run.won, game.run.end_day])
	check(game.end_screen.visible and game.end_screen.title.text == EndScreen.TITLE_WON, "écran de victoire")
	check(not game.run.is_dead(1) and not game.run.is_dead(2), "victoire : personne n'est mort à l'abri")
	root.queue_free()
	await tree.process_frame


# --------------------------------------------------------------------------- rendu

func _check_day_light() -> void:
	var dl := DayLight.new()
	dl.cycle = DayCycle.new(_tuning())
	var env := Environment.new()
	env.tonemap_exposure = 1.1
	env.ambient_light_energy = 0.18
	var sun := DirectionalLight3D.new()
	sun.light_energy = 0.18
	sun.rotation = Vector3(deg_to_rad(-50.0), 0.7, 0.0)
	var rot0: Quaternion = sun.quaternion
	dl.environment = env
	dl.sun = sun
	dl.apply(1.0)
	var t: SurvivalTuning = dl.cycle.tuning
	check(is_equal_approx(sun.light_energy, t.day_sun_energy) and env.tonemap_exposure > 2.0, "plein jour : soleil fort, exposition qui brûle")
	check(env.ambient_light_energy > 0.5 and env.fog_sky_affect > 0.99, "plein jour : ambiance et ciel blanchis")
	check(absf(rad_to_deg(sun.rotation.x) + t.day_sun_elevation_deg) < 0.5, "soleil bas (%.1f°)" % rad_to_deg(sun.rotation.x))
	dl.apply(0.0)
	check(is_equal_approx(env.tonemap_exposure, 1.1) and is_equal_approx(sun.light_energy, 0.18) and is_equal_approx(env.ambient_light_energy, 0.18), "nuit : rendu de base restauré")
	check(sun.quaternion.is_equal_approx(rot0), "nuit : direction de la lune restaurée")
	sun.free()
	dl.cycle.free()
	dl.free()


func _player(parent: Node, id: int, pos: Vector3) -> CharacterBody3D:
	var p: CharacterBody3D = PLAYER.instantiate()
	p.name = str(id)
	p.set_multiplayer_authority(id)
	p.position = pos
	parent.add_child(p)
	return p
