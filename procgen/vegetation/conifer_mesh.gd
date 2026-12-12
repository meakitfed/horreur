class_name ConiferMesh
extends RefCounted
## Conifère procédural : tronc effilé (écorce de pin) et couronne de branches en cartes croisées
## (vues de jeunes sapins / pins rendues en atlas). Épicéa : cône dense jusqu'en bas, branches
## tombantes, rameaux secs à la base de la couronne. Pin : long fût nu, couronne haute et arrondie,
## touffes d'aiguilles en bout de branche. `far` : version allégée pour le lointain (moins de
## cartes, plus grandes, tronc à 5 pans). Déterministe pour une même graine ; pied à l'origine.

enum Style { SPRUCE, PINE }

const TRUNK_SIDES := 8
const TRUNK_SIDES_FAR := 5

var _rng := RandomNumberGenerator.new()
var _cards := CardBuilder.new()
var _atlas: int = FoliageAtlas.Atlas.FIR


## Rayon du tronc à la base pour une hauteur donnée (sert aussi à la collision).
static func trunk_radius(height: float, style: int) -> float:
	return height * (0.017 if style == Style.SPRUCE else 0.02)


static func build(tree_seed: int, height: float, style: int, far: bool) -> ArrayMesh:
	return ConiferMesh.new()._build(tree_seed, height, style, far)


func _build(tree_seed: int, height: float, style: int, far: bool) -> ArrayMesh:
	_rng.seed = tree_seed
	_atlas = FoliageAtlas.Atlas.FIR if style == Style.SPRUCE else FoliageAtlas.Atlas.PINE
	var mesh := ArrayMesh.new()
	var r0: float = trunk_radius(height, style)
	var lean := Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * height * 0.012
	_trunk(height, r0, lean, TRUNK_SIDES_FAR if far else TRUNK_SIDES).commit(mesh, FoliageAtlas.bark())
	if style == Style.SPRUCE:
		_spruce(height, r0, lean, far)
	else:
		_pine(height, r0, lean, far)
	_cards.commit(mesh, FoliageAtlas.foliage(_atlas))
	return mesh


## Axe du tronc à la hauteur y (légère inclinaison, en arc).
func _axis(y: float, height: float, lean: Vector2) -> Vector3:
	var t: float = clampf(y / height, 0.0, 1.0)
	return Vector3(lean.x * t * t, y, lean.y * t * t)


func _trunk(height: float, r0: float, lean: Vector2, sides: int) -> CardBuilder:
	# CardBuilder sert ici de simple accumulateur de sommets (anneaux de cylindre).
	var b := CardBuilder.new()
	var rings: int = 6
	var top: float = height * 0.97
	for j: int in rings + 1:
		var y: float = -0.3 + (top + 0.3) * float(j) / rings
		var r: float = maxf(r0 * pow(1.0 - clampf(y / height, 0.0, 1.0), 0.85), 0.015)
		if j == 0:
			r *= 1.25
		var c: Vector3 = _axis(y, height, lean)
		for i: int in sides + 1:
			var a: float = TAU * float(i) / sides
			var d := Vector3(cos(a), 0.0, sin(a))
			b.verts.append(c + d * r)
			b.normals.append(d)
			var t := Vector3(-sin(a), 0.0, cos(a))
			b.tangents.append_array([t.x, t.y, t.z, 1.0])
			b.colors.append(Color(0.0, 1.0, 0.0, 1.0))
			b.uvs.append(Vector2(2.0 * float(i) / sides, -y / 1.6))
	var row: int = sides + 1
	for j: int in rings:
		for i: int in sides:
			var a: int = j * row + i
			b.indices.append_array([a, a + row, a + 1, a + 1, a + row, a + row + 1])
	return b


func _side_cell() -> int:
	return FoliageAtlas.SIDE_CELLS[_rng.randi() % FoliageAtlas.SIDE_CELLS.size()]


## Une branche : deux cartes croisées le long de l'axe (verticale et presque horizontale).
func _branch(base: Vector3, axis: Vector3, length: float, width_k: float, center: Vector3, ao: float, dead: float) -> void:
	var cell_a: int = _side_cell()
	var cell_b: int = _side_cell()
	var vert_side: Vector3 = axis.cross(Vector3.UP).normalized()
	var flat_side: Vector3 = vert_side.rotated(axis, _rng.randf_range(-0.4, 0.4))
	var up_in_plane: Vector3 = axis.cross(vert_side).normalized()
	# Carte « à plat » : vue de côté du jeune arbre couchée le long de la branche.
	_cards.add_card(base, axis, flat_side, length * FoliageAtlas.aspect(_atlas, cell_a) * width_k,
			length, FoliageAtlas.rect(_atlas, cell_a), Vector2(0.0, 1.0), center, Vector2(ao, 1.0), dead)
	# Carte « debout » : écrasée en hauteur pour garder une branche plate.
	_cards.add_card(base, axis, up_in_plane, length * FoliageAtlas.aspect(_atlas, cell_b) * width_k * 0.6,
			length, FoliageAtlas.rect(_atlas, cell_b), Vector2(0.0, 1.0), center, Vector2(ao, 1.0), dead)


