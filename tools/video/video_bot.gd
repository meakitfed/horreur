extends Node
## Pilote scripté du joueur local pour la vidéo de partie en réseau (tools/video/net_video.gd).
## Un exemplaire chez chaque pair (hôte compris) ; l'hôte diffuse les ordres par le canal public
## « video » de SurvivalSync : [pair, verbe, args...]. Chacun n'exécute que les ordres de son pair,
## avec les vraies entrées du jeu (Input.action_press, lacet et tangage comme la souris) : le
## réseau, l'animation et les mains font le reste, exactement comme pour un joueur humain.

const CHANNEL := &"video"
## Vitesse de rattrapage du regard (1/s), proche d'une souris humaine.
const LOOK_RATE := 5.0

var main: Node
var game: SurvivalGame
var player: CharacterBody3D

var _input := Vector2.ZERO
var _sprint: bool = false
var _crouch: bool = false
## Cible du regard : Vector3 (point du monde), int (tête d'un pair), null (aucune).
var _look: Variant = null
var _spin: float = 0.0


func setup(p_main: Node) -> void:
	main = p_main
	game = main.get_node("Survival") as SurvivalGame
	game.sync.on_public(CHANNEL, _on_cmd)


func _physics_process(dt: float) -> void:
	player = main.get(&"local_player") as CharacterBody3D
	if player == null:
		return
	_set_action(&"move_left", maxf(-_input.x, 0.0))
	_set_action(&"move_right", maxf(_input.x, 0.0))
	_set_action(&"move_forward", maxf(-_input.y, 0.0))
	_set_action(&"move_back", maxf(_input.y, 0.0))
	_set_action(&"sprint", 1.0 if _sprint else 0.0)
	_set_action(&"crouch", 1.0 if _crouch else 0.0)
	var head: Node3D = player.get_node(^"Head") as Node3D
	if _spin != 0.0:
		player.rotation.y = wrapf(player.rotation.y + _spin * dt, -PI, PI)
	var target: Vector3 = _look_point()
	if target != Vector3.INF:
		var to: Vector3 = target - head.global_position
		var yaw: float = atan2(-to.x, -to.z)
		var pitch: float = atan2(to.y, Vector2(to.x, to.z).length())
		var w: float = 1.0 - exp(-LOOK_RATE * dt)
		player.rotation.y = wrapf(player.rotation.y + wrapf(yaw - player.rotation.y, -PI, PI) * w, -PI, PI)
		var p: float = lerpf(float(player.get(&"_pitch")), clampf(pitch, -1.5, 1.5), w)
		player.set(&"_pitch", p)
		head.rotation.x = p


func _set_action(action: StringName, strength: float) -> void:
	if strength > 0.0:
		Input.action_press(action, strength)
	elif Input.is_action_pressed(action):
		Input.action_release(action)


func _look_point() -> Vector3:
	if _look is Vector3:
		return _look
	if _look is int:
		var other: Node3D = main.get_node("Players").get_node_or_null(str(_look)) as Node3D
		if other != null:
			return (other.get_node(^"Head") as Node3D).global_position
	return Vector3.INF


func _on_cmd(args: Array) -> void:
	if args.size() < 2 or int(args[0]) != multiplayer.get_unique_id():
		return
	player = main.get(&"local_player") as CharacterBody3D
	if player == null:
		return
	var a: Array = args.slice(2)
	match StringName(args[1]):
		&"tp":  # [position, lacet]
			player.global_position = a[0]
			player.rotation.y = float(a[1])
			player.velocity = Vector3.ZERO
		&"move":  # [entrée (x droite, y arrière), course, accroupi]
			_input = a[0]
			_sprint = bool(a[1])
			_crouch = bool(a[2])
		&"look":  # [Vector3 | id de pair | null]
			_look = a[0]
			_spin = 0.0
		&"spin":  # [vitesse de rotation (rad/s), 0 = arrêt]
			_spin = float(a[0])
			_look = null
		&"gesture":  # [id, point]
			player.call(&"begin_gesture", StringName(a[0]), a[1] as Vector3)
		&"door":  # [chemin de la porte depuis la scène]
			_open_door(main.get_node_or_null(NodePath(String(a[0]))))
		&"pickup":  # [clé, point]
			var delay: float = float(player.call(&"begin_gesture", &"pickup", a[1] as Vector3))
			await get_tree().create_timer(delay).timeout
			game.items.net_pickup(String(a[0]))
		&"use":
			game.items.request_use(game.items.local_inventory().selected)


## Ouvre la porte comme InteractionRay : la main va à la poignée la plus proche, puis la demande part.
func _open_door(door: Node) -> void:
	if door == null:
		push_warning("vidéo : porte introuvable")
		return
	var it: Interactable = door.get_node("Interactable") as Interactable
	var point: Vector3 = (door as Node3D).global_position + Vector3.UP
	var best: float = INF
	for n: Node in door.find_children("*", "", true, false):
		if n is GripPoint:
			var d: float = (n as Node3D).global_position.distance_to(player.global_position)
			if d < best:
				best = d
				point = (n as Node3D).global_position
	var delay: float = 0.0
	if not it.gesture.is_empty():
		delay = float(player.call(&"begin_gesture", it.gesture, point))
	await get_tree().create_timer(maxf(delay, 0.0)).timeout
	Interactable.request(it, player)
