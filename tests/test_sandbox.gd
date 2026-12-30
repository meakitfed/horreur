extends TestCase
## Bac à sable : ouverture depuis le menu, présence de tout le contenu des registres (BAC-10, BAC-12), objets
## repris, états, ciel, joueur, retour au menu ; aucune erreur de script.

const MENU := preload("res://menu/main_menu.tscn")
const ItemsRoom := preload("res://sandbox/rooms/items_room.gd")
const StatesRoom := preload("res://sandbox/rooms/states_room.gd")
const OPEN_SECONDS := 30.0

var _s: Sandbox


## Compte les erreurs de script pendant le test.
class ErrorCounter extends Logger:
	var found := PackedStringArray()
	var _mutex := Mutex.new()

	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _notify: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type == Logger.ERROR_TYPE_SCRIPT:
			_mutex.lock()
			found.append("%s:%d %s %s" % [file, line, code, rationale])
			_mutex.unlock()


func run(tree: SceneTree) -> void:
	var errors := ErrorCounter.new()
	OS.add_logger(errors)
	await _open_from_menu(tree)
	if _s != null:
		_check_controls()
		_check_layout()
		await _check_aim(tree)
		await _check_items(tree)
		await _check_states(tree)
		await _check_player(tree)
		await _check_sky(tree)
		await _back_to_menu(tree)
	OS.remove_logger(errors)
	check(errors.found.is_empty(), "erreurs de script : %s" % "\n".join(errors.found))


func _open_from_menu(tree: SceneTree) -> void:
	var menu: Control = MENU.instantiate()
	tree.root.add_child(menu)
	tree.current_scene = menu
	await tree.process_frame
	var button: Button = null
	for n: Node in menu.find_children("*", "Button", true, false):
		if (n as Button).text == "Bac à sable":
			button = n as Button
	check(button != null, "bouton « Bac à sable » absent du menu")
	if button == null:
		return
	button.pressed.emit()
	await wait_real(tree, func() -> bool: return tree.current_scene is Sandbox and (tree.current_scene as Sandbox).is_open, OPEN_SECONDS)
	_s = tree.current_scene as Sandbox
	check(_s != null and _s.is_open, "le bac à sable ne s'ouvre pas")
	if _s == null or not _s.is_open:
		_s = null
		return
	print("    Bac à sable ouvert en %d ms" % _s.load_ms)
	check(_s.load_ms < 10000, "chargement trop long : %d ms" % _s.load_ms)


# --------------------------------------------------------------------------- contenu

## Chaque entrée de chaque registre a sa commande ou son exemplaire.
func _check_controls() -> void:
	for d: ItemDef in SurvivalRegistry.ITEMS:
		check(_s.game.items.dropped.has("d:bac_objet_%s" % d.id), "objet absent : %s" % d.id)
		if d.has_tag(&"pilule") or d.has_tag(&"vaccine"):
			check(_s.game.items.dropped.has("d:bac_remede_%s" % d.id), "remède absent : %s" % d.id)
	for r: ItemRecipe in SurvivalRegistry.RECIPES:
		for d: ItemDef in SurvivalRegistry.ITEMS:
			if d.has_tag(r.tool_tag) or d.has_tag(r.target_tag):
				check(_s.game.items.dropped.has("d:bac_recette_%s" % d.id), "recette %s : %s absent" % [r.id, d.id])
	for e: StatusEffect in SurvivalRegistry.EFFECTS:
		_has("effet/%s" % e.id)
	for d: DiseaseDef in SurvivalRegistry.DISEASES:
		_has("maladie/%s" % d.id)
	for e: DirectorEvent in SurvivalRegistry.EVENTS:
		_has("evenement/%s" % e.id)
	for m: MonsterDef in MonsterRegistry.DEFS:
		for what: String in ["apparaitre", "retirer", "porte", "dormir"]:
			_has("monstre/%s/%s" % [m.id, what])
	_has("monstre/procedural/apparaitre")
	for a: PMArchetype in PMArchetypeRegistry.LIST:
		_has("archetype/%s" % a.id)
	for p: WeatherPreset in WeatherRegistry.PRESETS:
		_has("meteo/%s" % p.resource_path.get_file().get_basename())
	for l: BondLevel in _s.dogs.def.levels:
		_has("chien/palier/%s" % l.id)
	for n: NeedDef in _s.dogs.def.needs:
		_has("chien/%s/plein" % n.id)
	for r: SandboxRoom in _s.site.rooms:
		_has("retour/%s" % r.id())


func _has(id: String) -> void:
	check(_s.controls.has(StringName(id)), "commande absente : %s" % id)


