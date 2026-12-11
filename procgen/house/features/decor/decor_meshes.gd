class_name DecorMeshes
extends RefCounted
## Maillages du décor : modèles du catalogue (par id, comme le mobilier) et maillages procéduraux
## « @<genre>|<variante>... », construits une fois et partagés par toutes les maisons
## (HouseMeshCache), dessinés en MultiMesh. Ancrage : bas centré (objets posés), dos centré
## (cadres, toiles, verres), haut (rideaux, tringles), coin (toiles d'araignée).
## Ajouter un genre : une entrée dans KINDS (variantes et taille) et une branche dans _build().

## Genres posables par les règles (DecorRule.models) -> nombre de variantes.
const KINDS: Dictionary = {
	"@book": 18, "@paper": 6, "@cloth": 4, "@jar": 4, "@flask": 6, "@candle": 3,
	"@debris": 4, "@splinter": 2, "@drawer": 1,
}
const BOOK_SIZES: Array[Vector3] = [Vector3(0.13, 0.025, 0.2), Vector3(0.16, 0.04, 0.24), Vector3(0.2, 0.055, 0.28)]
const BOOK_COLORS: Array[Color] = [Color(0.32, 0.07, 0.06), Color(0.1, 0.2, 0.12), Color(0.28, 0.18, 0.1),
		Color(0.08, 0.1, 0.22), Color(0.07, 0.065, 0.06), Color(0.45, 0.33, 0.14)]
const JAR_CONTENT: Array[Color] = [Color(0.35, 0.12, 0.06), Color(0.42, 0.3, 0.06), Color(0.18, 0.2, 0.08), Color(0.12, 0.05, 0.08)]
const FLASK_GLASS: Array[Color] = [Color(0.3, 0.14, 0.04, 0.75), Color(0.08, 0.16, 0.45, 0.65), Color(0.75, 0.8, 0.78, 0.3),
		Color(0.85, 0.84, 0.8, 1.0), Color(0.12, 0.3, 0.12, 0.7), Color(0.3, 0.14, 0.04, 0.75)]

static var _mats: Dictionary = {}
static var _sizes: Dictionary = {}


## Clés des variantes d'un genre (pour le tirage avec anti-répétition).
static func variants(kind: String) -> PackedStringArray:
	var out := PackedStringArray()
	match kind:
		"@cloth":
			for v: int in KINDS[kind]:
				for f: String in fabric_ids():
					out.append("@cloth|%d|%s" % [v, f])
		"@drawer":
			for w: String in wood_ids():
				out.append("@drawer|%s" % w)
		_:
			for v: int in int(KINDS.get(kind, 0)):
				out.append("%s|%d" % [kind, v])
	return out


static func fabric_ids() -> PackedStringArray:
	return _ids_of(&"fabric")


static func wood_ids() -> PackedStringArray:
	return _ids_of(&"door_wood")


static func carpet_ids() -> PackedStringArray:
	return _ids_of(&"carpet")


static func _ids_of(cat: StringName) -> PackedStringArray:
	var out := PackedStringArray()
	for e: AssetEntry in AssetCatalog.load_default().query(cat):
		out.append(String(e.id))
	return out


## Taille (x, y, z) d'un objet posé, ancre au bas centré ; catalogue : AssetEntry.size.
static func size_of(key: StringName) -> Vector3:
	if not String(key).begins_with("@"):
		var e: AssetEntry = AssetCatalog.load_default().get_entry(key)
		return e.size if e != null else Vector3.ZERO
	if _sizes.has(key):
		return _sizes[key]
	var f: PackedStringArray = String(key).split("|")
	var v: int = int(f[1]) if f.size() > 1 and f[1].is_valid_int() else 0
	var s := Vector3(0.1, 0.1, 0.1)
	match f[0]:
		"@book":
			s = BOOK_SIZES[v % 3]
		"@paper":
			s = Vector3(0.21, 0.012, 0.297) if v < 4 else Vector3(0.15, 0.01, 0.21)
		"@cloth":
			s = [Vector3(0.55, 0.07, 0.45), Vector3(0.7, 0.05, 0.4), Vector3(0.45, 0.09, 0.4), Vector3(0.9, 0.06, 0.55)][v % 4]
		"@jar":
			var r: float = 0.045 + (v % 2) * 0.015
			s = Vector3(r * 2.0 + 0.006, 0.12 + (v % 3) * 0.03 + 0.015, r * 2.0 + 0.006)
		"@flask":
			s = Vector3(0.06 + (v % 2) * 0.02, 0.12 + (v % 3) * 0.04, 0.06 + (v % 2) * 0.02)
		"@candle":
			s = Vector3(0.1, 0.07 + v * 0.06, 0.1)
		"@debris":
			s = Vector3(0.07 + v * 0.02, 0.035 + (v % 2) * 0.015, 0.06 + v * 0.015)
		"@splinter":
			s = Vector3(0.025, 0.012, 0.25 + v * 0.15)
		"@drawer":
			s = Vector3(0.44, 0.15, 0.38)
	_sizes[key] = s
	return s


