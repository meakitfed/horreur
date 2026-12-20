class_name UndergroundPlaceholders
extends RefCounted
## Morceaux provisoires (boîtes et poutres aux dimensions de l'asset Old Mine) et matériaux
## des galeries, utilisés tant que l'asset n'est pas importé. Même convention que
## UndergroundKit.Piece : le long de +X depuis x = 0, au sol, centré en travers.

const WOOD := Color(0.30, 0.21, 0.13)
const WOOD_DARK := Color(0.19, 0.13, 0.08)
const ROCK := Color(0.16, 0.15, 0.14)
const GROUND := Color(0.11, 0.10, 0.09)
const IRON := Color(0.22, 0.17, 0.13)
const EARTH_SHADER: Shader = preload("res://procgen/underground/mine_earth.gdshader")
const PLANKS := "res://env/materials/planks_dark.tres"
## Échelle des UV triplanaires (répétitions par mètre).
const UV_SCALE := 0.35

## Boisage : longueur du tronçon, poteaux (section, retrait vers l'intérieur), chapeau.
const TIMBER_LEN := 3.0
const POST := 0.2
const POST_INSET := 0.17
const POST_STEP := 1.5
const CAP_H := 0.18
## Voie : longueur, écartement des rails, profil des rails, traverses.
const RAIL_LEN := 2.5
const GAUGE := 0.5
const RAIL_W := 0.06
const RAIL_H := 0.09
const SLEEPER_STEP := 0.62
## Wagonnet et caisses.
const CART := Vector3(2.0, 1.1, 0.95)
const CRATE := 0.7

static var _pieces: Dictionary[StringName, UndergroundKit.Piece] = {}
static var _mats: Dictionary[StringName, Material] = {}


static func material(id: StringName) -> Material:
	if _mats.has(id):
		return _mats[id]
	var m := StandardMaterial3D.new()
	var colors: Dictionary[StringName, Color] = {&"wood": WOOD, &"wood_dark": WOOD_DARK, &"rock": ROCK, &"ground": GROUND, &"iron": IRON}
	m.albedo_color = colors.get(id, ROCK)
	m.roughness = 0.6 if id == &"iron" else 0.95
	m.metallic = 0.5 if id == &"iron" else 0.0
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * UV_SCALE
	_mats[id] = m
	return m


## Matériau triplanaire tiré d'un matériau importé (le sol de l'asset), ou le provisoire.
static func ground_from(kit: UndergroundKit) -> Material:
	var src: Material = kit.ground() if kit != null else null
	if src == null or not (src is BaseMaterial3D):
		return material(&"ground")
	if _mats.has(&"kit_ground"):
		return _mats[&"kit_ground"]
	var m: BaseMaterial3D = (src as BaseMaterial3D).duplicate() as BaseMaterial3D
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * UV_SCALE
	_mats[&"kit_ground"] = m
	return m


## Terre des galeries (mine_earth.gdshader), texturée par le sol du kit s'il est importé.
static func earth(kit: UndergroundKit) -> Material:
	var src: Material = kit.ground() if kit != null else null
	var key: StringName = &"earth_kit" if src is BaseMaterial3D else &"earth"
	if _mats.has(key):
		return _mats[key]
	var m := ShaderMaterial.new()
	m.shader = EARTH_SHADER
	if src is BaseMaterial3D:
		var b: BaseMaterial3D = src as BaseMaterial3D
		m.set_shader_parameter(&"has_tex", b.albedo_texture != null)
		m.set_shader_parameter(&"albedo_tex", b.albedo_texture)
		m.set_shader_parameter(&"normal_tex", b.normal_texture)
		if src is ORMMaterial3D:
			m.set_shader_parameter(&"orm_tex", (src as ORMMaterial3D).orm_texture)
	_mats[key] = m
	return m


## Planches du cuvelage (escaliers des caves, cadres de portail), en triplanaire.
static func planks() -> Material:
	if _mats.has(&"planks"):
		return _mats[&"planks"]
	var m: Material = material(&"wood")
	if ResourceLoader.exists(PLANKS):
		var src: BaseMaterial3D = (load(PLANKS) as BaseMaterial3D).duplicate() as BaseMaterial3D
		src.uv1_triplanar = true
		src.uv1_world_triplanar = true
		src.uv1_scale = Vector3.ONE * 0.6
		m = src
	_mats[&"planks"] = m
	return m


