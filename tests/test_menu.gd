extends TestCase
## Menus : chaque page du menu principal se construit (sans Steam en headless) et le menu de pause
## fige puis libère le joueur local.

const MENU := preload("res://menu/main_menu.tscn")
const PAUSE := preload("res://menu/pause_menu.tscn")
const PLAYER := preload("res://player/player.tscn")


func run(tree: SceneTree) -> void:
	var menu: Control = MENU.instantiate()
	tree.root.add_child(menu)
	await tree.process_frame
	check(_has_button(menu, "Jouer seul"), "bouton « Jouer seul » absent")
	check(_button(menu, "Héberger une partie") != null and _button(menu, "Héberger une partie").disabled, "Héberger devrait être grisé sans Steam")
	for page: StringName in [&"_show_join", &"_show_options", &"_show_character", &"_show_lobby", &"_show_home"]:
		menu.call(page)
		await tree.process_frame
		await tree.process_frame
		check(menu.get_child_count() > 0, "page %s vide" % page)
	check(_has_button(menu, "Options"), "retour à l'accueil raté")
	# Choix du personnage : 4 boutons, le choix est retenu.
	menu.call(&"_show_character")
	await tree.process_frame
	var picker: CharacterPicker = menu.find_children("*", "CharacterPicker", true, false)[0]
	check(picker.find_children("*", "Button", true, false).size() == CharacterRoster.count(), "pas 4 personnages proposés")
	picker.choose(3)
	await tree.process_frame
	check(CharacterChoice.mine == 3 and picker.selected() == 3, "choix de personnage non retenu")
	picker.choose(0)
	menu.call(&"_show_home")
	await tree.process_frame
	menu.queue_free()
	await tree.process_frame

	var root := Node3D.new()
	tree.root.add_child(root)
	var player: CharacterBody3D = PLAYER.instantiate()
	player.name = "1"
	root.add_child(player)
	var pause: CanvasLayer = PAUSE.instantiate()
	root.add_child(pause)
	await tree.process_frame
	pause.call(&"open")
	check(bool(pause.call(&"is_open")), "pause non ouverte")
	check(not bool(player.get(&"input_enabled")), "joueur non figé pendant la pause")
	pause.call(&"close")
	check(bool(player.get(&"input_enabled")), "joueur toujours figé après la pause")
	root.queue_free()
	await tree.process_frame


func _button(root: Node, text: String) -> Button:
	for n: Node in root.find_children("*", "Button", true, false):
		if (n as Button).text == text:
			return n as Button
	return null


func _has_button(root: Node, text: String) -> bool:
	return _button(root, text) != null