## Morceaux à dessiner pour une clé (catalogue ou procédural).
static func parts(key: StringName) -> Array[HouseMeshCache.Part]:
	if not String(key).begins_with("@"):
		var e: AssetEntry = AssetCatalog.load_default().get_entry(key)
		if e == null:
			return []
		return HouseMeshCache.parts(e.id, e.path, e.parts, Transform3D(Basis.from_scale(Vector3.ONE * e.scale), e.offset * e.scale))
	if not HouseMeshCache.has(key):
		HouseMeshCache.register(key, _build(key))
	return HouseMeshCache.parts(key, "", PackedStringArray(), Transform3D.IDENTITY)


static func _part(mesh: Mesh, xf: Transform3D = Transform3D.IDENTITY) -> HouseMeshCache.Part:
	var p := HouseMeshCache.Part.new()
	p.mesh = mesh
	p.xf = xf
	return p


static func _build(key: StringName) -> Array[HouseMeshCache.Part]:
	var f: PackedStringArray = String(key).split("|")
	var v: int = int(f[1]) if f.size() > 1 and f[1].is_valid_int() else 0
	var out: Array[HouseMeshCache.Part] = []
	match f[0]:
		"@book":
			out.append(_part(_book(BOOK_SIZES[v % 3], BOOK_COLORS[int(v / 3.0) % BOOK_COLORS.size()])))
		"@paper":
			out.append(_part(_paper(size_of(key), v)))
		"@cloth":
			out.append(_part(_cloth(size_of(key), v, fabric(f[2]))))
		"@jar":
			out.append_array(_jar(size_of(key), v))
		"@flask":
			out.append_array(_flask(size_of(key), v))
		"@candle":
			out.append_array(_candle(size_of(key), v))
		"@debris":
			var sm := SphereMesh.new()
			sm.radial_segments = 5 + v
			sm.rings = 3
			sm.radius = 0.5
			sm.height = 1.0
			sm.material = mat("plaster")
			var s: Vector3 = size_of(key)
			out.append(_part(sm, Transform3D(Basis(Vector3.UP, v * 0.7).scaled(s), Vector3(0, s.y * 0.5, 0))))
		"@splinter":
			var b := HouseMeshBatch.new()
			var s: Vector3 = size_of(key)
			b.box(mat("splinter"), Vector3(-s.x * 0.5, 0, -s.z * 0.5), Vector3(s.x * 0.5, s.y, s.z * 0.5))
			b.box(mat("splinter"), Vector3(-s.x * 0.3, 0, s.z * 0.5), Vector3(s.x * 0.2, s.y * 0.7, s.z * 0.5 + 0.05))
			out.append(_part(b.commit()))
		"@drawer":
			out.append(_part(_drawer(size_of(key), wood(f[1]))))
		"@rug":
			var b := HouseMeshBatch.new()
			b.box(HouseMaterials.resolve("cat:" + f[1]), Vector3(-0.5, 0.0, -0.5), Vector3(0.5, 1.0, 0.5))
			out.append(_part(b.commit()))
		"@curtain":
			out.append(_part(_curtain(v, fabric(f[2]))))
		"@rod":
			var b := HouseMeshBatch.new()
			b.box(mat("iron"), Vector3(-0.5, -0.5, -0.5), Vector3(0.5, 0.5, 0.5))
			out.append(_part(b.commit()))
		"@cobweb":
			out.append(_part(_cobweb(v)))
		"@canvas":
			var q := QuadMesh.new()
			q.size = Vector2.ONE
			q.material = canvas(StringName(f[1]))
			out.append(_part(q))
		"@frame":
			out.append(_part(_frame(f[1], float(f[2]) / 100.0, float(f[3]) / 100.0, float(f[4]) / 100.0, f[5])))
		"@glass":
			var q := QuadMesh.new()
			q.size = Vector2.ONE
			q.material = glass(v)
			out.append(_part(q))
		"@shard":
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			st.set_normal(Vector3.UP)
			for p: Vector3 in [Vector3(0, 0.002, 0), Vector3(0.05, 0.002, 0.012), Vector3(0.014, 0.002, 0.04),
					Vector3(-0.02, 0.002, -0.01), Vector3(-0.045, 0.002, 0.02), Vector3(-0.03, 0.002, -0.035)]:
				st.set_uv(Vector2(p.x, p.z))
				st.add_vertex(p)
			st.set_material(mat("shard"))
			out.append(_part(st.commit()))
		"@nail":
			var b := HouseMeshBatch.new()
			b.box(mat("iron"), Vector3(-0.002, -0.002, 0.0), Vector3(0.002, 0.002, 0.018))
			b.box(mat("iron"), Vector3(-0.004, -0.004, 0.016), Vector3(0.004, 0.004, 0.019))
			out.append(_part(b.commit()))
	return out


