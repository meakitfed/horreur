class_name LightingModels
extends RefCounted
## Modèles de l'éclairage : luminaires procéduraux (ampoule sur fil, plafonnier en opaline,
## suspension émaillée, réglette à tube, applique tulipe, lampe de chevet, lampadaire),
## interrupteurs d'époque (bouton rotatif, bascule, touche), et modèles du catalogue avec leurs
## surfaces lumineuses détectées.
## Repère d'un luminaire : origine au point de fixation ; plafond : le luminaire pend vers -Y ;
## mur : Z sort du mur vers la pièce ; posé : origine en bas, Y vers le haut.
## Les morceaux statiques de toute une maison sont fusionnés en un seul maillage (Merge) : une
## surface par matériau. Les surfaces lumineuses ont un matériau propre à chaque circuit
## (émission pilotée par le niveau de la lumière).
## Ajouter un modèle procédural : 1 fonction _<nom>() + 1 ligne dans PROCEDURAL.

## Morceau de modèle : maillage partagé, transformation dans le repère du luminaire, facteur
## de lueur (0 = statique).
class Piece:
	var mesh: Mesh
	var xf := Transform3D.IDENTITY
	var glow: float = 0.0

	func _init(p_mesh: Mesh, p_xf: Transform3D, p_glow: float = 0.0) -> void:
		mesh = p_mesh
		xf = p_xf
		glow = p_glow


## Fusion de maillages par matériau (SurfaceTool.append_from) : un seul MeshInstance3D.
class Merge:
	var _tools: Dictionary = {} ## Material -> SurfaceTool
	var _order: Array[Material] = []

	func add(mesh: Mesh, xf: Transform3D, override: Material = null) -> void:
		for i: int in mesh.get_surface_count():
			var mat: Material = override if override != null else mesh.surface_get_material(i)
			if not _tools.has(mat):
				var st := SurfaceTool.new()
				_tools[mat] = st
				_order.append(mat)
			(_tools[mat] as SurfaceTool).append_from(mesh, i, xf)

	func is_empty() -> bool:
		return _order.is_empty()

	func commit() -> ArrayMesh:
		var out := ArrayMesh.new()
		for mat: Material in _order:
			var st: SurfaceTool = _tools[mat]
			st.commit(out)
			out.surface_set_material(out.get_surface_count() - 1, mat)
		return out


## Modèles procéduraux : nom -> hauteur sous la fixation hors fil (m), pour la hauteur libre.
const PROCEDURAL: Dictionary = {
	&"bare_bulb": 0.12,
	&"bowl": 0.12,
	&"enamel_pendant": 0.2,
	&"tube": 0.09,
	&"tulip_sconce": 0.0,
	&"table_lamp": 0.0,
	&"floor_lamp": 0.0,
}
## Facteur de l'émission (énergie) au niveau 1.
const GLOW_ENERGY := 4.0
## Couleur de rougeoiement d'un filament sous-alimenté.
const EMBER := Color(1.0, 0.36, 0.1)

static var _mats: Dictionary = {}
static var _meshes: Dictionary = {}


# --- Matériaux ----------------------------------------------------------------------------

