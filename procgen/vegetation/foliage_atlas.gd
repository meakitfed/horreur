class_name FoliageAtlas
extends RefCounted
## Atlas de cartes de feuillage (assets/vegetation/, rendus depuis des modèles Poly Haven CC0 par
## tools/vegetation/render_cards.py) et matériaux partagés de la végétation.
## Atlas 3x3 : ligne = plant (a, b, c), colonne = vue (côté 0°, côté 90°, dessus). Rectangles UV
## serrés sur le contenu (origine en haut à gauche, tools/vegetation/bounds.py) : pour une vue de
## côté, le pied de la plante est au bas du rectangle.

enum Atlas { FIR, PINE, SHRUB, GRASS }

const RECTS: Array[Array] = [
	[Rect2(0.0586, 0.0033, 0.2161, 0.3268), Rect2(0.3971, 0.0039, 0.2057, 0.3262), Rect2(0.6699, 0.0111, 0.3255, 0.3112),
	Rect2(0.0579, 0.3379, 0.2168, 0.3255), Rect2(0.3600, 0.3366, 0.2799, 0.3268), Rect2(0.7057, 0.3385, 0.2552, 0.3242),
	Rect2(0.0286, 0.6719, 0.2741, 0.3249), Rect2(0.3594, 0.6699, 0.2812, 0.3268), Rect2(0.6732, 0.6706, 0.3203, 0.3262)],
	[Rect2(0.0703, 0.0052, 0.1947, 0.3249), Rect2(0.4121, 0.0052, 0.1771, 0.3249), Rect2(0.6706, 0.0163, 0.3255, 0.3008),
	Rect2(0.0846, 0.3379, 0.1634, 0.3255), Rect2(0.3867, 0.3379, 0.2259, 0.3255), Rect2(0.7188, 0.3372, 0.2305, 0.3249),
	Rect2(0.0833, 0.6719, 0.1699, 0.3249), Rect2(0.4030, 0.6712, 0.1947, 0.3255), Rect2(0.6901, 0.6706, 0.2878, 0.3255)],
	[Rect2(0.0768, 0.0443, 0.1953, 0.2546), Rect2(0.3809, 0.0436, 0.2448, 0.2552), Rect2(0.7279, 0.0182, 0.2305, 0.2897),
	Rect2(0.0749, 0.3809, 0.1706, 0.2324), Rect2(0.4082, 0.3757, 0.1966, 0.2376), Rect2(0.7402, 0.3939, 0.1738, 0.2018),
	Rect2(0.0605, 0.7533, 0.2253, 0.1667), Rect2(0.3633, 0.7539, 0.2923, 0.1667), Rect2(0.7272, 0.6777, 0.2259, 0.2923)],
	[Rect2(0.0049, 0.0820, 0.4893, 0.4180), Rect2(0.5049, 0.0645, 0.4893, 0.4355),
	Rect2(0.0049, 0.6602, 0.4893, 0.3398), Rect2(0.5537, 0.5117, 0.3926, 0.4883)],
]
## Taille en pixels des atlas d'albedo (rapport largeur / hauteur des cartes).
const SIZES: Array[Vector2] = [Vector2(1536, 1536), Vector2(1536, 1536), Vector2(1536, 1536), Vector2(1024, 512)]
const FILES: Array[String] = [
	"res://assets/vegetation/conifer/fir_cards_",
	"res://assets/vegetation/conifer/pine_cards_",
	"res://assets/vegetation/shrub/shrub_cards_",
	"res://assets/vegetation/grass/grass_cards_",
]
const SIDE_CELLS: Array[int] = [0, 1, 3, 4, 6, 7]
const TOP_CELLS: Array[int] = [2, 5, 8]
const SHADER := preload("res://procgen/vegetation/foliage.gdshader")
const BIRCH_SHADER := preload("res://procgen/vegetation/birch_bark.gdshader")
const BARK_DIR := "res://assets/vegetation/bark/pine_bark_"

static var _materials: Dictionary = {}


static func rect(atlas: int, cell: int) -> Rect2:
	return RECTS[atlas][cell]


## Largeur / hauteur réelle (en pixels) d'une carte.
static func aspect(atlas: int, cell: int) -> float:
	var r: Rect2 = RECTS[atlas][cell]
	var s: Vector2 = SIZES[atlas]
	return (r.size.x * s.x) / maxf(r.size.y * s.y, 1.0)


## Matériau de feuillage d'un atlas ; `look` distingue des réglages (ronces, sapins secs…).
static func foliage(atlas: int, look: StringName = &"") -> ShaderMaterial:
	var key: String = "%d/%s" % [atlas, look]
	if _materials.has(key):
		return _materials[key]
	var mat := ShaderMaterial.new()
	mat.shader = SHADER
	mat.set_shader_parameter(&"albedo_tex", load(FILES[atlas] + "albedo.png"))
	mat.set_shader_parameter(&"normal_tex", load(FILES[atlas] + "normal.png"))
	mat.set_shader_parameter(&"atlas_px", SIZES[atlas].x)
	match atlas:
		Atlas.FIR:
			mat.set_shader_parameter(&"tint", Color(0.72, 0.8, 0.74))
			mat.set_shader_parameter(&"sway", 0.00025)
			mat.set_shader_parameter(&"flutter", 0.06)
		Atlas.PINE:
			mat.set_shader_parameter(&"tint", Color(0.85, 0.88, 0.78))
			mat.set_shader_parameter(&"sway", 0.00025)
			mat.set_shader_parameter(&"flutter", 0.06)
		Atlas.SHRUB:
			mat.set_shader_parameter(&"tint", Color(0.85, 0.82, 0.72))
			mat.set_shader_parameter(&"sway", 0.02)
			mat.set_shader_parameter(&"flutter", 0.03)
		Atlas.GRASS:
			mat.set_shader_parameter(&"tint", Color(0.78, 0.74, 0.66))
			mat.set_shader_parameter(&"sway", 0.12)
			mat.set_shader_parameter(&"flutter", 0.02)
			mat.set_shader_parameter(&"normal_depth", 0.4)
			mat.set_shader_parameter(&"backlight", 0.5)
	if look == &"bramble":
		# Ronces : feuillage sombre, rougeâtre, presque sec.
		mat.set_shader_parameter(&"tint", Color(0.62, 0.42, 0.36))
		mat.set_shader_parameter(&"dry_tint", Color(0.3, 0.2, 0.16))
	_materials[key] = mat
	return mat


## Écorce des conifères (Poly Haven « pine_bark ») : u = 2 tours, v en mètres / 1,6.
static func bark() -> Material:
	if _materials.has("bark"):
		return _materials["bark"]
	var mat := ORMMaterial3D.new()
	mat.albedo_texture = load(BARK_DIR + "diff_1k.jpg")
	mat.normal_enabled = true
	mat.normal_texture = load(BARK_DIR + "nor_gl_1k.jpg")
	mat.orm_texture = load(BARK_DIR + "arm_1k.jpg")
	mat.albedo_color = Color(0.62, 0.58, 0.56)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_materials["bark"] = mat
	return mat


## Écorce de bouleau : blanche, lenticelles sombres, base crevassée (shader procédural).
static func birch_bark() -> Material:
	if _materials.has("birch"):
		return _materials["birch"]
	var mat := ShaderMaterial.new()
	mat.shader = BIRCH_SHADER
	mat.set_shader_parameter(&"normal_tex", load(BARK_DIR + "nor_gl_1k.jpg"))
	_materials["birch"] = mat
	return mat