# --- Matériaux --------------------------------------------------------------------------------

static func mat(name: String) -> Material:
	if _mats.has(name):
		return _mats[name]
	var m: Material = null
	match name:
		"plaster":
			m = HouseMaterials.resolve("cat:plaster007", Color(0.85, 0.83, 0.78))
		"splinter":
			m = HouseMaterials.resolve("cat:weathered_planks")
		"iron":
			var s := StandardMaterial3D.new()
			s.albedo_color = Color(0.1, 0.09, 0.08)
			s.metallic = 0.7
			s.roughness = 0.55
			m = s
		"pages":
			var s := StandardMaterial3D.new()
			s.albedo_color = Color(0.72, 0.66, 0.52)
			s.roughness = 0.95
			m = s
		"wax":
			var s := StandardMaterial3D.new()
			s.albedo_color = Color(0.8, 0.76, 0.64)
			s.roughness = 0.55
			m = s
		"brass":
			var s := StandardMaterial3D.new()
			s.albedo_color = Color(0.45, 0.33, 0.15)
			s.metallic = 0.85
			s.roughness = 0.5
			m = s
		"wick":
			var s := StandardMaterial3D.new()
			s.albedo_color = Color(0.03, 0.03, 0.03)
			m = s
		"jar_glass", "shard", "glass_clean":
			var s := StandardMaterial3D.new()
			s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			s.albedo_color = Color(0.6, 0.68, 0.6, 0.3) if name == "jar_glass" else Color(0.8, 0.85, 0.88, 0.35 if name == "shard" else 0.07)
			s.roughness = 0.08
			s.cull_mode = BaseMaterial3D.CULL_DISABLED
			m = s
		"gilt":
			var s := StandardMaterial3D.new()
			s.albedo_texture = DecorTextures.gilt()
			s.metallic = 0.6
			s.roughness = 0.45
			s.uv1_triplanar = true
			s.uv1_scale = Vector3.ONE * 3.0
			m = s
		"backing":
			var s := StandardMaterial3D.new()
			s.albedo_color = Color(0.2, 0.15, 0.1)
			s.roughness = 0.95
			m = s
		_:
			if name.begins_with("cover"):
				var s := StandardMaterial3D.new()
				s.albedo_color = BOOK_COLORS[int(name.substr(5))]
				s.albedo_texture = DecorTextures.grain()
				s.roughness = 0.8
				s.uv1_triplanar = true
				s.uv1_scale = Vector3.ONE * 8.0
				m = s
			elif name.begins_with("paper"):
				var s := StandardMaterial3D.new()
				s.albedo_texture = DecorTextures.paper(int(name.substr(5)))
				s.roughness = 0.92
				s.cull_mode = BaseMaterial3D.CULL_DISABLED
				m = s
			elif name.begins_with("jar_content"):
				var s := StandardMaterial3D.new()
				s.albedo_color = JAR_CONTENT[int(name.substr(11))]
				s.roughness = 0.4
				m = s
			elif name.begins_with("flask"):
				var c: Color = FLASK_GLASS[int(name.substr(5))]
				var s := StandardMaterial3D.new()
				s.albedo_color = c
				s.roughness = 0.12 if c.a < 1.0 else 0.35
				if c.a < 1.0:
					s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				m = s
			elif name.begins_with("cobweb"):
				var s := StandardMaterial3D.new()
				s.albedo_texture = DecorTextures.cobweb(int(name.substr(6)))
				s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				s.cull_mode = BaseMaterial3D.CULL_DISABLED
				s.roughness = 1.0
				s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
				m = s
	_mats[name] = m
	return m