static func mat(key: StringName) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.resource_name = "light_" + String(key)
	match key:
		&"porcelain":
			_set_pbr(m, Color(0.9, 0.88, 0.83), 0.0, 0.18)
		&"plaster":
			_set_pbr(m, Color(0.78, 0.76, 0.71), 0.0, 0.9)
		&"bakelite":
			_set_pbr(m, Color(0.13, 0.08, 0.05), 0.0, 0.3)
		&"brass":
			_set_pbr(m, Color(0.7, 0.53, 0.29), 1.0, 0.4)
		&"iron":
			_set_pbr(m, Color(0.09, 0.09, 0.085), 0.6, 0.55)
		&"cord":
			_set_pbr(m, Color(0.06, 0.05, 0.045), 0.0, 0.85)
		&"enamel_out":
			_set_pbr(m, Color(0.2, 0.3, 0.24), 0.1, 0.3)
		&"enamel_in":
			_set_pbr(m, Color(0.88, 0.87, 0.82), 0.0, 0.25)
			m.cull_mode = BaseMaterial3D.CULL_FRONT
			m.set_meta(&"glow", 0.12)
		&"batten":
			_set_pbr(m, Color(0.72, 0.72, 0.68), 0.3, 0.5)
		&"ceramic":
			_set_pbr(m, Color(0.42, 0.33, 0.26), 0.0, 0.25)
		&"wood":
			_set_pbr(m, Color(0.33, 0.23, 0.15), 0.0, 0.7)
		&"fabric":
			_set_pbr(m, Color(0.82, 0.74, 0.58), 0.0, 0.95)
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.set_meta(&"glow", 0.35)
		&"opal":
			_set_pbr(m, Color(0.93, 0.92, 0.88), 0.0, 0.15)
			m.set_meta(&"glow", 0.9)
		&"frosted":
			_set_pbr(m, Color(0.92, 0.88, 0.8), 0.0, 0.2)
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.set_meta(&"glow", 0.8)
		&"filament":
			_set_pbr(m, Color(0.95, 0.9, 0.8), 0.0, 0.3)
			m.set_meta(&"glow", 1.0)
		&"tube_glass":
			_set_pbr(m, Color(0.92, 0.94, 0.95), 0.0, 0.15)
			m.set_meta(&"glow", 1.0)
		_:
			_set_pbr(m, Color(0.5, 0.5, 0.5), 0.0, 0.5)
	_mats[key] = m
	return m


static func _set_pbr(m: StandardMaterial3D, c: Color, metal: float, rough: float) -> void:
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough


## Matériau coloré d'un interrupteur (partagé par couleur).
static func switch_mat(c: Color, metal: float, rough: float) -> StandardMaterial3D:
	var key := StringName("sw_%s_%.2f_%.2f" % [c.to_html(false), metal, rough])
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.resource_name = String(key)
		_set_pbr(m, c, metal, rough)
		_mats[key] = m
	return _mats[key]


## Facteur de lueur d'une surface (0 = ne s'allume pas) : méta « glow » des matériaux
## procéduraux ; pour le catalogue, matériaux émissifs ou nommés ampoule / lampe / verre.
static func glow_factor(m: Material) -> float:
	if m == null:
		return 0.0
	if m.has_meta(&"glow"):
		return float(m.get_meta(&"glow"))
	if not m is BaseMaterial3D:
		return 0.0
	var n: String = m.resource_name.to_lower()
	if n.ends_with("_glass"):
		return 0.5
	if n.ends_with("_bulb") or n.ends_with("_lamp") or n.ends_with("_light") or n.begins_with("lamps_"):
		return 1.0
	return 1.0 if (m as BaseMaterial3D).emission_enabled else 0.0


## Copie d'un matériau lumineux, propre à un circuit, éteinte.
static func glow_copy(m: Material) -> BaseMaterial3D:
	var src: BaseMaterial3D = m as BaseMaterial3D
	var d: BaseMaterial3D = src.duplicate() as BaseMaterial3D
	if src.emission_texture == null or not src.emission_enabled:
		d.set_meta(&"flat_glow", true)
		d.emission = Color(1.0, 0.8, 0.55)
	d.emission_enabled = true
	d.emission_energy_multiplier = 0.0
	return d


# --- Maillages primitifs partagés -----------------------------------------------------------

## Cylindre d'axe Y, de hauteur 1 (mis à l'échelle par la transformation), rayons r0 (haut) et r1 (bas).
static func cyl(m: Material, r_top: float, r_bottom: float, caps: bool = true, segs: int = 16) -> Mesh:
	var key := "cyl/%s/%.4f/%.4f/%s/%d" % [m.resource_name, r_top, r_bottom, caps, segs]
	if not _meshes.has(key):
		var c := CylinderMesh.new()
		c.top_radius = r_top
		c.bottom_radius = r_bottom
		c.height = 1.0
		c.radial_segments = segs
		c.rings = 1
		c.cap_top = caps
		c.cap_bottom = caps
		c.material = m
		_meshes[key] = c
	return _meshes[key]


