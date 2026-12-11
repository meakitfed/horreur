class_name DecorTextures
extends RefCounted
## Textures du décor générées par le code (aucun fichier : rien à créditer), une fois par
## partie, déterministes (graines fixes) : papier écrit ou imprimé, toile d'araignée, poussière au
## sol, dorure écaillée, verre fêlé, marque claire d'un tableau disparu, grain de reliure.

static var _cache: Dictionary = {}
## Images déjà calculées (prepare(), sur un thread de travail).
static var _images: Dictionary = {}
static var _mutex := Mutex.new()


## Calcule toutes les images (sûr hors du thread principal) ; les textures en seront tirées.
static func prepare() -> void:
	var makers: Dictionary = {"dust": _dust, "gilt": _gilt, "mark": _mark, "grain": _grain}
	for v: int in 6:
		makers["paper%d" % v] = _paper.bind(v)
	for v: int in 4:
		makers["cobweb%d" % v] = _cobweb.bind(v)
		makers["crack%d" % v] = _crack.bind(v)
	for key: String in makers:
		_mutex.lock()
		var done: bool = _images.has(key) or _cache.has(key)
		_mutex.unlock()
		if done:
			continue
		var img: Image = (makers[key] as Callable).call()
		img.generate_mipmaps()
		_mutex.lock()
		_images[key] = img
		_mutex.unlock()


static func prepared() -> bool:
	return _images.size() + _cache.size() >= 18


static func paper(v: int) -> Texture2D:
	return _tex("paper%d" % v, func() -> Image: return _paper(v))


static func cobweb(v: int) -> Texture2D:
	return _tex("cobweb%d" % v, func() -> Image: return _cobweb(v))


static func dust() -> Texture2D:
	return _tex("dust", _dust)


static func gilt() -> Texture2D:
	return _tex("gilt", _gilt)


static func crack(v: int) -> Texture2D:
	return _tex("crack%d" % v, func() -> Image: return _crack(v))


static func mark() -> Texture2D:
	return _tex("mark", _mark)


static func grain() -> Texture2D:
	return _tex("grain", _grain)


static func _tex(key: String, make: Callable) -> Texture2D:
	if not _cache.has(key):
		_mutex.lock()
		var img: Image = _images.get(key)
		_mutex.unlock()
		if img == null:
			img = make.call()
			img.generate_mipmaps()
		_cache[key] = ImageTexture.create_from_image(img)
	return _cache[key]


static func _noise(seed_v: int, freq: float) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_v
	n.frequency = freq
	n.fractal_octaves = 4
	return n


