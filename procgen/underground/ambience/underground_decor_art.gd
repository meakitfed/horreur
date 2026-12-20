class_name UndergroundDecorArt
extends RefCounted
## Textures procédurales du décor souterrain (aucun asset requis) : toiles d'araignée, inscriptions
## (craie, griffures), flaques. Dessinées une fois par session avec des graines fixes (identiques
## sur toutes les machines), puis gardées en cache.

## Motifs d'inscription (UndergroundDecorType.variants pour Kind.MARK).
const MARKS: Array[StringName] = [&"tally", &"cross", &"circle_cross", &"arrow", &"scratches"]
const WEB_VARIANTS := 3
const WEB_SIZE := 256
const MARK_W := 256
const MARK_H := 160
const PUDDLE_SIZE := 128

static var _tex: Dictionary[String, Texture2D] = {}
static var _mat: Dictionary[String, Material] = {}


## Matériau d'une toile (variante k) : fils clairs, translucides, éclairés par la lampe seulement.
static func web_material(k: int) -> Material:
	var key: String = "web%d" % (k % WEB_VARIANTS)
	if _mat.has(key):
		return _mat[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = _web_texture(k % WEB_VARIANTS)
	m.albedo_color = Color(0.78, 0.76, 0.72, 0.85)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.6
	m.backlight_enabled = true
	m.backlight = Color(0.35, 0.33, 0.3)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_mat[key] = m
	return m


static func mark_texture(id: StringName) -> Texture2D:
	var key: String = "mark_%s" % id
	if not _tex.has(key):
		_tex[key] = _mark(id)
	return _tex[key]


static func puddle_texture() -> Texture2D:
	if not _tex.has("puddle"):
		_tex["puddle"] = _puddle(false)
	return _tex["puddle"]


## Texture ORM d'une flaque : rugosité très basse (reflets de la lampe).
static func puddle_orm() -> Texture2D:
	if not _tex.has("puddle_orm"):
		_tex["puddle_orm"] = _puddle(true)
	return _tex["puddle_orm"]


static func _rng(key: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash("underground_decor_art/" + key)
	return r


## Trait épais (rayon w px) d'opacité a, sans écraser un trait plus opaque.
static func _line(img: Image, a: Vector2, b: Vector2, w: float, alpha: float, col: Color, rng: RandomNumberGenerator, grain: float) -> void:
	var n: int = maxi(1, ceili(a.distance_to(b)))
	var iw: int = ceili(w)
	for i: int in n + 1:
		var p: Vector2 = a.lerp(b, float(i) / n)
		for dy: int in range(-iw, iw + 1):
			for dx: int in range(-iw, iw + 1):
				var x: int = int(p.x) + dx
				var y: int = int(p.y) + dy
				if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
					continue
				var f: float = clampf(1.0 - Vector2(dx, dy).length() / (w + 0.5), 0.0, 1.0)
				var av: float = alpha * f * (1.0 - grain * rng.randf())
				var cur: Color = img.get_pixel(x, y)
				if av > cur.a:
					img.set_pixel(x, y, Color(col.r, col.g, col.b, av))


static func _finish(img: Image) -> Texture2D:
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


static func _web_texture(k: int) -> Texture2D:
	var key: String = "web_tex%d" % k
	if _tex.has(key):
		return _tex[key]
	var s: int = WEB_SIZE
	var img := Image.create_empty(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	var rng := _rng(key)
	var white := Color(1, 1, 1)
	# Centre décalé vers le haut (la toile part de l'angle), rayons jusqu'aux bords.
	var center := Vector2(s * rng.randf_range(0.35, 0.65), s * rng.randf_range(0.15, 0.4))
	var spokes: int = rng.randi_range(9, 14)
	var angles: Array[float] = []
	for i: int in spokes:
		angles.append(TAU * (i + rng.randf_range(-0.25, 0.25)) / spokes)
	for a: float in angles:
		var end: Vector2 = center + Vector2(cos(a), sin(a)) * s
		_line(img, center, end, 0.7, 0.9, white, rng, 0.3)
	# Spirale : segments entre rayons voisins, affaissés, avec des trous (toile déchirée).
	var r: float = 6.0
	while r < s * 0.75:
		for i: int in spokes:
			if rng.randf() < 0.12:
				continue
			var a0: float = angles[i]
			var a1: float = angles[(i + 1) % spokes] + (TAU if i == spokes - 1 else 0.0)
			var r0: float = r + rng.randf_range(-1.5, 1.5)
			var r1: float = r + 2.0 + rng.randf_range(-1.5, 1.5)
			var p0: Vector2 = center + Vector2(cos(a0), sin(a0)) * r0
			var p1: Vector2 = center + Vector2(cos(a1), sin(a1)) * r1
			var mid: Vector2 = (p0 + p1) * 0.5 + Vector2(0, r * 0.04)
			_line(img, p0, mid, 0.5, 0.7, white, rng, 0.4)
			_line(img, mid, p1, 0.5, 0.7, white, rng, 0.4)
		r += rng.randf_range(7.0, 12.0)
	# Fils lâches qui pendent.
	for _i: int in rng.randi_range(2, 5):
		var p: Vector2 = Vector2(rng.randf() * s, rng.randf() * s * 0.6)
		_line(img, p, p + Vector2(rng.randf_range(-10, 10), rng.randf_range(30, 90)), 0.5, 0.6, white, rng, 0.5)
	_tex[key] = _finish(img)
	return _tex[key]


static func _mark(id: StringName) -> Texture2D:
	var img := Image.create_empty(MARK_W, MARK_H, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	var rng := _rng(String(id))
	var c := Color(1, 1, 1)
	var j := func(p: Vector2) -> Vector2:
		return p + Vector2(rng.randf_range(-3, 3), rng.randf_range(-3, 3))
	match id:
		&"tally":
			var x: float = 18.0
			for _g: int in rng.randi_range(3, 5):
				for i: int in 4:
					_line(img, j.call(Vector2(x + i * 12, 30)), j.call(Vector2(x + i * 12 + 3, 130)), 2.6, 0.85, c, rng, 0.5)
				_line(img, j.call(Vector2(x - 8, 110)), j.call(Vector2(x + 48, 50)), 2.6, 0.85, c, rng, 0.5)
				x += 62.0
				if x > MARK_W - 60:
					break
		&"cross":
			_line(img, j.call(Vector2(70, 20)), j.call(Vector2(186, 140)), 4.5, 0.9, c, rng, 0.45)
			_line(img, j.call(Vector2(186, 22)), j.call(Vector2(72, 138)), 4.5, 0.9, c, rng, 0.45)
		&"circle_cross":
			var ctr := Vector2(128, 80)
			var prev: Vector2 = ctr + Vector2(62, 0)
			for i: int in 41:
				var a: float = TAU * i / 40.0
				var p: Vector2 = ctr + Vector2(cos(a), sin(a)) * (62.0 + rng.randf_range(-3, 3))
				_line(img, prev, p, 3.0, 0.85, c, rng, 0.45)
				prev = p
			_line(img, ctr + Vector2(-44, -44), ctr + Vector2(44, 44), 3.0, 0.85, c, rng, 0.45)
			_line(img, ctr + Vector2(44, -44), ctr + Vector2(-44, 44), 3.0, 0.85, c, rng, 0.45)
		&"arrow":
			# Pointe vers +x (le placement tourne la flèche vers la sortie).
			_line(img, j.call(Vector2(20, 80)), Vector2(220, 80), 4.0, 0.9, c, rng, 0.45)
			_line(img, Vector2(222, 80), j.call(Vector2(180, 42)), 4.0, 0.9, c, rng, 0.45)
			_line(img, Vector2(222, 80), j.call(Vector2(180, 118)), 4.0, 0.9, c, rng, 0.45)
		&"scratches":
			# Quatre sillons parallèles, irréguliers.
			var a := Vector2(rng.randf_range(60, 90), 14)
			var b := Vector2(rng.randf_range(150, 190), 150)
			for i: int in 4:
				var o := Vector2(i * 15, rng.randf_range(-6, 6))
				var prev: Vector2 = a + o
				for k: int in range(1, 9):
					var p: Vector2 = (a + o).lerp(b + o, k / 8.0) + Vector2(rng.randf_range(-2.5, 2.5), 0)
					_line(img, prev, p, 2.2 - k * 0.18, 0.95, c, rng, 0.2)
					prev = p
	return _finish(img)


static func _puddle(orm: bool) -> Texture2D:
	var s: int = PUDDLE_SIZE
	var img := Image.create_empty(s, s, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 7331
	noise.frequency = 0.045
	var half: float = s * 0.5
	for y: int in s:
		for x: int in s:
			var d: float = Vector2(x - half, y - half).length() / half
			var v: float = 1.0 - d + noise.get_noise_2d(x, y) * 0.55
			var a: float = clampf((v - 0.25) * 4.0, 0.0, 1.0)
			if orm:
				img.set_pixel(x, y, Color(1.0, lerpf(0.6, 0.04, a), 0.0, a))
			else:
				img.set_pixel(x, y, Color(1, 1, 1, a))
	return _finish(img)
