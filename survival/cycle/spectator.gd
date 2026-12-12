class_name Spectator
extends Node
## Spectateur du joueur local mort (nœud « Spectator » de SurvivalGame) : une caméra suit, de dos,
## un coéquipier vivant (tuning.spectator_distance, raccourcie contre les murs) ; saut ou clic
## gauche : coéquipier suivant. Le joueur mort reste désactivé (même après un nouveau monde).

const NODE_NAME := &"Spectator"
const HEAD_HEIGHT := 1.55
const RISE := 0.6
const MSG_FOLLOW := "Vous êtes mort. Vous suivez un coéquipier  ·  [Espace] suivant"
const MSG_ALONE := "Vous êtes mort."

var game: SurvivalGame
var active: bool = false
var camera: Camera3D
var target: Node3D
var label: Label

var _me: Node3D
var _layer: CanvasLayer


func _init() -> void:
	name = NODE_NAME


## Passe en spectateur (le joueur local vient de mourir).
func begin(me: Node3D) -> void:
	if active:
		return
	active = true
	_me = me
	camera = Camera3D.new()
	camera.name = &"SpectatorCamera"
	add_child(camera)
	var cam: Camera3D = me.get_viewport().get_camera_3d() if me.is_inside_tree() else null
	if cam != null:
		camera.global_transform = cam.global_transform
	camera.current = true
	_layer = CanvasLayer.new()
	_layer.layer = 6
	add_child(_layer)
	label = Label.new()
	label.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 60)
	label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override(&"font_size", 18)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(label)
	next_target()


## Coéquipiers vivants, dans l'ordre de Players.
func living() -> Array[Node3D]:
	var out: Array[Node3D] = []
	if game == null or game.players == null:
		return out
	for p: Node in game.players.get_children():
		if p == _me or not (p is Node3D) or p.is_queued_for_deletion():
			continue
		if game.run != null and game.run.is_dead(RunState._peer_of(p)):
			continue
		out.append(p as Node3D)
	return out


## Suit le coéquipier vivant suivant.
func next_target() -> void:
	var list: Array[Node3D] = living()
	if list.is_empty():
		target = null
	else:
		var i: int = list.find(target)
		target = list[(i + 1) % list.size()]
	if label != null:
		label.text = MSG_FOLLOW if target != null else MSG_ALONE


func _unhandled_input(event: InputEvent) -> void:
	if active and not event.is_echo() and (event.is_action_pressed(&"jump") or event.is_action_pressed(&"use_item")):
		next_target()


func _process(dt: float) -> void:
	if not active:
		return
	if is_instance_valid(_me) and _me.process_mode != Node.PROCESS_MODE_DISABLED:
		_me.process_mode = Node.PROCESS_MODE_DISABLED  # Nouveau monde : main.gd le réactive.
	if target == null or not is_instance_valid(target) or (game.run != null and game.run.is_dead(RunState._peer_of(target))):
		next_target()
	if target == null:
		return
	if not camera.current:
		camera.current = true
	var head: Vector3 = target.global_position + Vector3.UP * HEAD_HEIGHT
	var back: Vector3 = target.global_basis.z
	back.y = 0.0
	back = back.normalized() if back.length() > 0.01 else Vector3.BACK
	var want: Vector3 = head + back * game.tuning.spectator_distance + Vector3.UP * RISE
	want = _clip(head, want)
	var w: float = 1.0 - exp(-8.0 * dt)
	var pos: Vector3 = camera.global_position.lerp(want, w)
	if pos.distance_to(head) > 0.05:
		camera.look_at_from_position(pos, head)


## Raccourcit la caméra contre les murs entre la tête suivie et la position voulue.
func _clip(from: Vector3, to: Vector3) -> Vector3:
	if not is_inside_tree() or camera.get_world_3d() == null:
		return to
	var q := PhysicsRayQueryParameters3D.create(from, to, 1)
	if target is CollisionObject3D:
		q.exclude = [(target as CollisionObject3D).get_rid()]
	var hit: Dictionary = camera.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return to
	var p: Vector3 = hit["position"]
	return p + (from - p).normalized() * 0.2
