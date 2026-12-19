extends RefCounted
## Analyse d'un asset Fab / Megascans décompressé : maillages (par LOD), cartes de textures (par
## type et résolution), métadonnées json, nom propre et type d'asset (object, surface, plant).

const MESH_EXT: PackedStringArray = ["fbx", "gltf", "glb"]
const IMAGE_EXT: PackedStringArray = ["jpg", "jpeg", "png", "tga", "exr", "tif", "tiff", "bmp", "webp"]
## Jeton de nom de fichier -> type de carte (cherché de la fin du nom vers le début).
const MAP_TOKENS: Dictionary[String, String] = {
	"albedo": "albedo", "basecolor": "albedo", "diffuse": "albedo", "diff": "albedo", "color": "albedo",
	"col": "albedo", "d": "albedo", "bc": "albedo",
	"normal": "normal", "normalgl": "normal", "normaldx": "normal", "nrm": "normal", "nor": "normal",
	"nml": "normal", "n": "normal",
	"roughness": "rough", "rough": "rough", "r": "rough",
	"gloss": "gloss", "glossiness": "gloss",
	"ao": "ao", "ambientocclusion": "ao", "occlusion": "ao", "occ": "ao",
	"metalness": "metal", "metallic": "metal", "metal": "metal", "m": "metal",
	"orm": "orm", "arm": "orm",
	"displacement": "height", "height": "height", "disp": "height", "h": "height", "bump": "height",
	"opacity": "opacity", "alpha": "opacity", "mask": "opacity", "o": "opacity", "transparency": "opacity",
}
## Cartes inutiles ici (ou vignettes) : fichier ignoré.
const SKIP_TOKENS: PackedStringArray = ["cavity", "specular", "spec", "translucency", "transmission",
	"fuzz", "thickness", "curvature", "billboard", "preview", "thumb", "thumbnail", "icon"]
## Jetons retirés du nom d'asset (formats, résolutions, LOD…).
const NAME_NOISE: PackedStringArray = ["fbx", "gltf", "glb", "ue", "ue4", "ue5", "unreal", "unity",
	"ms", "megascans", "quixel", "fab", "high", "raw", "lod", "lods", "source", "asset", "3d", "3dplant",
	"surface", "model", "mesh", "var", "obj", "tex", "textures", "jpg", "png", "exr"]


## Analyse le dossier. Renvoie {name, type, meshes: [{path, lod}], maps: {type: [{path, res, lod, conv}]}, meta}.
static func scan(dir: String, files: PackedStringArray, zip_name: String) -> Dictionary:
	var meshes: Array[Dictionary] = []
	var maps: Dictionary = {}
	var meta: Dictionary = {}
	for f: String in files:
		var ext: String = f.get_extension().to_lower()
		var base: String = f.get_file().get_basename()
		if MESH_EXT.has(ext):
			meshes.append({"path": f, "lod": mesh_lod(base)})
		elif IMAGE_EXT.has(ext):
			var kind: String = map_kind(base)
			if kind.is_empty():
				continue
			if not maps.has(kind):
				maps[kind] = []
			(maps[kind] as Array).append({"path": f, "res": _res_token(base), "lod": _lod_token(base),
				"conv": _normal_conv(base)})
		elif ext == "json" and meta.is_empty():
			var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(f))
			if parsed is Dictionary:
				meta = parsed
	meshes.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _lod_rank(a["lod"]) < _lod_rank(b["lod"]))
	var name: String = String(meta.get("name", ""))
	if name.is_empty() and meta.has("semanticTags"):
		name = String((meta["semanticTags"] as Dictionary).get("name", ""))
	var clean: String = snake(name) if not name.is_empty() else ""
	if clean.is_empty():
		clean = clean_name(zip_name)
	return {"name": clean, "type": guess_type(meshes, maps, meta, dir), "meshes": meshes, "maps": maps, "meta": meta}


## object, surface ou plant.
static func guess_type(meshes: Array[Dictionary], maps: Dictionary, meta: Dictionary, dir: String) -> String:
	if meshes.is_empty():
		return "surface"
	var blob: String = (JSON.stringify(meta) + " " + dir).to_lower()
	if blob.contains("3dplant") or blob.contains("\"plant\"") or blob.contains("plants"):
		return "plant"
	if maps.has("opacity"):
		return "plant"
	return "object"


