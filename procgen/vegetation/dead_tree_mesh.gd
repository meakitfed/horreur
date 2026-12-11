class_name DeadTreeMesh
extends RefCounted
## Maillage d'arbre mort : tronc tordu et branches nues récursives (cylindres effilés).
## Déterministe pour une même graine ; base du tronc à l'origine, légèrement enterrée.

const SIDES := 7

var _rng := RandomNumberGenerator.new()
var _st := SurfaceTool.new()


static func build(tree_seed: int, height: float, trunk_radius: float, depth: int) -> ArrayMesh:
	return DeadTreeMesh.new()._build(tree_seed, height, trunk_radius, depth)


func _build(tree_seed: int, height: float, trunk_radius: float, depth: int) -> ArrayMesh:
	_rng.seed = tree_seed
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Tronc en 3 tronçons légèrement tordus, puis les branches.
	var pos := Vector3(0.0, -0.4, 0.0)
	var dir := Vector3.UP
	var r: float = trunk_radius
	var seg_len: float = height * 0.55 / 3.0
	for i: int in 3:
		var next_dir: Vector3 = (dir + _jitter(0.18)).normalized()
		var top: Vector3 = pos + next_dir * seg_len
		_add_segment(pos, top, r, r * 0.85)
		pos = top
		dir = next_dir
		r *= 0.85
		if i >= 1 and _rng.randf() < 0.7:
			_branch(pos, _spread(dir, 55.0), seg_len * 1.2, r * 0.6, depth - 1)
	var crown: int = _rng.randi_range(2, 3)
	for i: int in crown:
		_branch(pos, _spread(dir, 30.0), height * 0.3, r * 0.8, depth)
	_st.generate_normals()
	_st.generate_tangents()
	_st.index()
	# Niveaux de détail automatiques (comme les modèles importés) : moins de sommets au loin.
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, _st.commit_to_arrays())
	im.generate_lods(60.0, 0.0, [])
	return im.get_mesh()


func _branch(from: Vector3, dir: Vector3, length: float, radius: float, level: int) -> void:
	if level <= 0 or radius < 0.008:
		return
	# Branche en deux tronçons pour qu'elle se torde.
	var mid_dir: Vector3 = (dir + _jitter(0.35)).normalized()
	var mid: Vector3 = from + mid_dir * length * 0.5
	_add_segment(from, mid, radius, radius * 0.8)
	var end_dir: Vector3 = (mid_dir + _jitter(0.35) + Vector3.DOWN * 0.08).normalized()
	var end: Vector3 = mid + end_dir * length * 0.5
	_add_segment(mid, end, radius * 0.8, radius * 0.55)
	var children: int = _rng.randi_range(1, 3)
	for i: int in children:
		_branch(end, _spread(end_dir, 40.0), length * _rng.randf_range(0.55, 0.75), radius * 0.55, level - 1)
	if _rng.randf() < 0.4:
		_branch(mid, _spread(mid_dir, 60.0), length * 0.5, radius * 0.5, level - 2)


func _add_segment(a: Vector3, b: Vector3, ra: float, rb: float) -> void:
	var axis: Vector3 = (b - a).normalized()
	var side: Vector3 = axis.cross(Vector3.FORWARD if absf(axis.y) > 0.9 else Vector3.UP).normalized()
	var up: Vector3 = side.cross(axis).normalized()
	var v1: float = a.distance_to(b)
	for i: int in SIDES:
		var a0: float = TAU * i / SIDES
		var a1: float = TAU * (i + 1) / SIDES
		var d0: Vector3 = side * cos(a0) + up * sin(a0)
		var d1: Vector3 = side * cos(a1) + up * sin(a1)
		var p0: Vector3 = a + d0 * ra
		var p1: Vector3 = a + d1 * ra
		var p2: Vector3 = b + d0 * rb
		var p3: Vector3 = b + d1 * rb
		var u0: float = float(i) / SIDES
		var u1: float = float(i + 1) / SIDES
		_st.set_uv(Vector2(u0, 0.0))
		_st.add_vertex(p0)
		_st.set_uv(Vector2(u0, v1))
		_st.add_vertex(p2)
		_st.set_uv(Vector2(u1, 0.0))
		_st.add_vertex(p1)
		_st.set_uv(Vector2(u1, 0.0))
		_st.add_vertex(p1)
		_st.set_uv(Vector2(u0, v1))
		_st.add_vertex(p2)
		_st.set_uv(Vector2(u1, v1))
		_st.add_vertex(p3)


func _spread(dir: Vector3, max_deg: float) -> Vector3:
	var axis: Vector3 = dir.cross(Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1))).normalized()
	if axis.is_zero_approx():
		axis = Vector3.RIGHT
	return dir.rotated(axis, deg_to_rad(_rng.randf_range(max_deg * 0.4, max_deg))).normalized()


func _jitter(amount: float) -> Vector3:
	return Vector3(_rng.randf_range(-amount, amount), _rng.randf_range(-amount * 0.3, amount * 0.3), _rng.randf_range(-amount, amount))