## Tissu du catalogue, visible des deux côtés.
static func fabric(id: String) -> Material:
	var key: String = "fabric:" + id
	if not _mats.has(key):
		var b: BaseMaterial3D = HouseMaterials.base("cat:" + id).duplicate() as BaseMaterial3D
		b.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats[key] = b
	return _mats[key]


static func wood(id: String) -> Material:
	return HouseMaterials.resolve("cat:" + id)


## Toile d'un tableau du catalogue : vernis jauni par le temps.
static func canvas(id: StringName) -> Material:
	var key: String = "canvas:" + String(id)
	if not _mats.has(key):
		var e: AssetEntry = AssetCatalog.load_default().get_entry(id)
		var s := StandardMaterial3D.new()
		s.albedo_texture = e.texture() if e != null else null
		s.albedo_color = Color(0.86, 0.8, 0.68)
		s.roughness = 0.5
		s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		_mats[key] = s
	return _mats[key]


## Vitre d'un cadre : intacte (v < 0) ou fêlée (variante v).
static func glass(v: int) -> Material:
	if v < 0:
		return mat("glass_clean")
	var key: String = "crack%d" % v
	if not _mats.has(key):
		var s := StandardMaterial3D.new()
		s.albedo_texture = DecorTextures.crack(v)
		s.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		s.roughness = 0.1
		_mats[key] = s
	return _mats[key]


# --- Maillages -----------------------------------------------------------------------------

static func _book(s: Vector3, _c: Color) -> Mesh:
	var ci: int = BOOK_COLORS.find(_c)
	var cover: Material = mat("cover%d" % ci)
	var b := HouseMeshBatch.new()
	var t: float = 0.003
	var hx: float = s.x * 0.5
	var hz: float = s.z * 0.5
	b.box(cover, Vector3(-hx, 0, -hz), Vector3(hx, t, hz))
	b.box(cover, Vector3(-hx, s.y - t, -hz), Vector3(hx, s.y, hz))
	b.box(cover, Vector3(-hx, t, -hz), Vector3(-hx + t, s.y - t, hz))
	b.box(mat("pages"), Vector3(-hx + t, t, -hz + 0.004), Vector3(hx - 0.004, s.y - t, hz - 0.004))
	return b.commit()


static func _paper(s: Vector3, v: int) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var nx: int = 4
	var nz: int = 5
	var curl: float = 0.004 + (v % 3) * 0.003
	var pts: Array[Vector3] = []
	for j: int in nz + 1:
		for i: int in nx + 1:
			var u: float = float(i) / nx
			var w: float = float(j) / nz
			var y: float = 0.001 + curl * (pow(absf(u - 0.5) * 2.0, 2.0) + pow(w, 3.0) * (1.0 if v % 2 == 0 else 0.3))
			pts.append(Vector3((u - 0.5) * s.x, y, (w - 0.5) * s.z))
	for j: int in nz:
		for i: int in nx:
			var a: int = j * (nx + 1) + i
			for k: int in [a, a + 1, a + nx + 2, a, a + nx + 2, a + nx + 1]:
				var p: Vector3 = pts[k]
				st.set_uv(Vector2(p.x / s.x + 0.5, p.z / s.z + 0.5))
				st.add_vertex(p)
	st.generate_normals()
	st.set_material(mat("paper%d" % (v % 6)))
	return st.commit()


