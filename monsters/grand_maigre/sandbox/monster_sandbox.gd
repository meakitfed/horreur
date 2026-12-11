class_name MonsterSandbox
extends Node3D
## Petit niveau de test : cuit le navmesh au lancement, place le joueur et affiche l'état de la créature.
## F3 : affiche / masque les infos de debug.

const SANDBOX_PLAYER := preload("sandbox_player.gd")

## Scène du vrai joueur à utiliser (glisser player.tscn ici). Vide : joueur minimal du bac à sable.
@export var player_scene: PackedScene
@export var spawn_player: bool = true
@export var player_spawn: Vector3 = Vector3(0.0, 0.2, 14.0)

@onready var nav_region: NavigationRegion3D = $NavigationRegion3D
@onready var monster: Monster = $Monster

var player: Node3D
var _label: Label
var _caught_label: Label
var _caught_timer: float = 0.0


func _ready() -> void:
	nav_region.bake_navigation_mesh(false)
	if spawn_player:
		if player_scene != null:
			player = player_scene.instantiate() as Node3D
		else:
			var body := CharacterBody3D.new()
			body.set_script(SANDBOX_PLAYER)
			player = body
		player.name = &"Player"
		add_child(player)
		player.global_position = player_spawn
	_build_hud()
	monster.player_caught.connect(_on_player_caught)


func _process(delta: float) -> void:
	if _label.visible:
		_label.text = "Créature : %s\nattention %.2f  vue %s  lampe sur elle %s\nprésence %.2f  bruit joueur %.1f m/s" % [
			monster.get_state_name(), monster.perception.awareness, monster.perception.can_see_player,
			monster.perception.flashlight_on_me, monster.get_presence(), monster.perception.player_speed]
	if _caught_timer > 0.0:
		_caught_timer -= delta
		_caught_label.visible = _caught_timer > 0.0


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key: InputEventKey = event
		if key.pressed and not key.echo and key.physical_keycode == KEY_F3:
			_label.visible = not _label.visible


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 95
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(14.0, 10.0)
	_label.modulate = Color(1.0, 1.0, 1.0, 0.6)
	layer.add_child(_label)
	_caught_label = Label.new()
	_caught_label.text = "ATTRAPÉ (signal player_caught)"
	_caught_label.add_theme_font_size_override(&"font_size", 42)
	_caught_label.add_theme_color_override(&"font_color", Color(0.8, 0.1, 0.1))
	_caught_label.set_anchors_preset(Control.PRESET_CENTER)
	_caught_label.visible = false
	layer.add_child(_caught_label)


func _on_player_caught(_target: Node3D) -> void:
	_caught_timer = 2.4