static func sphere(m: Material, r: float, hemi: bool = false, segs: int = 16) -> Mesh:
	var key := "sph/%s/%.4f/%s" % [m.resource_name, r, hemi]
	if not _meshes.has(key):
		var s := SphereMesh.new()
		s.radius = r
		s.height = r if hemi else r * 2.0
		s.is_hemisphere = hemi
		s.radial_segments = segs
		s.rings = maxi(4, segs / 2)
		s.material = m
		_meshes[key] = s
	return _meshes[key]


static func box(m: Material) -> Mesh:
	var key := "box/%s" % m.resource_name
	if not _meshes.has(key):
		var b := BoxMesh.new()
		b.size = Vector3.ONE
		b.material = m
		_meshes[key] = b
	return _meshes[key]


## Transformation : cylindre d'axe Y de hauteur h centré en c.
static func y_span(c: Vector3, h: float) -> Transform3D:
	return Transform3D(Basis.from_scale(Vector3(1.0, h, 1.0)), c)


## Cylindre d'axe Z (sortant du mur), profondeur h, centré en c.
static func z_span(c: Vector3, h: float) -> Transform3D:
	return Transform3D(Basis(Vector3.RIGHT, PI * 0.5) * Basis.from_scale(Vector3(1.0, h, 1.0)), c)


static func box_at(c: Vector3, size: Vector3, b: Basis = Basis.IDENTITY) -> Transform3D:
	return Transform3D(b * Basis.from_scale(size), c)


# --- Luminaires procéduraux -----------------------------------------------------------------

## Morceaux d'un modèle procédural (drop : longueur du fil ou de la tige).
static func procedural(name: StringName, drop: float) -> Array[Piece]:
	match name:
		&"bare_bulb":
			return _bare_bulb(drop)
		&"bowl":
			return _bowl()
		&"enamel_pendant":
			return _enamel_pendant(drop)
		&"tube":
			return _tube()
		&"tulip_sconce":
			return _tulip_sconce()
		&"table_lamp":
			return _table_lamp()
		&"floor_lamp":
			return _floor_lamp()
	return []


## Position par défaut de la source (repère du luminaire) d'un modèle procédural.
static func procedural_light(name: StringName, drop: float) -> Vector3:
	match name:
		&"bare_bulb":
			return Vector3(0.0, -drop - 0.13, 0.0)
		&"bowl":
			return Vector3(0.0, -0.07, 0.0)
		&"enamel_pendant":
			return Vector3(0.0, -drop - 0.12, 0.0)
		&"tube":
			return Vector3(0.0, -0.07, 0.0)
		&"tulip_sconce":
			return Vector3(0.0, 0.07, 0.17)
		&"table_lamp":
			return Vector3(0.0, 0.38, 0.0)
		&"floor_lamp":
			return Vector3(0.0, 1.42, 0.0)
	return Vector3.ZERO


## Rosace au plafond.
static func _rose(out: Array[Piece], r: float) -> void:
	out.append(Piece.new(cyl(mat(&"plaster"), r * 0.8, r), y_span(Vector3(0.0, -0.012, 0.0), 0.024)))


## Ampoule nue : rosace, fil torsadé, douille en bakélite ; l'ampoule elle-même est le modèle du
## catalogue (bulb_model), avec un filament lumineux dedans.
static func _bare_bulb(drop: float) -> Array[Piece]:
	var out: Array[Piece] = []
	_rose(out, 0.045)
	out.append(Piece.new(cyl(mat(&"cord"), 0.0035, 0.0035, true, 6), y_span(Vector3(0.0, -0.024 - drop * 0.5, 0.0), drop)))
	out.append(Piece.new(cyl(mat(&"bakelite"), 0.017, 0.021), y_span(Vector3(0.0, -0.024 - drop - 0.028, 0.0), 0.056)))
	out.append(Piece.new(sphere(mat(&"filament"), 0.011, false, 8), Transform3D(Basis.from_scale(Vector3(1.0, 1.6, 1.0)), Vector3(0.0, -drop - 0.13, 0.0)), 1.0))
	return out


