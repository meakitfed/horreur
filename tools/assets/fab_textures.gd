extends RefCounted
## Textures d'un asset Fab : choix de la résolution, réduction (Lanczos, Godot seul), normal map
## ramenée au format OpenGL (vert inversé si DirectX, détecté avec la carte de hauteur), canaux
## AO / rugosité / métal empaquetés en ORM (« arm »), opacité dans l'alpha de l'albédo (plantes).
## Sortie à la Poly Haven : <id>_diff_2k.jpg, <id>_nor_gl_2k.jpg, <id>_arm_2k.jpg + .import.

const NORMAL_SAMPLE := 256


## Choisit le fichier d'une carte : LOD voulu ou sans LOD, plus petite résolution >= cible, sinon la plus grande.
static func pick(entries: Array, target: int, lod: int) -> String:
	var pool: Array = entries.filter(func(e: Dictionary) -> bool: return int(e["lod"]) in [-1, lod])
	if pool.is_empty():
		pool = entries
	var best: Dictionary = {}
	for e: Dictionary in pool:
		if best.is_empty():
			best = e
			continue
		var r: int = int(e["res"])
		var br: int = int(best["res"])
		var better: bool = (r >= target and (br < target or r < br)) or (br < target and r > br)
		if better:
			best = e
	return String(best.get("path", ""))


## Image chargée, décompressée, réduite à `target` px de côté au plus (null si illisible).
static func load_fit(path: String, target: int, log: Array[String]) -> Image:
	if path.is_empty():
		return null
	var img := Image.load_from_file(path)
	if img == null or img.is_empty():
		log.append("image illisible (format non pris par Godot ?) : " + path.get_file())
		return null
	if img.is_compressed():
		img.decompress()
	var big: int = maxi(img.get_width(), img.get_height())
	if big > target:
		var k: float = float(target) / big
		img.resize(maxi(1, roundi(img.get_width() * k)), maxi(1, roundi(img.get_height() * k)), Image.INTERPOLATE_LANCZOS)
	return img


## Normal map DirectX ? 1 oui, 0 non (OpenGL), -1 indécidable. Corrèle le vert avec la pente de
## la hauteur le long des lignes : en OpenGL (Y vers le haut de l'image), vert ∝ +dH/dligne.
static func detect_dx(normal: Image, height: Image, log: Array[String]) -> int:
	if normal == null or height == null:
		return -1
	var n: Image = normal.duplicate()
	n.convert(Image.FORMAT_RGB8)
	n.resize(NORMAL_SAMPLE, NORMAL_SAMPLE, Image.INTERPOLATE_BILINEAR)
	var h: Image = height.duplicate()
	h.convert(Image.FORMAT_RF)
	h.resize(NORMAL_SAMPLE, NORMAL_SAMPLE, Image.INTERPOLATE_BILINEAR)
	var sg: float = 0.0
	var gg: float = 0.0
	var dd: float = 0.0
	var sr: float = 0.0
	for y: int in range(1, NORMAL_SAMPLE - 1):
		for x: int in range(1, NORMAL_SAMPLE - 1):
			var c: Color = n.get_pixel(x, y)
			var dy: float = h.get_pixel(x, y + 1).r - h.get_pixel(x, y - 1).r
			var dx: float = h.get_pixel(x + 1, y).r - h.get_pixel(x - 1, y).r
			sg += (c.g - 0.5) * dy
			gg += (c.g - 0.5) * (c.g - 0.5)
			dd += dy * dy
			sr += (c.r - 0.5) * dx
	if gg <= 0.0 or dd <= 0.0:
		return -1
	var corr: float = sg / sqrt(gg * dd)
	log.append("normal map : corrélation vert/pente %.2f (rouge %s)" % [corr, "cohérent" if sr < 0.0 else "douteux"])
	if absf(corr) < 0.05:
		return -1
	return 1 if corr < 0.0 else 0


