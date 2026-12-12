extends TestCase
## Registre de la survie : tout .tres d'un dossier defs/ de survival/ est enregistré, ids uniques,
## defs valides (stats connues) ; réglages chargés avec les défauts du plan.


func run(_tree: SceneTree) -> void:
	var registered: Dictionary[String, String] = {}
	var lists: Dictionary[String, Array] = SurvivalRegistry.all_lists()
	for list_name: String in lists:
		var ids: Dictionary[StringName, bool] = {}
		for res: Resource in lists[list_name]:
			check(res != null, "%s : entrée nulle" % list_name)
			if res == null:
				continue
			registered[res.resource_path] = list_name
			var id: StringName = res.get(&"id")
			check(id != &"", "%s : id vide (%s)" % [list_name, res.resource_path])
			check(not ids.has(id), "%s : id dupliqué %s" % [list_name, id])
			ids[id] = true
	var defs: Array[String] = []
	_collect_defs("res://survival", false, defs)
	check(not defs.is_empty(), "aucun .tres trouvé dans survival/**/defs/")
	for path: String in defs:
		check(registered.has(path), "non enregistré dans SurvivalRegistry : " + path)
	for e: StatusEffect in SurvivalRegistry.EFFECTS:
		check(e.max_stacks >= 1, "%s : max_stacks < 1" % e.id)
		for m: StatModifier in e.modifiers:
			check(Stat.is_known(m.stat), "%s : stat inconnue %s" % [e.id, m.stat])
	for id: StringName in [&"ivresse", &"epuisement", &"acouphene"]:
		check(SurvivalRegistry.effect(id) != null, "effet d'exemple absent : %s" % id)
	_check_tuning()


## Tous les .tres sous un dossier « defs » (à n'importe quelle profondeur).
func _collect_defs(dir: String, inside: bool, out: Array[String]) -> void:
	for d: String in DirAccess.get_directories_at(dir):
		_collect_defs(dir.path_join(d), inside or d == "defs", out)
	if inside:
		for f: String in DirAccess.get_files_at(dir):
			if f.ends_with(".tres"):
				out.append(dir.path_join(f))


func _check_tuning() -> void:
	var t: SurvivalTuning = SurvivalRegistry.tuning()
	check(t != null, "survival/data/tuning.tres illisible")
	if t == null:
		return
	check(t.days_to_survive == 7 and is_equal_approx(t.night_seconds, 600.0) and is_equal_approx(t.day_seconds, 180.0), "durées de partie inattendues")
	check(is_equal_approx(t.sun_dps_outside, 5.0) and is_equal_approx(t.sun_dps_roofed, 1.0), "dégâts du soleil inattendus")
	check(t.inventory_slots == 8 and not t.revive_enabled and not t.contagion_enabled and not t.monsters_killable, "défauts du tableau non respectés")
	check(is_equal_approx(t.profile_send_hz, 4.0), "profile_send_hz attendu à 4")