## Tout à moins de 30 s de marche ; maison sûre ; commandes sans chevauchement, à hauteur de main.
func _check_layout() -> void:
	var map: RID = _s.get_world_3d().navigation_map
	for r: SandboxRoom in _s.site.rooms:
		var goal: Vector3 = r.to_global(Vector3(0.0, 0.1, -2.5))
		var path: PackedVector3Array = NavigationServer3D.map_get_path(map, _s.player.global_position, goal, true)
		var length: float = 0.0
		for i: int in range(1, path.size()):
			length += path[i].distance_to(path[i - 1])
		check(not path.is_empty() and path[-1].distance_to(goal) < 0.6, "salle %s : pas de chemin depuis le hall" % r.id())
		check(length < 30.0 * 1.8, "salle %s trop loin : %.0f m" % [r.id(), length])
	var all: Array[SandboxControl] = _s.controls.values()
	for i: int in all.size():
		check(all[i].global_position.y > 0.5 and all[i].global_position.y < 2.3, "%s hors de portée" % all[i].name)
		var text: Vector3 = (all[i].find_children("*", "Label3D", false, false)[0] as Label3D).get_aabb().size
		check(text.x <= SandboxControl.SIZE.x and text.y <= SandboxControl.SIZE.y, "%s : texte plus grand que le bouton" % all[i].name)
		for j: int in i:
			check(all[i].global_position.distance_to(all[j].global_position) > 0.4, "%s et %s se chevauchent" % [all[i].name, all[j].name])
	var house: ProceduralHouse = _s.site.find_children("House_*", "ProceduralHouse", false, false)[0]
	var report: ShelterReport = ShelterEvaluator.new().report(house)
	check(report.ok(), "maison type pas sûre : %s" % report.describe())
	var door: Vector3 = house.to_global(Vector3(0.0, 0.1, house.plan.bounds().end.y + 1.5))
	var to_house: PackedVector3Array = NavigationServer3D.map_get_path(map, _s.player.global_position, door, true)
	check(not to_house.is_empty() and to_house[-1].distance_to(door) < 0.6, "maison hors d'atteinte")


## Le joueur vise vraiment : chaque commande et chaque objet rangé se touche de face, et l'appui passe par le réseau.
func _check_aim(tree: SceneTree) -> void:
	var ray: InteractionRay = _s.player.find_children("*", "InteractionRay", true, false)[0]
	for c: SandboxControl in _s.controls.values():
		await _aim(tree, ray, c.global_position, c.global_basis.z)
		check(ray.probe() == Interactable.of(c), "%s : rien à viser de face" % c.name)
	for d: ItemDef in SurvivalRegistry.ITEMS:
		var node: Node3D = _s.game.items.dropped_node("d:bac_objet_%s" % d.id)
		var seen: Interactable = null
		for up: float in [0.05, 0.02, 0.1]:
			await _aim(tree, ray, node.global_position + Vector3.UP * up, Vector3.BACK)
			seen = ray.probe() if seen == null else seen
		check(seen != null and node.is_ancestor_of(seen), "%s : objet impossible à viser" % d.id)
	_s.game.local_stats().satiety = 10.0
	Interactable.request(Interactable.of(_s.controls[&"joueur/soin"]), _s.player)
	await physics_frames(tree, 2)
	check(_s.game.local_stats().satiety > 50.0, "bouton sans effet par l'interaction")


## Place le joueur à 1,3 m devant un point, la tête tournée vers lui.
func _aim(tree: SceneTree, ray: InteractionRay, point: Vector3, normal: Vector3) -> void:
	_s.player.global_position = Vector3(point.x, 0.02, point.z) + normal * 1.3
	await tree.physics_frame
	ray.look_at(point)


func _check_items(tree: SceneTree) -> void:
	var items: SurvivalItems = _s.game.items
	var id: StringName = SurvivalRegistry.ITEMS[0].id
	var key: String = "d:bac_objet_%s" % id
	_s.player.global_position = _s.stock.slots[key].at + Vector3(0.0, -0.8, 0.9)
	await physics_frames(tree, 2)
	items.request_pickup(key)
	await physics_frames(tree, 2)
	check(_count(items, id) > 0, "objet non ramassé")
	check(not items.dropped.has(key), "objet encore posé après la prise")
	await physics_frames(tree, int(_s.tuning.respawn_seconds * Engine.physics_ticks_per_second) + 10)
	check(items.dropped.has(key), "objet non réapparu")
	_s.press(&"joueur/vider")
	check(_count(items, id) == 0, "sac non vidé")


func _count(items: SurvivalItems, id: StringName) -> int:
	var n: int = 0
	var bag: Inventory = items.inventory_of(1)
	for i: int in bag.size():
		if bag.get_slot(i) != null and bag.get_slot(i).id == id:
			n += 1
	return n