## Plafonnier en opaline : platine de laiton, coupe d'opaline aplatie, bouton de fixation.
static func _bowl() -> Array[Piece]:
	var out: Array[Piece] = []
	out.append(Piece.new(cyl(mat(&"brass"), 0.085, 0.1), y_span(Vector3(0.0, -0.012, 0.0), 0.024)))
	var dome := Basis(Vector3.RIGHT, PI) * Basis.from_scale(Vector3(1.0, 0.62, 1.0))
	out.append(Piece.new(sphere(mat(&"opal"), 0.17, true, 24), Transform3D(dome, Vector3(0.0, -0.024, 0.0)), 0.9))
	out.append(Piece.new(sphere(mat(&"brass"), 0.014, false, 8), Transform3D(Basis.IDENTITY, Vector3(0.0, -0.024 - 0.105, 0.0))))
	return out


## Suspension émaillée : rosace, fil, chapeau, abat-jour conique (vert dehors, blanc dedans).
static func _enamel_pendant(drop: float) -> Array[Piece]:
	var out: Array[Piece] = []
	_rose(out, 0.05)
	out.append(Piece.new(cyl(mat(&"cord"), 0.004, 0.004, true, 6), y_span(Vector3(0.0, -0.024 - drop * 0.5, 0.0), drop)))
	var top: float = -0.024 - drop
	out.append(Piece.new(cyl(mat(&"enamel_out"), 0.022, 0.03), y_span(Vector3(0.0, top - 0.025, 0.0), 0.05)))
	out.append(Piece.new(cyl(mat(&"enamel_out"), 0.03, 0.2, false, 24), y_span(Vector3(0.0, top - 0.05 - 0.07, 0.0), 0.14)))
	out.append(Piece.new(cyl(mat(&"enamel_in"), 0.028, 0.194, false, 24), y_span(Vector3(0.0, top - 0.05 - 0.07, 0.0), 0.138), 0.12))
	out.append(Piece.new(sphere(mat(&"filament"), 0.03, false, 10), Transform3D(Basis.IDENTITY, Vector3(0.0, top - 0.12, 0.0)), 1.0))
	return out


## Réglette à tube : boîtier en tôle, embouts, tube.
static func _tube() -> Array[Piece]:
	var out: Array[Piece] = []
	out.append(Piece.new(box(mat(&"batten")), box_at(Vector3(0.0, -0.022, 0.0), Vector3(1.24, 0.044, 0.07))))
	for sx: float in [-1.0, 1.0]:
		out.append(Piece.new(box(mat(&"batten")), box_at(Vector3(sx * 0.6, -0.055, 0.0), Vector3(0.03, 0.03, 0.04))))
	var along := Basis(Vector3.BACK, PI * 0.5)
	out.append(Piece.new(cyl(mat(&"tube_glass"), 0.013, 0.013, true, 10), Transform3D(along * Basis.from_scale(Vector3(1.0, 1.17, 1.0)), Vector3(0.0, -0.064, 0.0)), 1.0))
	return out


## Applique tulipe : platine ronde, bras, tulipe en verre dépoli ouverte vers le haut.
static func _tulip_sconce() -> Array[Piece]:
	var out: Array[Piece] = []
	out.append(Piece.new(cyl(mat(&"brass"), 0.055, 0.06), z_span(Vector3(0.0, 0.0, 0.008), 0.016)))
	out.append(Piece.new(cyl(mat(&"brass"), 0.007, 0.007, true, 8), z_span(Vector3(0.0, 0.0, 0.09), 0.16)))
	out.append(Piece.new(cyl(mat(&"brass"), 0.007, 0.007, true, 8), y_span(Vector3(0.0, 0.02, 0.17), 0.04)))
	out.append(Piece.new(cyl(mat(&"brass"), 0.02, 0.016), y_span(Vector3(0.0, 0.045, 0.17), 0.03)))
	out.append(Piece.new(cyl(mat(&"frosted"), 0.08, 0.028, false, 20), y_span(Vector3(0.0, 0.1, 0.17), 0.11), 0.8))
	out.append(Piece.new(sphere(mat(&"filament"), 0.022, false, 8), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.08, 0.17)), 1.0))
	return out