func _spruce(height: float, r0: float, lean: Vector2, far: bool) -> void:
	var crown_base: float = height * _rng.randf_range(0.1, 0.26)
	var r_max: float = height * _rng.randf_range(0.17, 0.22)
	var step: float = _rng.randf_range(0.36, 0.48) * (2.0 if far else 1.0)
	var y: float = crown_base
	var whorl_angle: float = _rng.randf() * TAU
	while y < height - 1.1:
		var t: float = (y - crown_base) / (height - crown_base)
		var radius: float = r_max * pow(1.0 - t, 0.95) * _rng.randf_range(0.85, 1.1) + 0.3
		var n: int = (_rng.randi_range(5, 7) if t < 0.7 else _rng.randi_range(3, 5))
		if far:
			n = maxi(3, n - 2)
		whorl_angle += 2.39996
		var c: Vector3 = _axis(y, height, lean)
		var dead: float = clampf(1.0 - t / 0.12, 0.0, 1.0) * _rng.randf_range(0.5, 1.0)
		for i: int in n:
			var a: float = whorl_angle + TAU * float(i) / n + _rng.randf_range(-0.3, 0.3)
			var d := Vector3(cos(a), 0.0, sin(a))
			var pitch: float = deg_to_rad(lerpf(-32.0, 12.0, t) + _rng.randf_range(-8.0, 8.0))
			var axis: Vector3 = (d * cos(pitch) + Vector3.UP * sin(pitch)).normalized()
			var length: float = radius * _rng.randf_range(0.85, 1.1)
			_branch(c + d * r0 * 0.5, axis, length * (1.25 if far else 1.0), 0.8 if far else 0.65, c,
					lerpf(0.45, 0.8, t), dead)
		y += step * _rng.randf_range(0.85, 1.15)
	_leader(height, lean, height - y + 1.2)


func _pine(height: float, r0: float, lean: Vector2, far: bool) -> void:
	var crown_base: float = height * _rng.randf_range(0.45, 0.62)
	var r_max: float = height * _rng.randf_range(0.17, 0.22)
	var step: float = _rng.randf_range(0.55, 0.75) * (1.8 if far else 1.0)
	var y: float = crown_base
	var whorl_angle: float = _rng.randf() * TAU
	while y < height - 1.4:
		var t: float = (y - crown_base) / (height - crown_base)
		var radius: float = r_max * pow(sin(PI * (0.2 + 0.8 * t)), 0.6) * _rng.randf_range(0.8, 1.15) + 0.3
		var n: int = _rng.randi_range(3, 5) - (1 if far else 0)
		whorl_angle += 2.39996
		var c: Vector3 = _axis(y, height, lean)
		for i: int in n:
			var a: float = whorl_angle + TAU * float(i) / n + _rng.randf_range(-0.4, 0.4)
			var d := Vector3(cos(a), 0.0, sin(a))
			var pitch: float = deg_to_rad(_rng.randf_range(5.0, 28.0))
			var axis: Vector3 = (d * cos(pitch) + Vector3.UP * sin(pitch)).normalized()
			var length: float = radius * _rng.randf_range(0.85, 1.1) * (1.2 if far else 1.0)
			_branch(c + d * r0 * 0.4, axis, length, 0.75, c, lerpf(0.55, 0.85, t), 0.0)
			# Touffe d'aiguilles vue de dessus au bout de la branche.
			var top_cell: int = FoliageAtlas.TOP_CELLS[_rng.randi() % FoliageAtlas.TOP_CELLS.size()]
			var tuft: float = length * 0.7
			var side: Vector3 = d.rotated(Vector3.UP, PI * 0.5)
			var tip: Vector3 = c + axis * length * 0.65
			_cards.add_card(tip - d * tuft * 0.5 + Vector3.UP * 0.05, d, side, tuft * FoliageAtlas.aspect(_atlas, top_cell),
					tuft, FoliageAtlas.rect(_atlas, top_cell), Vector2(0.6, 1.0), c - Vector3.UP * 0.6, Vector2(0.8, 0.9), 0.0, false)
		y += step * _rng.randf_range(0.8, 1.2)
	_leader(height, lean, height - y + 1.4)


## Flèche : deux cartes verticales croisées (jeune arbre debout) au sommet.
func _leader(height: float, lean: Vector2, size: float) -> void:
	var h: float = clampf(size, 1.0, 2.6)
	var base: Vector3 = _axis(height - h + 0.3, height, lean)
	var yaw: float = _rng.randf() * PI
	for k: int in 2:
		var cell: int = _side_cell()
		var side := Vector3(cos(yaw + k * PI * 0.5), 0.0, sin(yaw + k * PI * 0.5))
		_cards.add_card(base, Vector3.UP, side, h * FoliageAtlas.aspect(_atlas, cell), h,
				FoliageAtlas.rect(_atlas, cell), Vector2(0.2, 1.0), base, Vector2(0.8, 1.0))
