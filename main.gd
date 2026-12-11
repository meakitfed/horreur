extends Node3D
## Scène racine : ambiance, génération du monde, apparition du joueur,
## régénération complète du monde avec une nouvelle graine (touche G).
## Capture par un monstre : comportement par défaut du module (Attack.auto_release) :
## écran noir, puis la vue revient au joueur et le monstre s'éloigne.

@export var world_seed: int = 1

@onready var _wind: AudioStreamPlayer = $Wind
@onready var _world: World = $World
@onready var _player: CharacterBody3D = $Player
@onready var _seed_label: Label = $HUD/SeedLabel


func _ready() -> void:
	# Le vent est une boucle sans couture : on la relance si l'import n'a pas activé le loop.
	if not _wind.finished.is_connected(_wind.play):
		_wind.finished.connect(_wind.play)
	_regenerate(world_seed)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"regenerate_world") and not event.is_echo() and not _world.busy:
		_regenerate(randi() % 1000000)


## Génère le monde (étalé sur plusieurs images) puis place le joueur au point d'apparition.
func _regenerate(new_seed: int) -> void:
	world_seed = new_seed
	_seed_label.text = "graine %d  ·  génération…" % new_seed
	# G pendant une capture : le monstre va disparaître avec l'ancien monde, on rend d'abord
	# la vue et le contrôle au joueur (sinon caméra du monstre libérée, joueur figé).
	if _world.ctx != null:
		for monster: Monster in _world.ctx.monsters:
			if is_instance_valid(monster) and monster.attack.active:
				monster.attack.release()
	_player.process_mode = Node.PROCESS_MODE_DISABLED
	await _world.generate(new_seed)
	var spawn: Transform3D = _world.ctx.spawn
	_player.global_position = spawn.origin
	_player.rotation = Vector3(0.0, spawn.basis.get_euler().y, 0.0)
	_player.velocity = Vector3.ZERO
	# L'ancienne zone intérieure a disparu avec l'ancien monde : ambiance extérieure.
	IndoorAudio.set_player_indoor(_player, false)
	_player.process_mode = Node.PROCESS_MODE_INHERIT
	# player_caught : on garde le comportement par défaut du module (vue rendue au joueur).
	for monster: Monster in _world.ctx.monsters:
		monster.attack.auto_release = true
	_seed_label.text = "graine %d  ·  G : nouveau monde" % new_seed
