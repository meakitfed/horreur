class_name WeakFloor
extends Node3D
## Plancher affaibli (permanent : créé par build(), il porte sa collision et son état).
## - Marquage discret : planches un peu plus sombres, très légèrement creusées.
## - Charge : tout corps du groupe « player », ou portant une meta « weight » (kg), dont le centre
##   est au-dessus de la zone. La contrainte monte de (poids / reference_weight) par seconde de
##   charge et redescend lentement sans charge ; le plancher grince de plus en plus fort et cède
##   à collapse_time, ou tout de suite sous un poids >= break_weight.
## - En cédant : collision et planches retirées, trou aux bords éclatés, planches et plâtras qui
##   tombent (corps rigides), craquement et chute de débris ; le trou reste ouvert. La pluie
##   (champ de hauteur de la météo) est redessinée.
## La créature ne s'y engage pas : un NavigationObstacle3D l'exclut du navmesh cuit.

signal collapsed

## Secondes de charge du joueur (poids de référence) avant de céder.
@export var collapse_time: float = 1.3
## Poids (kg) qui fait céder aussitôt.
@export var break_weight: float = 160.0
## Poids (kg) d'un corps sans meta « weight », et poids de référence de collapse_time.
@export var reference_weight: float = 75.0
## Baisse de la contrainte par seconde sans charge.
@export var recovery: float = 0.4

const CREAKS: Array[AudioStream] = [
	preload("res://procgen/house/features/damage/sounds/creak1.ogg"),
	preload("res://procgen/house/features/damage/sounds/creak2.ogg"),
	preload("res://procgen/house/features/damage/sounds/creak3.ogg"),
]
const BREAKS: Array[AudioStream] = [
	preload("res://procgen/house/features/damage/sounds/bfh1_wood_breaking_01.ogg"),
	preload("res://procgen/house/features/damage/sounds/bfh1_wood_breaking_02.ogg"),
	preload("res://procgen/house/features/damage/sounds/bfh1_wood_breaking_03.ogg"),
	preload("res://procgen/house/features/damage/sounds/bfh1_wood_breaking_04.ogg"),
]
const FALLS: Array[AudioStream] = [
	preload("res://procgen/house/features/damage/sounds/bfh1_wood_falling_01.ogg"),
	preload("res://procgen/house/features/damage/sounds/bfh1_wood_falling_02.ogg"),
	preload("res://procgen/house/features/damage/sounds/bfh1_rock_falling_01.ogg"),
	preload("res://procgen/house/features/damage/sounds/bfh1_rock_falling_02.ogg"),
]

## Rectangle (plan x, z de la maison), dessus du plancher, dessous du plafond de la pièce du dessous.
var rect := Rect2()
var floor_y: float = 0.0
var ceiling_y: float = 0.0
var floor_mat: Material
var ceiling_mat: Material
var surface: StringName = &"wood"
var seed: int = 0

var stress: float = 0.0
var is_collapsed: bool = false

var _rng := RandomNumberGenerator.new()
var _body: StaticBody3D
var _shape: CollisionShape3D
var _visual: MeshInstance3D
var _area: Area3D
var _creak: AudioStreamPlayer3D
var _crash: AudioStreamPlayer3D
var _creak_timer: float = 0.0
var _loaded: bool = false


## Crée les nœuds (avant l'entrée dans l'arbre).
func setup() -> void:
	_rng.seed = seed
	var c: Vector2 = rect.get_center()
	var geom := DamageGeom.new()
	geom.dent(DamageGeom.darker(floor_mat, 0.8), rect, floor_y, 0.016, true, 6, _rng)
	geom.quad(ceiling_mat, Vector3(rect.position.x, ceiling_y, rect.position.y), Vector3(rect.end.x, ceiling_y, rect.position.y),
		Vector3(rect.end.x, ceiling_y, rect.end.y), Vector3(rect.position.x, ceiling_y, rect.end.y), Vector3.DOWN)
	_visual = MeshInstance3D.new()
	_visual.name = "Boards"
	_visual.mesh = geom.commit()
	_visual.visibility_range_end = 60.0
	add_child(_visual)

	_body = StaticBody3D.new()
	_body.name = "Body"
	_body.set_meta(&"surface", surface)
	var box := BoxShape3D.new()
	var t: float = minf(0.2, floor_y - ceiling_y)
	box.size = Vector3(rect.size.x, t, rect.size.y)
	_shape = CollisionShape3D.new()
	_shape.shape = box
	_shape.position = Vector3(c.x, floor_y - t * 0.5, c.y)
	_body.add_child(_shape)
	add_child(_body)

	var obstacle := NavigationObstacle3D.new()
	obstacle.name = "NavObstacle"
	obstacle.avoidance_enabled = false
	obstacle.affect_navigation_mesh = true
	obstacle.position = Vector3(c.x, floor_y - 0.15, c.y)
	obstacle.height = 0.6
	var h: Vector2 = rect.size * 0.5
	obstacle.vertices = PackedVector3Array([Vector3(-h.x, 0, -h.y), Vector3(h.x, 0, -h.y), Vector3(h.x, 0, h.y), Vector3(-h.x, 0, h.y)])
	add_child(obstacle)

	_area = Area3D.new()
	_area.name = "Trigger"
	_area.collision_layer = 0
	_area.collision_mask = 1
	_area.monitorable = false
	var abox := BoxShape3D.new()
	abox.size = Vector3(rect.size.x, 0.6, rect.size.y)
	var acs := CollisionShape3D.new()
	acs.shape = abox
	acs.position = Vector3(c.x, floor_y + 0.3, c.y)
	_area.add_child(acs)
	add_child(_area)

	for i: int in 2:
		var pl := AudioStreamPlayer3D.new()
		pl.position = Vector3(c.x, floor_y, c.y)
		pl.unit_size = 5.0
		pl.bus = &"SFX"
		add_child(pl)
		if i == 0:
			pl.name = "Creak"
			_creak = pl
		else:
			pl.name = "Crash"
			pl.unit_size = 10.0
			_crash = pl