## Lampe de chevet : socle, pied en céramique, douille, abat-jour en tissu, molette.
static func _table_lamp() -> Array[Piece]:
	var out: Array[Piece] = []
	out.append(Piece.new(cyl(mat(&"brass"), 0.07, 0.078), y_span(Vector3(0.0, 0.012, 0.0), 0.024)))
	out.append(Piece.new(sphere(mat(&"ceramic"), 0.068, false, 16), Transform3D(Basis.from_scale(Vector3(1.0, 1.35, 1.0)), Vector3(0.0, 0.11, 0.0))))
	out.append(Piece.new(cyl(mat(&"brass"), 0.008, 0.008, true, 8), y_span(Vector3(0.0, 0.25, 0.0), 0.08)))
	out.append(Piece.new(cyl(mat(&"bakelite"), 0.017, 0.02), y_span(Vector3(0.0, 0.31, 0.0), 0.05)))
	out.append(Piece.new(cyl(mat(&"bakelite"), 0.007, 0.007, true, 8), z_span(Vector3(0.0, 0.31, 0.025), 0.02)))
	out.append(Piece.new(cyl(mat(&"fabric"), 0.09, 0.15, false, 24), y_span(Vector3(0.0, 0.39, 0.0), 0.18), 0.35))
	out.append(Piece.new(sphere(mat(&"filament"), 0.028, false, 10), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.37, 0.0)), 1.0))
	return out


## Lampadaire : socle lesté, fût, abat-jour.
static func _floor_lamp() -> Array[Piece]:
	var out: Array[Piece] = []
	out.append(Piece.new(cyl(mat(&"iron"), 0.15, 0.16), y_span(Vector3(0.0, 0.015, 0.0), 0.03)))
	out.append(Piece.new(cyl(mat(&"brass"), 0.011, 0.013, true, 10), y_span(Vector3(0.0, 0.72, 0.0), 1.38)))
	out.append(Piece.new(cyl(mat(&"bakelite"), 0.018, 0.02), y_span(Vector3(0.0, 1.42, 0.0), 0.05)))
	out.append(Piece.new(cyl(mat(&"fabric"), 0.13, 0.23, false, 24), y_span(Vector3(0.0, 1.47, 0.0), 0.26), 0.35))
	out.append(Piece.new(sphere(mat(&"filament"), 0.03, false, 10), Transform3D(Basis.IDENTITY, Vector3(0.0, 1.43, 0.0)), 1.0))
	return out


# --- Modèles du catalogue -------------------------------------------------------------------

## Morceaux d'un modèle du catalogue (partagés par HouseMeshCache), ancrage du catalogue.
static func catalog_parts(id: StringName) -> Array[HouseMeshCache.Part]:
	var e: AssetEntry = AssetCatalog.load_default().get_entry(id)
	if e == null or e.kind != AssetEntry.Kind.MODEL:
		return []
	var root := Transform3D(Basis.from_scale(Vector3.ONE * e.scale), e.offset * e.scale)
	return HouseMeshCache.parts(id, e.path, e.parts, root)


static func catalog_size(id: StringName) -> Vector3:
	var e: AssetEntry = AssetCatalog.load_default().get_entry(id)
	return e.size if e != null else Vector3.ZERO


## Hauteur du luminaire sous sa fixation (plafond), fil compris.
static func hang_height(fx: LightFixture, drop: float) -> float:
	var h: float = 0.0
	if fx.model.begins_with("proc:"):
		h = float(PROCEDURAL.get(StringName(fx.model.substr(5)), 0.1)) + drop
	else:
		h = catalog_size(StringName(fx.model)).y
	if fx.bulb_model != "" and not fx.model.begins_with("proc:"):
		h += catalog_size(StringName(fx.bulb_model)).y
	return h


## Position par défaut de la source pour un modèle du catalogue.
static func catalog_light(fx: LightFixture) -> Vector3:
	var s: Vector3 = catalog_size(StringName(fx.model))
	match fx.mount:
		LightFixture.Mount.CEILING:
			if fx.bulb_model != "":
				return Vector3(0.0, -s.y - 0.05, 0.0)
			return Vector3(0.0, -s.y * 0.62, 0.0)
		LightFixture.Mount.WALL:
			return Vector3(0.0, 0.0, s.z * 0.65)
	return Vector3(0.0, s.y * 0.75, 0.0)


