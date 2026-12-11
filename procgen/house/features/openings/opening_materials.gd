class_name OpeningMaterials
extends RefCounted
## Matériaux des ouvertures, partagés par toutes les maisons (caches statiques, réglages arrondis
## pour que des maisons voisines partagent les mêmes) :
## - wood(...) : bois du catalogue (« door_wood », « use:door ») en UV objet, peint ou non,
##   écaillé, encrassé, bas gonflé (shaders/opening_wood.gdshader) ;
## - glass(...) : vitre sale, fissurée (shaders/opening_glass.gdshader) ;
## - iron(), brass(), porcelain(), dark() : quincaillerie.

const WOOD_SHADER := preload("res://procgen/house/features/openings/shaders/opening_wood.gdshader")
const GLASS_SHADER := preload("res://procgen/house/features/openings/shaders/opening_glass.gdshader")
const STEP := 1.0 / 24.0

static var _cache: Dictionary = {}
static var _noise: NoiseTexture2D
static var _cracks: ImageTexture


## Bois : entry = id d'un matériau du catalogue ; paint.a = part peinte (0 bois nu) ; chip :
## écaillage ; grime : crasse ; swell : bas gonflé et noirci.
static func wood(entry: StringName, tint: Color, paint: Color, chip: float, grime: float, swell: float) -> Material:
	var p := Color(snappedf(paint.r, STEP), snappedf(paint.g, STEP), snappedf(paint.b, STEP), 1.0 if paint.a >= 0.5 else 0.0)
	var key: String = "wood|%s|%s|%s|%.1f|%.1f|%.1f" % [entry, tint.to_html(false), p.to_html(true), snappedf(chip, 0.1), snappedf(grime, 0.1), snappedf(swell, 0.1)]
	if _cache.has(key):
		return _cache[key]
	var sm := ShaderMaterial.new()
	sm.shader = WOOD_SHADER
	var e: AssetEntry = AssetCatalog.load_default().get_entry(entry)
	var src: BaseMaterial3D = e.material() as BaseMaterial3D if e != null and e.kind == AssetEntry.Kind.MATERIAL else null
	if src != null:
		sm.set_shader_parameter(&"albedo_tex", src.albedo_texture)
		if src is ORMMaterial3D:
			sm.set_shader_parameter(&"orm_tex", (src as ORMMaterial3D).orm_texture)
		sm.set_shader_parameter(&"normal_tex", src.normal_texture)
		sm.set_shader_parameter(&"uv_scale", 1.0 / maxf(e.size.x, 0.1))
	else:
		push_warning("OpeningMaterials : bois de catalogue introuvable « %s »" % entry)
	sm.set_shader_parameter(&"wood_tint", Color(snappedf(tint.r, STEP), snappedf(tint.g, STEP), snappedf(tint.b, STEP)))
	sm.set_shader_parameter(&"paint_color", Color(p.r, p.g, p.b))
	sm.set_shader_parameter(&"paint_amount", p.a)
	sm.set_shader_parameter(&"chip", snappedf(chip, 0.1))
	sm.set_shader_parameter(&"grime", snappedf(grime, 0.1))
	sm.set_shader_parameter(&"swell", snappedf(swell, 0.1))
	sm.set_shader_parameter(&"wear_noise", noise())
	_cache[key] = sm
	return sm


## Vitre : dirt 0..1, crack 0 (intacte) ou variante de fissure 1..3.
static func glass(dirt: float, crack: int) -> Material:
	var key: String = "glass|%.1f|%d" % [snappedf(dirt, 0.2), crack]
	if _cache.has(key):
		return _cache[key]
	var sm := ShaderMaterial.new()
	sm.shader = GLASS_SHADER
	sm.render_priority = 0
	sm.set_shader_parameter(&"dirt_noise", noise())
	sm.set_shader_parameter(&"dirt", snappedf(dirt, 0.2))
	sm.set_shader_parameter(&"crack_tex", cracks())
	sm.set_shader_parameter(&"crack", 1.0 if crack > 0 else 0.0)
	var offsets: Array[Vector2] = [Vector2.ZERO, Vector2(0.0, 0.0), Vector2(0.18, -0.12), Vector2(-0.2, 0.15)]
	sm.set_shader_parameter(&"crack_offset", offsets[clampi(crack, 0, 3)])
	sm.set_shader_parameter(&"crack_scale", [1.0, 1.0, 0.8, 1.2][clampi(crack, 0, 3)])
	_cache[key] = sm
	return sm