## Vêtement ou linge froissé : nappe ondulée aux bords retombés, contour irrégulier.
static func _cloth(s: Vector3, v: int, m: Material) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: int = 10
	var rng := RandomNumberGenerator.new()
	rng.seed = 881 + v
	var pts: Array[Vector3] = []
	var fa := Vector2(rng.randf_range(4.0, 9.0), rng.randf_range(4.0, 9.0))
	var ph: float = rng.randf_range(0.0, TAU)
	for j: int in n + 1:
		for i: int in n + 1:
			var u: float = float(i) / n - 0.5
			var w: float = float(j) / n - 0.5
			var edge: float = 1.0 - maxf(absf(u), absf(w)) * 2.0
			var fold: float = (sin(u * fa.x + ph) * cos(w * fa.y - ph * 0.5) * 0.5 + 0.5)
			var y: float = 0.003 + (s.y - 0.006) * fold * smoothstep(0.0, 0.35, edge)
			var jitter := Vector2(rng.randf_range(-0.03, 0.03), rng.randf_range(-0.03, 0.03)) * (1.0 - edge)
			pts.append(Vector3(u * s.x * 0.92 + jitter.x, y, w * s.z * 0.92 + jitter.y))
	for j: int in n:
		for i: int in n:
			var a: int = j * (n + 1) + i
			for k: int in [a, a + 1, a + n + 2, a, a + n + 2, a + n + 1]:
				var p: Vector3 = pts[k]
				st.set_uv(Vector2(p.x, p.z) * 2.0)
				st.add_vertex(p)
	st.generate_normals()
	st.generate_tangents()
	st.set_material(m)
	return st.commit()


static func _jar(s: Vector3, v: int) -> Array[HouseMeshCache.Part]:
	var r: float = s.x * 0.5 - 0.003
	var h: float = s.y - 0.015
	var out: Array[HouseMeshCache.Part] = []
	var body := CylinderMesh.new()
	body.top_radius = r * 0.85
	body.bottom_radius = r
	body.height = h
	body.radial_segments = 14
	body.rings = 1
	body.material = mat("jar_glass")
	var fill: float = h * (0.5 + 0.12 * (v % 3))
	var content := CylinderMesh.new()
	content.top_radius = r - 0.004
	content.bottom_radius = r - 0.004
	content.height = fill
	content.radial_segments = 12
	content.rings = 1
	content.material = mat("jar_content%d" % (v % JAR_CONTENT.size()))
	var lid := CylinderMesh.new()
	lid.top_radius = r * 0.85 + 0.003
	lid.bottom_radius = r * 0.85 + 0.003
	lid.height = 0.015
	lid.radial_segments = 14
	lid.rings = 1
	lid.material = HouseMaterials.resolve("cat:rusty_metal_02") if v != 2 else mat("iron")
	out.append(_part(content, Transform3D(Basis.IDENTITY, Vector3(0, fill * 0.5 + 0.002, 0))))
	out.append(_part(body, Transform3D(Basis.IDENTITY, Vector3(0, h * 0.5, 0))))
	out.append(_part(lid, Transform3D(Basis.IDENTITY, Vector3(0, h + 0.0075, 0))))
	return out


static func _flask(s: Vector3, v: int) -> Array[HouseMeshCache.Part]:
	var m: Material = mat("flask%d" % v)
	var r: float = s.x * 0.5
	var body_h: float = s.y * 0.7
	var body := CylinderMesh.new()
	body.top_radius = r * (0.9 if v % 2 == 0 else 0.6)
	body.bottom_radius = r
	body.height = body_h
	body.radial_segments = 12
	body.rings = 2
	body.material = m
	var neck := CylinderMesh.new()
	neck.top_radius = r * 0.35
	neck.bottom_radius = r * 0.45
	neck.height = s.y * 0.22
	neck.radial_segments = 10
	neck.rings = 1
	neck.material = m
	var cap := CylinderMesh.new()
	cap.top_radius = r * 0.42
	cap.bottom_radius = r * 0.42
	cap.height = s.y * 0.08
	cap.radial_segments = 10
	cap.rings = 1
	cap.material = mat("iron") if v % 3 == 0 else mat("wick")
	return [_part(body, Transform3D(Basis.IDENTITY, Vector3(0, body_h * 0.5, 0))),
		_part(neck, Transform3D(Basis.IDENTITY, Vector3(0, body_h + s.y * 0.11, 0))),
		_part(cap, Transform3D(Basis.IDENTITY, Vector3(0, s.y * 0.96, 0)))]


