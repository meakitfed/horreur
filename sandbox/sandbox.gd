class_name Sandbox
extends Node3D
## Bac à sable : petit lieu fermé où tout le contenu du jeu s'essaie, seul, avec les mêmes modules que la partie
## (assemblés comme dans main.gd). Lancé par le menu principal, ou en jouant cette scène.
## Le lieu est dans SandboxSite, les salles dans SandboxRooms (docs/sandbox/DESIGN.md).

## Tout est en place, le joueur a la main.
signal opened

const PLAYER_SCENE: PackedScene = preload("res://player/player.tscn")
const PAUSE_SCENE: PackedScene = preload("res://menu/pause_menu.tscn")
const HOME_KEY := KEY_HOME

@export var tuning: SandboxTuning = preload("res://sandbox/sandbox_tuning.tres")

var kit: SandboxKit
## Commandes des tableaux, par identifiant.
var controls: Dictionary[StringName, SandboxControl] = {}
var player: CharacterBody3D
var game: SurvivalGame
var dogs: CompanionGame
var speech: SpeechBus
## Monstres procéduraux ; leur monde sait aussi garder un monstre dans sa cage.
var spawner: SandboxSpawner
var pm_world: SandboxPMWorld
var stock: SandboxStock
var care: SandboxCare
var is_open: bool = false
## Durée du chargement (ms).
var load_ms: int = 0

var _net_interact: NetInteract

@onready var site: SandboxSite = $World
@onready var _players: Node3D = $Players
@onready var _wind: AudioStreamPlayer = $Wind
@onready var _loading: CanvasLayer = $Loading


func _ready() -> void:
	var t0: int = Time.get_ticks_msec()
	if not _wind.finished.is_connected(_wind.play):
		_wind.finished.connect(_wind.play)
	Settings.ensure_loaded()
	kit = SandboxKit.new(tuning)
	_assemble()
	# L'écran de chargement s'affiche avant le travail lourd.
	await get_tree().process_frame
	await get_tree().process_frame
	await site.build(self)
	pm_world = SandboxPMWorld.new(spawner, site.ctx)
	spawner.pm_world = pm_world
	SandboxHall.build(self)
	site.finish()
	game.cycle.set_clock(1, 0.0)
	set_time_flowing(false)
	set_director_running(false)
	go_to_hall()
	player.process_mode = Node.PROCESS_MODE_INHERIT
	_loading.queue_free()
	load_ms = Time.get_ticks_msec() - t0
	is_open = true
	opened.emit()


## Les modules de la partie, dans l'ordre de main.gd.
func _assemble() -> void:
	_net_interact = NetInteract.new()
	_net_interact.name = &"NetInteract"
	_net_interact.root = self
	_net_interact.players = _players
	add_child(_net_interact)
	Interactable.router = _net_interact.route
	spawner = SandboxSpawner.new()
	spawner.name = &"ProcMonsters"
	spawner.auto_spawn = false
	add_child(spawner)
	player = PLAYER_SCENE.instantiate()
	player.name = str(multiplayer.get_unique_id())
	player.position = Vector3(0.0, 0.1, 2.2)
	player.process_mode = Node.PROCESS_MODE_DISABLED
	player.collision_mask |= SandboxCage.RAIL_LAYER
	_players.add_child(player)
	# Réglages du jeu, sauf les monstres procéduraux : coupés en partie, essayables ici.
	var rules: SurvivalTuning = SurvivalRegistry.tuning().duplicate()
	rules.proc_monsters_enabled = true
	game = SurvivalGame.create(_players, rules)
	add_child(game)
	dogs = CompanionGame.create(_players, game)
	add_child(dogs)
	speech = SpeechBus.create(_players)
	add_child(speech)
	add_child(PAUSE_SCENE.instantiate())
	stock = SandboxStock.new()
	stock.items = game.items
	stock.respawn_seconds = tuning.respawn_seconds
	add_child(stock)
	care = SandboxCare.create(game)
	add_child(care)
	if SpeechEngine.available() and DisplayServer.get_name() != "headless":
		var voice := VoiceTextOverlay.new()
		voice.name = &"VoiceText"
		add_child(voice)


func _exit_tree() -> void:
	if Interactable.router.is_valid() and Interactable.router.get_object() == _net_interact:
		Interactable.router = Callable()


func _unhandled_key_input(event: InputEvent) -> void:
	var key: InputEventKey = event as InputEventKey
	if is_open and key.pressed and not key.echo and key.physical_keycode == HOME_KEY:
		go_to_hall()


## Le dernier jour ne finit jamais : la victoire arrêterait le bac à sable.
func _physics_process(_delta: float) -> void:
	if is_open and game.cycle.running and game.cycle.day >= game.tuning.days_to_survive:
		game.cycle.set_clock(1, game.cycle.elapsed)


# --------------------------------------------------------------------------- commandes

## Message court à l'écran.
func say(text: String) -> void:
	game.items.message.emit(text)


## Pair d'un joueur (Players/<pair>).
func peer_of(who: Node3D) -> int:
	return int(String(who.name)) if who != null and String(who.name).is_valid_int() else multiplayer.get_unique_id()


func go_to_hall() -> void:
	player.global_position = Vector3(0.0, 0.05, 2.4)
	player.rotation = Vector3.ZERO
	player.velocity = Vector3.ZERO


## Horloge arrêtée : l'heure choisie reste, la phase et le soleil agissent.
func set_time_flowing(on: bool) -> void:
	game.cycle.set_physics_process(on)


## Le directeur choisit ses événements et fait rôder des monstres, comme en partie.
func set_director_running(on: bool) -> void:
	game.director.set_physics_process(on)
	if on:
		spawner.start()
	else:
		spawner.active = false


func set_dark(on: bool) -> void:
	for l: Node in get_tree().get_nodes_in_group(SandboxKit.LIGHTS):
		(l as Light3D).visible = not on


## Actionne une commande comme le joueur ; faux si elle n'existe pas.
func press(id: StringName) -> bool:
	if not controls.has(id):
		return false
	controls[id].press(player)
	return true