## Fer forgé, plus ou moins rouillé.
static func iron(rust: float = 0.5) -> Material:
	var key: String = "iron|%.1f" % snappedf(rust, 0.25)
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	var r: float = snappedf(rust, 0.25)
	m.albedo_color = Color(0.11, 0.1, 0.095).lerp(Color(0.24, 0.13, 0.07), r)
	m.metallic = lerpf(0.75, 0.3, r)
	m.roughness = lerpf(0.5, 0.85, r)
	_cache[key] = m
	return m


## Laiton ancien, terni.
static func brass(tarnish: float = 0.5) -> Material:
	var key: String = "brass|%.1f" % snappedf(tarnish, 0.25)
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	var t: float = snappedf(tarnish, 0.25)
	m.albedo_color = Color(0.62, 0.48, 0.24).lerp(Color(0.3, 0.27, 0.18), t)
	m.metallic = 0.9
	m.roughness = lerpf(0.3, 0.65, t)
	_cache[key] = m
	return m


## Porcelaine (boutons de porte).
static func porcelain() -> Material:
	if _cache.has("porcelain"):
		return _cache["porcelain"]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.78, 0.76, 0.71)
	m.roughness = 0.18
	m.metallic_specular = 0.7
	_cache["porcelain"] = m
	return m


## Noir mat (trou de serrure, fentes, fond d'un soupirail).
static func dark() -> Material:
	if _cache.has("dark"):
		return _cache["dark"]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.015, 0.014, 0.013)
	m.roughness = 1.0
	_cache["dark"] = m
	return m


## Bruit de couverture partagé (écailles, saleté), sans couture.
static func noise() -> NoiseTexture2D:
	if _noise == null:
		var fn := FastNoiseLite.new()
		fn.seed = 1337
		fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
		fn.frequency = 0.012
		fn.fractal_type = FastNoiseLite.FRACTAL_FBM
		fn.fractal_octaves = 5
		_noise = NoiseTexture2D.new()
		_noise.width = 256
		_noise.height = 256
		_noise.seamless = true
		_noise.normalize = true
		_noise.generate_mipmaps = true
		_noise.noise = fn
	return _noise


## Texture de fissures (une fois) : un impact, des rayons brisés et quelques arcs.
static func cracks() -> ImageTexture:
	if _cracks != null:
		return _cracks
	var size: int = 512
	var img := Image.create(size, size, false, Image.FORMAT_L8)
	img.fill(Color.BLACK)
	var rng := RandomNumberGenerator.new()
	rng.seed = 90210
	var c := Vector2(size * 0.52, size * 0.46)
	var rays: Array[PackedVector2Array] = []
	for k: int in 13:
		var a: float = TAU * float(k) / 13.0 + rng.randf_range(-0.2, 0.2)
		var p: Vector2 = c
		var line := PackedVector2Array([p])
		var length: float = rng.randf_range(120.0, 330.0)
		var walked: float = 0.0
		while walked < length:
			a += rng.randf_range(-0.35, 0.35)
			var stepl: float = rng.randf_range(12.0, 34.0)
			p += Vector2(cos(a), sin(a)) * stepl
			walked += stepl
			line.append(p)
		rays.append(line)
		_polyline(img, line, 1.0 if k % 3 else 1.6)
	for ring: int in 3:
		var r: float = 26.0 + ring * rng.randf_range(28.0, 48.0)
		for k: int in rays.size():
			if rng.randf() < 0.45:
				continue
			var a0: float = TAU * float(k) / 13.0
			var a1: float = a0 + TAU / 13.0 * rng.randf_range(0.6, 1.0)
			var seg := PackedVector2Array()
			for i: int in 5:
				var a: float = lerpf(a0, a1, float(i) / 4.0)
				seg.append(c + Vector2(cos(a), sin(a)) * (r + rng.randf_range(-6.0, 6.0)))
			_polyline(img, seg, 0.8)
	img.generate_mipmaps()
	_cracks = ImageTexture.create_from_image(img)
	return _cracks


static func _polyline(img: Image, pts: PackedVector2Array, width: float) -> void:
	for k: int in pts.size() - 1:
		var a: Vector2 = pts[k]
		var b: Vector2 = pts[k + 1]
		var n: int = int(a.distance_to(b)) + 1
		for i: int in n + 1:
			var p: Vector2 = a.lerp(b, float(i) / float(n))
			var r: int = int(ceil(width))
			for dy: int in range(-r, r + 1):
				for dx: int in range(-r, r + 1):
					var x: int = int(p.x) + dx
					var y: int = int(p.y) + dy
					if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
						continue
					var f: float = clampf(1.0 - Vector2(dx, dy).length() / (width + 0.5), 0.0, 1.0)
					if f > img.get_pixel(x, y).r:
						img.set_pixel(x, y, Color(f, f, f))
