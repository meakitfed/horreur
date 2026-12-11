class_name HouseMaterials
extends RefCounted
## Matériaux partagés par toutes les maisons (caches statiques) :
## - resolve(nom, teinte) : matériau de env/materials (« brick ») ou du catalogue
##   (« cat:wp_damask_sage », converti en projection triplanaire monde à sa taille réelle),
##   teinté ; teintes arrondies pour que des maisons voisines partagent leurs matériaux ;
## - weathered(mat, mode) : variante ShaderMaterial mouillable par la météo
##   (shaders/house_surface.gdshader, qui inclut weather/shaders/weather_surface.gdshaderinc).
## Point de branchement générique pour toute feature qui crée une surface exposée à la pluie.

enum Wet { WALL, GROUND }

const ENV_DIR := "res://env/materials/"
const SHADER := preload("res://procgen/house/shaders/house_surface.gdshader")
## Pas d'arrondi des teintes (1/48 par canal : invisible, mais beaucoup de partage).
const TINT_STEP := 1.0 / 48.0

static var _base: Dictionary = {} ## nom -> BaseMaterial3D
static var _tinted: Dictionary = {} ## "nom|couleur" -> Material
static var _weathered: Dictionary = {} ## "id|mode|exposition" -> ShaderMaterial


## Matériau de base (non teinté) : env/materials/<nom>.tres ou « cat:<id> » du catalogue.
static func base(name: String) -> BaseMaterial3D:
	if _base.has(name):
		return _base[name]
	var mat: BaseMaterial3D = null
	if name.begins_with("cat:"):
		var entry: AssetEntry = AssetCatalog.load_default().get_entry(StringName(name.substr(4)))
		if entry != null and entry.kind == AssetEntry.Kind.MATERIAL:
			var src: BaseMaterial3D = entry.material() as BaseMaterial3D
			if src != null:
				# Même convention que env/materials : projection triplanaire monde, une répétition
				# de la texture tous les size mètres.
				mat = src.duplicate() as BaseMaterial3D
				var rep: float = maxf(entry.size.x, 0.05)
				mat.uv1_triplanar = true
				mat.uv1_world_triplanar = true
				mat.uv1_triplanar_sharpness = 4.0
				mat.uv1_scale = Vector3.ONE / rep
				mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		if mat == null:
			push_warning("HouseMaterials : matériau de catalogue introuvable « %s »" % name)
			mat = load(ENV_DIR + "plaster_interior.tres") as BaseMaterial3D
	else:
		mat = load(ENV_DIR + name + ".tres") as BaseMaterial3D
	_base[name] = mat
	return mat


## Matériau teinté (couleur multipliée à l'albédo du matériau de base), partagé.
static func resolve(name: String, tint: Color = Color.WHITE) -> Material:
	var c := Color(snappedf(tint.r, TINT_STEP), snappedf(tint.g, TINT_STEP), snappedf(tint.b, TINT_STEP))
	var key: String = "%s|%s" % [name, c.to_html(false)]
	if _tinted.has(key):
		return _tinted[key]
	var b: BaseMaterial3D = base(name)
	var mat: Material = b
	if not c.is_equal_approx(Color.WHITE):
		var m: BaseMaterial3D = b.duplicate() as BaseMaterial3D
		var bc: Color = b.albedo_color
		m.albedo_color = Color(bc.r * c.r, bc.g * c.g, bc.b * c.b) if name.begins_with("cat:") else c
		mat = m
	_tinted[key] = mat
	return mat


## Tire une option de matériau d'un style ({"m", "tint", "jitter", "w"}) et la résout.
static func pick_option(rng: RandomNumberGenerator, options: Array[Dictionary], fallback: String = "plaster_interior") -> Material:
	if options.is_empty():
		return resolve(fallback)
	var weights := PackedFloat32Array()
	for o: Dictionary in options:
		weights.append(float(o.get("w", 1.0)))
	var opt: Dictionary = options[Archetype.pick_index(rng, weights)]
	var tint: Color = opt.get("tint", Color.WHITE)
	var jitter: float = opt.get("jitter", 0.0)
	return resolve(str(opt["m"]), jittered(rng, tint, jitter))


static func jittered(rng: RandomNumberGenerator, c: Color, amount: float) -> Color:
	var k: float = rng.randf_range(1.0 - amount, 1.0 + amount)
	return Color(
		clampf(c.r * k * rng.randf_range(0.96, 1.04), 0.0, 1.0),
		clampf(c.g * k * rng.randf_range(0.96, 1.04), 0.0, 1.0),
		clampf(c.b * k * rng.randf_range(0.96, 1.04), 0.0, 1.0))


## Variante mouillable par la météo d'un matériau PBR triplanaire (partagée). exposure : part
## de la météo appliquée (1 dehors ; sous un trou de toit, moins). Un matériau qui n'est pas un
## BaseMaterial3D est rendu tel quel.
static func weathered(mat: Material, mode: Wet = Wet.WALL, exposure: float = 1.0) -> Material:
	if not mat is BaseMaterial3D:
		return mat
	var key: String = "%d|%d|%.2f" % [mat.get_instance_id(), mode, exposure]
	if _weathered.has(key):
		return _weathered[key]
	var b: BaseMaterial3D = mat
	var sm := ShaderMaterial.new()
	sm.shader = SHADER
	sm.set_shader_parameter(&"albedo_color", b.albedo_color)
	sm.set_shader_parameter(&"albedo_tex", b.albedo_texture)
	if b is ORMMaterial3D:
		sm.set_shader_parameter(&"orm_tex", (b as ORMMaterial3D).orm_texture)
	sm.set_shader_parameter(&"normal_tex", b.normal_texture if b.normal_enabled else null)
	sm.set_shader_parameter(&"normal_scale", b.normal_scale)
	sm.set_shader_parameter(&"roughness_mult", b.roughness)
	sm.set_shader_parameter(&"uv_scale", b.uv1_scale.x)
	sm.set_shader_parameter(&"sharpness", b.uv1_triplanar_sharpness)
	sm.set_shader_parameter(&"wet_mode", int(mode))
	# Poreux : enduit, brique, béton boivent l'eau ; tuiles et bois peint un peu moins.
	sm.set_shader_parameter(&"porosity", 0.6)
	sm.set_shader_parameter(&"exposure", exposure)
	_weathered[key] = sm
	return sm