## Feuille jaunie : lettre manuscrite (v % 3 == 0), journal (1) ou feuille vierge tachée (2).
static func _paper(v: int) -> Image:
	var w: int = 128
	var h: int = 180
	var img := Image.create(w, h, false, Image.FORMAT_RGB8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9100 + v
	var n: FastNoiseLite = _noise(400 + v, 0.03)
	var base := Color(0.80, 0.76, 0.64).lerp(Color(0.66, 0.6, 0.46), rng.randf() * 0.6)
	for y: int in h:
		for x: int in w:
			var k: float = n.get_noise_2d(x, y) * 0.08
			img.set_pixel(x, y, Color(base.r + k, base.g + k, base.b + k * 1.3))
	var ink := Color(0.16, 0.14, 0.2) if v % 3 == 0 else Color(0.2, 0.19, 0.18)
	match v % 3:
		0:
			var y: int = 18
			while y < h - 14:
				var x: int = 12 + rng.randi_range(0, 6)
				var end_x: int = w - 12 - rng.randi_range(0, 30)
				while x < end_x:
					var word: int = rng.randi_range(4, 14)
					for i: int in word:
						if x + i < end_x:
							img.set_pixel(x + i, y + rng.randi_range(-1, 0), ink)
					x += word + rng.randi_range(3, 5)
				y += rng.randi_range(8, 10)
		1:
			img.fill_rect(Rect2i(8, 8, w - 16, 14), ink.lerp(base, 0.35))
			for col: int in 3:
				var x0: int = 8 + col * (int((w - 16) / 3.0))
				var y: int = 28
				while y < h - 8:
					img.fill_rect(Rect2i(x0 + 2, y, int((w - 16) / 3.0) - 6, 1), ink.lerp(base, 0.45))
					y += 3 + (1 if rng.randf() < 0.15 else 0)
		_:
			pass
	# Taches.
	for i: int in rng.randi_range(1, 3):
		var c := Vector2(rng.randf_range(0, w), rng.randf_range(0, h))
		var r: float = rng.randf_range(6, 22)
		for y: int in range(maxi(0, int(c.y - r)), mini(h, int(c.y + r))):
			for x: int in range(maxi(0, int(c.x - r)), mini(w, int(c.x + r))):
				var d: float = Vector2(x, y).distance_to(c) / r
				if d < 1.0:
					img.set_pixel(x, y, img.get_pixel(x, y).darkened(0.18 * (1.0 - d * d)))
	return img


## Toile d'araignée d'un coin : le sommet du triangle (coin de la pièce) en (0, 0) de l'image ;
## fils rayonnants et spirales, alpha seul compte (blanc grisé).
static func _cobweb(v: int) -> Image:
	var s: int = 256
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.8, 0.8, 0.78, 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7700 + v
	var spokes: int = rng.randi_range(7, 11)
	var angles: Array[float] = []
	for i: int in spokes:
		angles.append(lerpf(0.02, PI * 0.5 - 0.02, (float(i) + rng.randf_range(-0.3, 0.3)) / float(spokes - 1)))
	for a: float in angles:
		_line(img, Vector2.ZERO, Vector2(cos(a), sin(a)) * s * rng.randf_range(0.85, 1.35), 0.55)
	var r: float = rng.randf_range(10.0, 18.0)
	while r < s * 1.2:
		for i: int in angles.size() - 1:
			var r0: float = r * rng.randf_range(0.93, 1.07)
			var r1: float = r * rng.randf_range(0.93, 1.07)
			var p0 := Vector2(cos(angles[i]), sin(angles[i])) * r0
			var p1 := Vector2(cos(angles[i + 1]), sin(angles[i + 1])) * r1
			# Fil affaissé : milieu tiré vers le coin.
			var mid: Vector2 = (p0 + p1) * 0.5 * rng.randf_range(0.9, 0.97)
			if rng.randf() < 0.88:
				_line(img, p0, mid, 0.4)
				_line(img, mid, p1, 0.4)
		r += rng.randf_range(9.0, 17.0)
	# Lambeaux : quelques voiles plus denses.
	for i: int in rng.randi_range(1, 3):
		var c := Vector2(rng.randf_range(20, 140), rng.randf_range(20, 140))
		for k: int in 40:
			var a: float = rng.randf_range(-PI, PI)
			_line(img, c, c + Vector2(cos(a), sin(a)) * rng.randf_range(8, 30), 0.12)
	return img


static func _line(img: Image, a: Vector2, b: Vector2, alpha: float) -> void:
	var n: int = int(a.distance_to(b)) + 1
	var s: int = img.get_width()
	for i: int in n:
		var p: Vector2 = a.lerp(b, float(i) / float(n))
		var x: int = int(p.x)
		var y: int = int(p.y)
		if x < 0 or y < 0 or x >= s or y >= s or x + y >= s:
			continue
		var c: Color = img.get_pixel(x, y)
		c.a = minf(1.0, c.a + alpha)
		img.set_pixel(x, y, c)


## Poussière au sol : plus dense le long des bords (murs) et en taches.
static func _dust() -> Image:
	var s: int = 192
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var n: FastNoiseLite = _noise(31, 0.035)
	var fine: FastNoiseLite = _noise(77, 0.2)
	for y: int in s:
		for x: int in s:
			var u: float = float(x) / float(s - 1)
			var v: float = float(y) / float(s - 1)
			var edge: float = minf(minf(u, 1.0 - u), minf(v, 1.0 - v))
			var e: float = 1.0 - smoothstep(0.0, 0.2, edge)
			var a: float = clampf(0.25 + e * 0.7 + n.get_noise_2d(x, y) * 0.5 + fine.get_noise_2d(x, y) * 0.15, 0.0, 1.0)
			img.set_pixel(x, y, Color(0.42, 0.4, 0.36, a))
	return img


## Dorure écaillée : or terni, éclats où l'apprêt rouge (bol) et le plâtre blanc apparaissent.
static func _gilt() -> Image:
	var s: int = 256
	var img := Image.create(s, s, false, Image.FORMAT_RGB8)
	var n: FastNoiseLite = _noise(5, 0.025)
	var flakes: FastNoiseLite = _noise(9, 0.09)
	for y: int in s:
		for x: int in s:
			var g: float = n.get_noise_2d(x, y)
			var gold := Color(0.62, 0.47, 0.2).lerp(Color(0.38, 0.3, 0.14), clampf(g + 0.4, 0.0, 1.0))
			var f: float = flakes.get_noise_2d(x, y)
			if f > 0.38:
				gold = Color(0.46, 0.2, 0.12) if f < 0.5 else Color(0.62, 0.58, 0.5)
			img.set_pixel(x, y, gold)
	return img


## Verre fêlé : fissures rayonnantes depuis un point d'impact (alpha), reste transparent.
static func _crack(v: int) -> Image:
	var s: int = 256
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.9, 0.92, 0.95, 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 5300 + v
	var c := Vector2(rng.randf_range(60, 196), rng.randf_range(60, 196))
	for i: int in rng.randi_range(9, 14):
		var a: float = rng.randf_range(-PI, PI)
		var p: Vector2 = c
		for k: int in 8:
			a += rng.randf_range(-0.35, 0.35)
			var q: Vector2 = p + Vector2(cos(a), sin(a)) * rng.randf_range(12, 30)
			_seg(img, p, q, 0.8)
			p = q
	for ring: int in 2:
		var r: float = rng.randf_range(14, 40) * (ring + 1)
		var a0: float = rng.randf_range(-PI, PI)
		var prev: Vector2 = c + Vector2(cos(a0), sin(a0)) * r
		for k: int in 12:
			var a: float = a0 + (k + 1) * TAU / 12.0
			var q: Vector2 = c + Vector2(cos(a), sin(a)) * r * rng.randf_range(0.85, 1.15)
			if rng.randf() < 0.7:
				_seg(img, prev, q, 0.6)
			prev = q
	return img


static func _seg(img: Image, a: Vector2, b: Vector2, alpha: float) -> void:
	var n: int = int(a.distance_to(b)) + 1
	var s: int = img.get_width()
	for i: int in n:
		var p: Vector2 = a.lerp(b, float(i) / float(n))
		var x: int = int(p.x)
		var y: int = int(p.y)
		if x >= 0 and y >= 0 and x < s and y < s:
			img.set_pixel(x, y, Color(0.9, 0.92, 0.95, alpha))


## Marque d'un tableau disparu : rectangle plus clair (papier peint protégé de la lumière),
## liseré plus sombre de poussière sur le pourtour.
static func _mark() -> Image:
	var s: int = 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var n: FastNoiseLite = _noise(13, 0.06)
	for y: int in s:
		for x: int in s:
			var u: float = float(x) / float(s - 1)
			var v: float = float(y) / float(s - 1)
			var d: float = minf(minf(u, 1.0 - u), minf(v, 1.0 - v))
			var k: float = n.get_noise_2d(x, y) * 0.08
			var c: Color
			if d < 0.03:
				c = Color(0.18, 0.16, 0.13, 0.5 * (1.0 - d / 0.03) + 0.1)
			else:
				c = Color(0.86 + k, 0.82 + k, 0.72 + k, clampf(0.55 * smoothstep(0.03, 0.1, d), 0.0, 1.0))
			img.set_pixel(x, y, c)
	return img


## Grain de reliure (toile, cuir) : niveaux de gris autour de 1, multiplié par la couleur.
static func _grain() -> Image:
	var s: int = 128
	var img := Image.create(s, s, false, Image.FORMAT_RGB8)
	var n: FastNoiseLite = _noise(3, 0.15)
	for y: int in s:
		for x: int in s:
			var k: float = 0.82 + n.get_noise_2d(x, y) * 0.2 + (0.06 if (x + y) % 3 == 0 else 0.0)
			img.set_pixel(x, y, Color(k, k, k))
	return img