static func _candle(s: Vector3, v: int) -> Array[HouseMeshCache.Part]:
	var dish := CylinderMesh.new()
	dish.top_radius = s.x * 0.5
	dish.bottom_radius = s.x * 0.42
	dish.height = 0.012
	dish.radial_segments = 16
	dish.rings = 1
	dish.material = mat("brass")
	var wax_h: float = s.y - 0.012 - 0.008
	var wax := CylinderMesh.new()
	wax.top_radius = 0.011 + v * 0.002
	wax.bottom_radius = 0.013 + v * 0.002
	wax.height = wax_h
	wax.radial_segments = 10
	wax.rings = 1
	wax.material = mat("wax")
	var wick := CylinderMesh.new()
	wick.top_radius = 0.0012
	wick.bottom_radius = 0.0015
	wick.height = 0.008
	wick.radial_segments = 4
	wick.rings = 1
	wick.material = mat("wick")
	return [_part(dish, Transform3D(Basis.IDENTITY, Vector3(0, 0.006, 0))),
		_part(wax, Transform3D(Basis.IDENTITY, Vector3(0, 0.012 + wax_h * 0.5, 0))),
		_part(wick, Transform3D(Basis.IDENTITY, Vector3(0, s.y - 0.004, 0)))]


## Tiroir arraché : fond, flancs, dos, façade plus haute, bouton.
static func _drawer(s: Vector3, m: Material) -> Mesh:
	var b := HouseMeshBatch.new()
	var t: float = 0.012
	var hx: float = s.x * 0.5
	var hz: float = s.z * 0.5
	var h: float = s.y - 0.02
	b.box(m, Vector3(-hx + t, 0, -hz + t), Vector3(hx - t, 0.008, hz - 0.02))
	b.box(m, Vector3(-hx + t, 0, -hz), Vector3(-hx + 2 * t, h, hz - 0.02))
	b.box(m, Vector3(hx - 2 * t, 0, -hz), Vector3(hx - t, h, hz - 0.02))
	b.box(m, Vector3(-hx + t, 0, -hz), Vector3(hx - t, h, -hz + t))
	b.box(m, Vector3(-hx, 0, hz - 0.02), Vector3(hx, s.y, hz - 0.005))
	b.box(mat("brass"), Vector3(-0.02, s.y * 0.45, hz - 0.005), Vector3(0.02, s.y * 0.6, hz))
	return b.commit()


## Pan de rideau : largeur 1 (x de -0,5 à 0,5), hauteur 1 sous le haut (y de 0 à -1), plis en z
## (amplitude 0,5 : l'échelle z de la transformation donne la profondeur des plis).
## Variantes impaires : bas déchiré.
static func _curtain(v: int, m: Material) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols: int = 28
	var rows: int = 6
	var pleats: float = 4.0 + (v % 3)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4400 + v
	var hem := PackedFloat32Array()
	for i: int in cols + 1:
		hem.append(rng.randf_range(0.0, 0.12) if v % 2 == 1 else rng.randf_range(0.0, 0.01))
	var pts: Array[Vector3] = []
	for j: int in rows + 1:
		for i: int in cols + 1:
			var u: float = float(i) / cols
			var w: float = float(j) / rows
			var y: float = -w * (1.0 - hem[i] * w)
			# Plis plus marqués vers le bas.
			var z: float = sin(u * pleats * TAU) * 0.5 * (0.6 + 0.4 * w)
			pts.append(Vector3(u - 0.5, y, z))
	for j: int in rows:
		for i: int in cols:
			var a: int = j * (cols + 1) + i
			for k: int in [a, a + 1, a + cols + 2, a, a + cols + 2, a + cols + 1]:
				var p: Vector3 = pts[k]
				st.set_uv(Vector2(p.x, -p.y) * 4.0)
				st.add_vertex(p)
	st.generate_normals()
	st.generate_tangents()
	st.set_material(m)
	return st.commit()


