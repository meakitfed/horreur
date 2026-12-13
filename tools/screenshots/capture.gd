extends SceneTree
## Captures d'écran automatiques du jeu (rendu réel, fenêtre 1600×900) : menu des personnages,
## visionneuse de monstres procéduraux, puis une partie (camionnette, forêt, joueurs, monstre,
## maison, HUD, inventaire, barricade, effet de vue, jour). Aucune entrée manuelle : chaque scène est
## mise en scène par code, on attend qu'elle soit stable, on enregistre le PNG, puis on quitte.
## Usage :
##   godot --path . --resolution 1600x900 -s res://tools/screenshots/capture.gd -- <dossier_sortie> [filtre]
## filtre (facultatif) : « menu », « viewer », « world » pour ne faire qu'une partie.
## « audit » (seulement sur demande) : audit des monstres procéduraux (monster_audit_shots.gd),
## graines facultatives après le filtre, sinon celles de tools/audit_settings.tres :
##   godot --path . --resolution 1600x900 --fixed-fps 60 -s res://tools/screenshots/capture.gd -- <dossier> audit [graines…]

const WorldShots := preload("res://tools/screenshots/world_shots.gd")
const MonsterAuditShots := preload("res://tools/screenshots/monster_audit_shots.gd")
const SIZE := Vector2i(1600, 900)
const VIEWER_SCENE := "res://monsters/procedural/viewer/monster_viewer.tscn"
const MENU_SCENE := "res://menu/main_menu.tscn"
## Graines de la visionneuse (monstres variés).
const VIEWER_SEEDS: Array[int] = [11, 157, 3021]

var out_dir: String = ""
var filter: String = ""
var saved: PackedStringArray = []
## Référence gardée pendant tout l'audit (sinon la coroutine du helper peut perdre son instance).
var _audit: MonsterAuditShots


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	out_dir = args[0] if args.size() > 0 else OS.get_user_data_dir().path_join("shots")
	filter = args[1] if args.size() > 1 else ""
	DirAccess.make_dir_recursive_absolute(out_dir)
	DisplayServer.window_set_size(SIZE)
	root.size = SIZE
	_run.call_deferred()


func _run() -> void:
	await frames(10)
	if filter.is_empty() or filter == "menu":
		await _menu_shots()
	if filter.is_empty() or filter == "viewer":
		await _viewer_shots()
	if filter.is_empty() or filter == "world":
		var w := WorldShots.new(self, out_dir, saved)
		await w.run()
		saved = w.saved
	if filter == "audit":
		var args: PackedStringArray = OS.get_cmdline_user_args()
		_audit = MonsterAuditShots.new(self, out_dir, saved, args.slice(2))
		await _audit.run()
		saved = _audit.saved
	print("CAPTURES : %d image(s) dans %s" % [saved.size(), out_dir])
	for f: String in saved:
		print("  ", f)
	quit(0)


# --------------------------------------------------------------------------- outils

func frames(n: int) -> void:
	for i: int in n:
		await process_frame


func seconds(s: float) -> void:
	await create_timer(s, true, false, true).timeout


## Enregistre l'image affichée (après le prochain rendu complet).
func shot(file_name: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	if img.get_width() == SIZE.x and img.get_height() > SIZE.y:
		img.crop(SIZE.x, SIZE.y)  # La fenêtre gagne parfois 1 px de haut.
	var path: String = out_dir.path_join(file_name + ".png")
	var err: Error = img.save_png(path)
	if err == OK:
		saved.append(path)
		print("capture : ", path, " (", img.get_width(), "×", img.get_height(), ")")
	else:
		push_error("capture impossible : %s (%d)" % [path, err])


# --------------------------------------------------------------------------- menu

func _menu_shots() -> void:
	var menu: Node = (load(MENU_SCENE) as PackedScene).instantiate()
	root.add_child(menu)
	await frames(5)
	menu.call(&"_show_character")
	await frames(5)
	var pickers: Array[Node] = menu.find_children("*", "CharacterPicker", true, false)
	if pickers.is_empty():
		push_error("sélecteur de personnage introuvable")
	else:
		var picker: CharacterPicker = pickers[0] as CharacterPicker
		for i: int in CharacterRoster.count():
			picker.choose(i)
			await seconds(1.2)  # Modèle chargé, plateau tourné.
			await shot("02_menu_personnage_%d" % (i + 1))
		picker.choose(0)
	menu.queue_free()
	await frames(5)


# --------------------------------------------------------------------------- visionneuse

func _viewer_shots() -> void:
	var viewer: PMMonsterViewer = (load(VIEWER_SCENE) as PackedScene).instantiate() as PMMonsterViewer
	root.add_child(viewer)
	await seconds(1.5)
	var letters: Array[String] = ["a", "b", "c"]
	for i: int in VIEWER_SEEDS.size():
		viewer.ui.seed_entered.emit(VIEWER_SEEDS[i])
		await seconds(2.5)  # Construction puis animation de repos.
		await shot("05%s_visionneuse_monstre_graine_%d" % [letters[i], VIEWER_SEEDS[i]])
	viewer.run_command(&"group")
	await seconds(3.0)
	await shot("05d_visionneuse_groupe")
	viewer.queue_free()
	await frames(5)