# --- Interrupteurs --------------------------------------------------------------------------

## Morceaux fixes d'un interrupteur (repère : centre de la plaque sur le mur, Z vers la pièce).
static func switch_static(style: LightSwitchStyle) -> Array[Piece]:
	var plate: Material = switch_mat(style.plate_color, style.plate_metallic, style.plate_roughness)
	var out: Array[Piece] = []
	match style.model:
		LightSwitchStyle.Model.ROTARY:
			out.append(Piece.new(cyl(plate, 0.034, 0.038, true, 24), z_span(Vector3(0.0, 0.0, 0.012), 0.024)))
			out.append(Piece.new(cyl(plate, 0.026, 0.03, true, 24), z_span(Vector3(0.0, 0.0, 0.03), 0.012)))
		LightSwitchStyle.Model.TOGGLE:
			out.append(Piece.new(box(plate), box_at(Vector3(0.0, 0.0, 0.004), Vector3(0.072, 0.114, 0.008))))
			out.append(Piece.new(cyl(plate, 0.009, 0.01, true, 12), z_span(Vector3(0.0, 0.0, 0.011), 0.007)))
			for sy: float in [-1.0, 1.0]:
				out.append(Piece.new(cyl(mat(&"brass"), 0.004, 0.004, true, 8), z_span(Vector3(0.0, sy * 0.042, 0.009), 0.002)))
		LightSwitchStyle.Model.ROCKER:
			out.append(Piece.new(box(plate), box_at(Vector3(0.0, 0.0, 0.004), Vector3(0.082, 0.082, 0.008))))
			out.append(Piece.new(box(plate), box_at(Vector3(0.0, 0.0, 0.009), Vector3(0.052, 0.062, 0.004))))
	return out


## Organe mobile (repère du pivot) : manette, levier ou touche.
static func switch_lever(style: LightSwitchStyle) -> Array[Piece]:
	var knob: Material = switch_mat(style.knob_color, style.knob_metallic, style.knob_roughness)
	var out: Array[Piece] = []
	match style.model:
		LightSwitchStyle.Model.ROTARY:
			out.append(Piece.new(box(knob), box_at(Vector3(0.0, 0.0, 0.006), Vector3(0.052, 0.013, 0.014))))
			out.append(Piece.new(cyl(knob, 0.009, 0.01, true, 12), z_span(Vector3(0.0, 0.0, 0.004), 0.01)))
		LightSwitchStyle.Model.TOGGLE:
			out.append(Piece.new(cyl(knob, 0.0035, 0.0045, true, 8), z_span(Vector3(0.0, 0.0, 0.012), 0.024)))
			out.append(Piece.new(sphere(knob, 0.005, false, 8), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.024))))
		LightSwitchStyle.Model.ROCKER:
			out.append(Piece.new(box(knob), box_at(Vector3(0.0, 0.0, 0.004), Vector3(0.044, 0.056, 0.008))))
	return out


## Pivot de l'organe mobile (repère de l'interrupteur) et sa rotation selon l'état.
static func lever_xf(style: LightSwitchStyle, on: bool) -> Transform3D:
	match style.model:
		LightSwitchStyle.Model.ROTARY:
			return Transform3D(Basis(Vector3.BACK, PI * 0.5 if on else 0.0), Vector3(0.0, 0.0, 0.036))
		LightSwitchStyle.Model.TOGGLE:
			return Transform3D(Basis(Vector3.RIGHT, -0.5 if on else 0.5), Vector3(0.0, 0.0, 0.013))
	return Transform3D(Basis(Vector3.RIGHT, -0.12 if on else 0.12), Vector3(0.0, 0.0, 0.011))


## Gaine de fil apparente (moulure) du haut de l'interrupteur au plafond.
static func conduit(style: LightSwitchStyle, length: float) -> Piece:
	var m: Material = mat(&"wood") if style.model == LightSwitchStyle.Model.ROTARY else switch_mat(style.plate_color, 0.0, 0.5)
	return Piece.new(box(m), box_at(Vector3(0.0, 0.04 + length * 0.5, 0.008), Vector3(0.024, length, 0.016)))