func _check_states(tree: SceneTree) -> void:
	var stats: SurvivorStats = _s.game.local_stats()
	for e: StatusEffect in SurvivalRegistry.EFFECTS:
		_s.press(StringName("effet/%s" % e.id))
		check(_effects(stats).has(e.id), "effet %s sans suite" % e.id)
	var sick: DiseaseCarrier = _s.game.food.carrier_of(1)
	for d: DiseaseDef in SurvivalRegistry.DISEASES:
		for stage: int in d.stages.size():
			_s.press(StringName("maladie/%s" % d.id))
			await physics_frames(tree, 90)
			check(sick.has(d.id) and sick.stage[d.id] == stage, "%s : stade %d non atteint" % [d.id, stage])
	_s.press(&"etat/guerir")
	await physics_frames(tree, 2)
	check(sick.ids().is_empty(), "maladies encore là après « tout guérir »")
	for e: StatusEffect in SurvivalRegistry.EFFECTS:
		check(not _effects(stats).has(e.id) or e.id == &"ebloui", "effet %s encore là" % e.id)


func _effects(stats: SurvivorStats) -> Array[StringName]:
	var out: Array[StringName] = []
	for inst: EffectInstance in stats.effects.instances:
		out.append(inst.effect.id)
	return out


func _check_player(tree: SceneTree) -> void:
	var stats: SurvivorStats = _s.game.local_stats()
	stats.add_health(-1000.0)
	await physics_frames(tree, 3)
	check(stats.health > 0.0 and not _s.game.run.is_over, "le joueur invincible est mort")
	_s.press(&"joueur/affame")
	var hungry: float = stats.satiety
	await physics_frames(tree, 60)
	check(is_equal_approx(stats.satiety, hungry), "la faim avance alors qu'elle est gelée")
	_s.press(&"joueur/soin")
	check(is_equal_approx(stats.satiety, _s.game.tuning.max_satiety), "soin sans effet")
	_s.press(&"joueur/nuit_noire")
	check(tree.get_nodes_in_group(SandboxKit.LIGHTS).all(func(l: Node) -> bool: return not (l as Light3D).visible), "nuit noire : lampes allumées")
	_s.press(&"joueur/nuit_noire")
	_s.player.global_position = Vector3(0.0, 0.1, 30.0)
	_s.press(&"retour/objets")
	check(_s.player.global_position.length() < 4.0, "retour au hall raté")


func _check_sky(tree: SceneTree) -> void:
	var cycle: DayCycle = _s.game.cycle
	for phase: int in DayCycle.PHASE_NAMES.size():
		_s.press(StringName("heure/%d" % phase))
		check(cycle.phase == phase, "heure : phase %d non atteinte" % phase)
	# En plein soleil dehors, invincible ; la partie ne finit pas, même au bout du dernier jour.
	_s.press(&"heure/%d" % DayCycle.Phase.JOUR)
	_s.player.global_position = Vector3(0.0, 0.1, 30.0)
	_s.press(&"heure/passe")
	await physics_frames(tree, 120)
	cycle.set_clock(_s.game.tuning.days_to_survive, cycle.cycle_length() - 0.05)
	await physics_frames(tree, 60)
	check(not _s.game.run.is_over, "la partie s'est terminée dans le bac à sable")
	_s.press(&"heure/passe")
	_s.press(&"heure/%d" % DayCycle.Phase.NUIT)
	for p: WeatherPreset in WeatherRegistry.PRESETS:
		_s.press(StringName("meteo/%s" % p.resource_path.get_file().get_basename()))
		check(WeatherController.active.target.display_name == p.display_name, "météo %s sans suite" % p.display_name)
	_s.press(&"meteo/eclair")
	var fired: Array[StringName] = []
	_s.game.director.fired.connect(func(e: DirectorEvent, _who: Node3D) -> void: fired.append(e.id))
	for e: DirectorEvent in SurvivalRegistry.EVENTS:
		_s.press(StringName("evenement/%s" % e.id))
		check(fired.has(e.id), "événement %s non déclenché" % e.id)
	await wait_real(tree, func() -> bool: return _s.spawner.monsters.size() > 0, 10.0)
	check(_s.spawner.monsters.size() + _s.game.director.def_monster_count() > 0, "aucun monstre d'événement")
	await physics_frames(tree, 30)
	_s.press(&"evenement/retirer")
	await physics_frames(tree, 2)
	check(_s.spawner.monsters.is_empty() and _s.game.director.def_monster_count() == 0, "monstres d'événement encore là")


## Échap puis « quitter » : la pause ramène au menu.
func _back_to_menu(tree: SceneTree) -> void:
	var pause: Node = _s.find_children("*", "CanvasLayer", false, false).filter(func(n: Node) -> bool: return n.has_method(&"open") and n.has_method(&"is_open"))[0]
	pause.call(&"open")
	check(bool(pause.call(&"is_open")), "la pause ne s'ouvre pas")
	tree.root.get_node(^"Net").call(&"leave", true)
	await wait_real(tree, func() -> bool: return tree.current_scene != null and not tree.current_scene is Sandbox, 10.0)
	check(tree.current_scene != null and tree.current_scene.scene_file_path == MENU.resource_path, "pas de retour au menu")
	if tree.current_scene != null:
		tree.current_scene.queue_free()
	await tree.process_frame