## Type de carte d'après le nom de fichier ("" : à ignorer).
static func map_kind(base: String) -> String:
	var tokens: PackedStringArray = _tokens(base)
	for t: String in tokens:
		if SKIP_TOKENS.has(t):
			return ""
	for i: int in range(tokens.size() - 1, -1, -1):
		if MAP_TOKENS.has(tokens[i]) and (i > 0 or tokens[i].length() > 2):
			return MAP_TOKENS[tokens[i]]
	return ""


## LOD d'un maillage d'après son nom : n (LODn), -2 haute définition (High/Raw), -1 inconnu.
static func mesh_lod(base: String) -> int:
	var l: int = _lod_token(base)
	if l >= 0:
		return l
	for t: String in _tokens(base):
		if t in ["high", "raw", "highpoly", "zbrush"]:
			return -2
	return -1


## LOD d'un nom de nœud ou de fichier (-1 si absent).
static func lod_of(s: String) -> int:
	return _lod_token(s)


## Nom propre snake_case depuis un nom de zip Fab (formats, résolutions et identifiants retirés).
static func clean_name(zip_name: String) -> String:
	var kept: PackedStringArray = []
	for t: String in _tokens(zip_name.get_basename()):
		if NAME_NOISE.has(t) or _is_res(t) or t.begins_with("lod") or t.is_valid_int() or _looks_like_id(t):
			continue
		kept.append(t)
	var s: String = "_".join(kept)
	return s if not s.is_empty() else "fab_asset"


## snake_case ascii.
static func snake(s: String) -> String:
	return "_".join(_tokens(s))


static func _tokens(s: String) -> PackedStringArray:
	var out := PackedStringArray()
	var cur: String = ""
	var prev_lower: bool = false
	for c: String in s:
		var lower: String = c.to_lower()
		var alnum: bool = (lower >= "a" and lower <= "z") or (lower >= "0" and lower <= "9")
		if not alnum:
			if not cur.is_empty():
				out.append(cur)
			cur = ""
			prev_lower = false
			continue
		var upper: bool = c != lower
		if upper and prev_lower and not cur.is_empty():  # CamelCase -> camel_case
			out.append(cur)
			cur = ""
		cur += lower
		prev_lower = not upper and not (lower >= "0" and lower <= "9")
	if not cur.is_empty():
		out.append(cur)
	return out


## Identifiant Megascans (ex. « tbdpec3r », « ujjnbbaga ») : 7 à 9 caractères, chiffre ou peu de voyelles.
static func _looks_like_id(t: String) -> bool:
	if t.length() < 6 or t.length() > 9:
		return false
	if t.length() == 6:
		return t.to_lower() != t.to_upper() and _has_digit(t) and not t.is_valid_int()
	var vowels: int = 0
	var digits: int = 0
	for c: String in t:
		if c in ["a", "e", "i", "o", "u", "y"]:
			vowels += 1
		elif c >= "0" and c <= "9":
			digits += 1
	return digits > 0 or float(vowels) / t.length() < 0.25


static func _has_digit(t: String) -> bool:
	for c: String in t:
		if c >= "0" and c <= "9":
			return true
	return false


static func _is_res(t: String) -> bool:
	return t.ends_with("k") and t.trim_suffix("k").is_valid_int()


static func _res_token(base: String) -> int:
	for t: String in _tokens(base):
		if _is_res(t):
			return int(t.trim_suffix("k")) * 1024
	return 0


static func _lod_token(base: String) -> int:
	var tokens: PackedStringArray = _tokens(base)
	for i: int in tokens.size():
		var t: String = tokens[i]
		if t.begins_with("lod") and t.trim_prefix("lod").is_valid_int():
			return int(t.trim_prefix("lod"))
		if t == "lod" and i + 1 < tokens.size() and tokens[i + 1].is_valid_int():
			return int(tokens[i + 1])
	return -1


## Convention de normal map lue dans le nom : "dx", "gl" ou "".
static func _normal_conv(base: String) -> String:
	for t: String in _tokens(base):
		if t in ["dx", "directx", "normaldx"]:
			return "dx"
		if t in ["gl", "opengl", "normalgl"]:
			return "gl"
	return ""


static func _lod_rank(l: int) -> int:
	return 1000 if l == -2 else (500 if l == -1 else l)