static func piece(id: StringName, half_width: float, ceiling: float) -> UndergroundKit.Piece:
	var key := StringName("%s/%.2f/%.2f" % [id, half_width, ceiling])
	if _pieces.has(key):
		return _pieces[key]
	var boxes: Dictionary[StringName, Array] = {}
	match id:
		&"timber":
			_timber(boxes, half_width, ceiling)
		&"rails":
			_rails(boxes)
		&"cart":
			_cart(boxes)
		&"crates":
			_crates(boxes)
	var p := UndergroundKit.Piece.new()
	var box := AABB()
	var first: bool = true
	for mat_id: StringName in boxes:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var solids: Array[UndergroundShapes.Solid] = []
		for b: AABB in boxes[mat_id]:
			solids.append(_box(b))
			box = b if first else box.merge(b)
			first = false
		UndergroundMesher.add_faces(st, solids)
		st.set_material(material(mat_id))
		p.meshes.append(st.commit())
		p.xforms.append(Transform3D.IDENTITY)
	p.x0 = 0.0
	p.length = TIMBER_LEN if id == &"timber" else (RAIL_LEN if id == &"rails" else maxf(box.size.x, 0.01))
	_pieces[key] = p
	return p


static func _timber(out: Dictionary[StringName, Array], hw: float, ceiling: float) -> void:
	var wood: Array = []
	var x: float = POST * 0.5
	while x < TIMBER_LEN:
		for sg: float in [-1.0, 1.0]:
			var z0: float = sg * (hw - POST_INSET)
			wood.append(AABB(Vector3(x - POST * 0.5, 0.0, minf(z0, z0 + sg * POST)), Vector3(POST, ceiling, POST)))
		wood.append(AABB(Vector3(x - POST * 0.5, ceiling - CAP_H, -hw + POST_INSET), Vector3(POST, CAP_H, 2.0 * (hw - POST_INSET))))
		x += POST_STEP
	out[&"wood"] = wood
	# Garnissage : planches le long des parois et du plafond, espacées.
	var planks: Array = []
	for k: int in 4:
		var y: float = 0.35 + k * 0.45
		for sg: float in [-1.0, 1.0]:
			planks.append(AABB(Vector3(0.0, y, sg * (hw - 0.02) - 0.02), Vector3(TIMBER_LEN, 0.22, 0.04)))
	for k: int in 3:
		planks.append(AABB(Vector3(0.0, ceiling - 0.04, -0.8 + k * 0.6), Vector3(TIMBER_LEN, 0.04, 0.3)))
	out[&"wood_dark"] = planks


static func _rails(out: Dictionary[StringName, Array]) -> void:
	var iron: Array = []
	for sg: float in [-1.0, 1.0]:
		iron.append(AABB(Vector3(0.0, 0.06, sg * GAUGE - RAIL_W * 0.5), Vector3(RAIL_LEN, RAIL_H, RAIL_W)))
	out[&"iron"] = iron
	var wood: Array = []
	var x: float = 0.15
	while x < RAIL_LEN:
		wood.append(AABB(Vector3(x, 0.0, -GAUGE - 0.25), Vector3(0.18, 0.07, 2.0 * GAUGE + 0.5)))
		x += SLEEPER_STEP
	out[&"wood_dark"] = wood


static func _cart(out: Dictionary[StringName, Array]) -> void:
	out[&"iron"] = [AABB(Vector3(0.0, 0.35, -CART.z * 0.5), Vector3(CART.x, CART.y - 0.35, CART.z))]
	var wheels: Array = []
	for wx: float in [0.35, CART.x - 0.35]:
		for sg: float in [-1.0, 1.0]:
			wheels.append(AABB(Vector3(wx - 0.18, 0.0, sg * GAUGE - 0.05), Vector3(0.36, 0.36, 0.1)))
	out[&"wood_dark"] = wheels


static func _crates(out: Dictionary[StringName, Array]) -> void:
	out[&"wood"] = [AABB(Vector3(0.0, 0.0, -CRATE * 0.5), Vector3.ONE * CRATE),
		AABB(Vector3(CRATE + 0.05, 0.0, -CRATE * 0.5), Vector3.ONE * CRATE),
		AABB(Vector3(0.3, CRATE, -CRATE * 0.5), Vector3.ONE * CRATE)]


static func _box(b: AABB) -> UndergroundShapes.Solid:
	var s := UndergroundShapes.Solid.new()
	for y: float in [b.position.y, b.end.y]:
		for q: Vector2 in [Vector2(b.position.x, b.position.z), Vector2(b.end.x, b.position.z), Vector2(b.end.x, b.end.z), Vector2(b.position.x, b.end.z)]:
			s.pts.append(Vector3(q.x, y, q.y))
	return s