## Toile d'araignée de coin : triangle (1, 0, 0), (0, 0, 1), (0, -1, 0) dans le repère du coin.
static func _cobweb(v: int) -> Mesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n: Vector3 = Vector3(1, -1, 1).normalized()
	for pair: Array in [[Vector3(1, 0, 0), Vector2(1, 0)], [Vector3(0, 0, 1), Vector2(0, 1)], [Vector3(0, -1, 0), Vector2(0, 0)]]:
		st.set_normal(n)
		st.set_uv(pair[1])
		st.add_vertex(pair[0])
	st.set_material(mat("cobweb%d" % v))
	return st.commit()


## Cadre autour d'une toile w x h (centrée, dos en z = 0), bordure b, profondeur selon le style :
## simple (baguette plate), moulded (profil à gradins), gilt (gradins dorés écaillés, perle),
## matériau bois du catalogue (ignoré pour gilt).
static func _frame(style: String, w: float, h: float, b: float, wood_id: String) -> Mesh:
	var batch := HouseMeshBatch.new()
	var m: Material = mat("gilt") if style == "gilt" else (HouseMaterials.resolve("cat:" + wood_id, Color(0.55, 0.5, 0.45)) if style == "simple" else wood(wood_id))
	var d: float = 0.025 if style == "simple" else (0.045 if style == "moulded" else 0.06)
	var hw: float = w * 0.5
	var hh: float = h * 0.5
	# Fond (carton) derrière la toile.
	batch.box(mat("backing"), Vector3(-hw - 0.002, -hh - 0.002, 0.0), Vector3(hw + 0.002, hh + 0.002, 0.006))
	var rings: Array[Vector3] = []  # (retrait depuis l'extérieur, largeur, profondeur)
	match style:
		"simple":
			rings = [Vector3(0.0, b, d)]
		"moulded":
			rings = [Vector3(0.0, b * 0.35, d * 0.6), Vector3(b * 0.3, b * 0.45, d), Vector3(b * 0.72, b * 0.28, d * 0.75)]
		_:
			rings = [Vector3(0.0, b * 0.25, d * 0.55), Vector3(b * 0.2, b * 0.35, d), Vector3(b * 0.5, b * 0.2, d * 0.85),
					Vector3(b * 0.66, b * 0.12, d * 0.95), Vector3(b * 0.75, b * 0.25, d * 0.7)]
	for r: Vector3 in rings:
		var ox: float = hw + b - r.x
		var oy: float = hh + b - r.x
		var ix: float = ox - r.y
		var iy: float = oy - r.y
		batch.box(m, Vector3(-ox, iy, 0.0), Vector3(ox, oy, r.z))
		batch.box(m, Vector3(-ox, -oy, 0.0), Vector3(ox, -iy, r.z))
		batch.box(m, Vector3(-ox, -iy, 0.0), Vector3(-ix, iy, r.z))
		batch.box(m, Vector3(ix, -iy, 0.0), Vector3(ox, iy, r.z))
	if style == "gilt":
		# Ornements d'angle.
		for sx: float in [-1.0, 1.0]:
			for sy: float in [-1.0, 1.0]:
				var c := Vector3(sx * (hw + b * 0.5), sy * (hh + b * 0.5), 0.0)
				batch.box(m, c + Vector3(-b * 0.4, -b * 0.4, 0.0), c + Vector3(b * 0.4, b * 0.4, d * 1.15))
	return batch.commit()


## Profondeur d'un cadre procédural (z du dos à la face avant) et position z de la toile.
static func frame_depth(style: String) -> float:
	return 0.025 if style == "simple" else (0.045 if style == "moulded" else 0.069)


static func canvas_z(style: String) -> float:
	return 0.007 if style == "simple" else 0.012