## Charge actuelle (kg) des corps au-dessus de la zone.
func current_load() -> float:
	var total: float = 0.0
	for b: Node3D in _area.get_overlapping_bodies():
		if not (b.is_in_group(&"player") or b.has_meta(&"weight")):
			continue
		var l: Vector3 = to_local(b.global_position)
		if rect.grow(0.08).has_point(Vector2(l.x, l.z)) and l.y > floor_y - 0.3 and l.y < floor_y + 0.6:
			total += float(b.get_meta(&"weight", reference_weight))
	return total


func _physics_process(delta: float) -> void:
	if is_collapsed or _area == null:
		return
	var w: float = current_load()
	if w >= break_weight:
		collapse()
		return
	if w > 0.0:
		if not _loaded:
			_creak_timer = 0.0
		_loaded = true
		stress += delta * w / reference_weight
		_creak_timer -= delta
		if _creak_timer <= 0.0:
			_play_creak()
			_creak_timer = _rng.randf_range(0.3, 0.65) * (1.0 - 0.4 * clampf(stress / collapse_time, 0.0, 1.0))
		if stress >= collapse_time:
			collapse()
	else:
		_loaded = false
		stress = maxf(0.0, stress - delta * recovery)


func _play_creak() -> void:
	if _creak == null or not _creak.is_inside_tree():
		return
	var k: float = clampf(stress / collapse_time, 0.0, 1.0)
	_creak.stream = CREAKS[_rng.randi_range(0, CREAKS.size() - 1)]
	_creak.volume_db = lerpf(-14.0, 0.0, k)
	_creak.pitch_scale = _rng.randf_range(0.75, 0.95) - k * 0.15
	_creak.play()


## Le plancher cède (une seule fois).
func collapse() -> void:
	if is_collapsed:
		return
	is_collapsed = true
	_shape.set_deferred(&"disabled", true)
	_body.queue_free()
	_visual.queue_free()
	_area.queue_free()
	_area = null
	var geom := DamageGeom.new()
	geom.floor_opening(_rng, rect, floor_y, ceiling_y, floor_mat, ceiling_mat, true, true)
	var hole := MeshInstance3D.new()
	hole.name = "Hole"
	hole.mesh = geom.commit()
	add_child(hole)
	_spawn_debris()
	if _crash != null and _crash.is_inside_tree():
		_crash.stream = BREAKS[_rng.randi_range(0, BREAKS.size() - 1)]
		_crash.play()
		var fall := AudioStreamPlayer3D.new()
		fall.stream = FALLS[_rng.randi_range(0, FALLS.size() - 1)]
		fall.position = Vector3(rect.get_center().x, ceiling_y - 0.5, rect.get_center().y)
		fall.unit_size = 8.0
		fall.bus = &"SFX"
		add_child(fall)
		fall.play()
	if WeatherController.active != null:
		var occlusion: WeatherEffect = WeatherController.active.effect(&"occlusion")
		if occlusion != null and occlusion.has_method(&"refresh"):
			occlusion.call(&"refresh")
	collapsed.emit()


## Planches et plâtras qui tombent (corps rigides, couche 1).
func _spawn_debris() -> void:
	var y: float = floor_y - 0.08
	for i: int in _rng.randi_range(5, 8):
		var plank: bool = i < 4
		var size := Vector3(_rng.randf_range(0.35, minf(0.9, rect.size.x)), 0.022, _rng.randf_range(0.09, 0.13)) if plank \
			else Vector3(_rng.randf_range(0.06, 0.18), _rng.randf_range(0.02, 0.05), _rng.randf_range(0.06, 0.16))
		var body := RigidBody3D.new()
		body.name = "Debris%d" % i
		body.mass = 3.0 if plank else 1.0
		body.set_meta(&"surface", &"wood")
		var shape := BoxShape3D.new()
		shape.size = size
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
		var mesh := BoxMesh.new()
		mesh.size = size
		mesh.material = floor_mat if plank else ceiling_mat
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		body.add_child(mi)
		var p := Vector2(_rng.randf_range(rect.position.x + 0.2, rect.end.x - 0.2), _rng.randf_range(rect.position.y + 0.2, rect.end.y - 0.2))
		body.position = Vector3(p.x, y - _rng.randf_range(0.0, 0.2), p.y)
		body.rotation = Vector3(_rng.randf_range(-0.6, 0.6), _rng.randf_range(-PI, PI), _rng.randf_range(-0.6, 0.6))
		body.linear_velocity = Vector3(_rng.randf_range(-0.5, 0.5), -_rng.randf_range(0.5, 2.0), _rng.randf_range(-0.5, 0.5))
		body.angular_velocity = Vector3(_rng.randf_range(-4, 4), _rng.randf_range(-2, 2), _rng.randf_range(-4, 4))
		add_child(body)