## Inverse le canal vert (DirectX -> OpenGL).
static func flip_green(img: Image) -> Image:
	img.convert(Image.FORMAT_RGB8)
	var data: PackedByteArray = img.get_data()
	for i: int in range(1, data.size(), 3):
		data[i] = 255 - data[i]
	return Image.create_from_data(img.get_width(), img.get_height(), false, Image.FORMAT_RGB8, data)


## Empaquette AO (R), rugosité (G), métal (B) à la taille w x h. Cartes absentes : AO 255, métal 0,
## rugosité 220. gloss = rugosité inversée.
static func pack_orm(ao: Image, rough: Image, metal: Image, gloss: bool, w: int, h: int) -> Image:
	var a: PackedByteArray = _channel(ao, w, h, 255)
	var r: PackedByteArray = _channel(rough, w, h, 220)
	var m: PackedByteArray = _channel(metal, w, h, 0)
	var out := PackedByteArray()
	out.resize(w * h * 3)
	for i: int in w * h:
		out[i * 3] = a[i]
		out[i * 3 + 1] = 255 - r[i] if gloss and rough != null else r[i]
		out[i * 3 + 2] = m[i]
	return Image.create_from_data(w, h, false, Image.FORMAT_RGB8, out)


## Met l'opacité dans l'alpha de l'albédo.
static func with_alpha(albedo: Image, opacity: Image) -> Image:
	var w: int = albedo.get_width()
	var h: int = albedo.get_height()
	albedo.convert(Image.FORMAT_RGB8)
	var rgb: PackedByteArray = albedo.get_data()
	var al: PackedByteArray = _channel(opacity, w, h, 255)
	var out := PackedByteArray()
	out.resize(w * h * 4)
	for i: int in w * h:
		out[i * 4] = rgb[i * 3]
		out[i * 4 + 1] = rgb[i * 3 + 1]
		out[i * 4 + 2] = rgb[i * 3 + 2]
		out[i * 4 + 3] = al[i]
	return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, out)


## Suffixe de résolution « 1k », « 2k »… d'une image.
static func res_suffix(img: Image) -> String:
	return "%dk" % maxi(1, roundi(maxi(img.get_width(), img.get_height()) / 1024.0))


## Sauve en jpg (png si alpha) et écrit son .import (VRAM, mipmaps, normal map). Renvoie le chemin.
static func save(img: Image, path_no_ext: String, normal: bool, log: Array[String]) -> String:
	var alpha: bool = img.get_format() == Image.FORMAT_RGBA8
	var path: String = path_no_ext + (".png" if alpha else ".jpg")
	if not alpha:
		img.convert(Image.FORMAT_RGB8)
	var err: Error = img.save_png(path) if alpha else img.save_jpg(path, 0.92)
	if err != OK:
		log.append("écriture %s : %s" % [path, error_string(err)])
		return ""
	write_import(path, normal, maxi(img.get_width(), img.get_height()))
	return path


static func write_import(path: String, normal: bool, size_limit: int) -> void:
	var t: String = "[remap]\n\nimporter=\"texture\"\ntype=\"CompressedTexture2D\"\n\n[params]\n\n"
	t += "compress/mode=2\ncompress/high_quality=false\ncompress/lossy_quality=0.7\n"
	t += "compress/normal_map=%d\ncompress/channel_pack=0\n" % (1 if normal else 2)
	t += "mipmaps/generate=true\nmipmaps/limit=-1\nroughness/mode=0\nroughness/src_normal=\"\"\n"
	t += "process/fix_alpha_border=true\nprocess/premult_alpha=false\nprocess/normal_map_invert_y=false\n"
	t += "process/size_limit=%d\ndetect_3d/compress_to=0\n" % size_limit
	var fa := FileAccess.open(path + ".import", FileAccess.WRITE)
	fa.store_string(t)
	fa.close()


static func _channel(img: Image, w: int, h: int, fill: int) -> PackedByteArray:
	var out := PackedByteArray()
	if img == null:
		out.resize(w * h)
		out.fill(fill)
		return out
	var c: Image = img.duplicate()
	if c.get_width() != w or c.get_height() != h:
		c.resize(w, h, Image.INTERPOLATE_BILINEAR)
	c.convert(Image.FORMAT_L8)
	return c.get_data()
