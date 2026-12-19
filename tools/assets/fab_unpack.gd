extends RefCounted
## Décompression sûre d'un zip Fab dans un dossier temporaire (hors du projet). Rien n'est
## exécuté : seuls les fichiers d'extension connue (maillages, images, json) sont écrits, les
## chemins absolus ou qui remontent (« .. ») sont refusés. Le zip d'origine n'est jamais touché.

const ALLOWED: PackedStringArray = ["fbx", "gltf", "glb", "bin", "obj", "jpg", "jpeg", "png", "tga",
	"exr", "tif", "tiff", "bmp", "webp", "json", "zip"]
## Taille maximale d'un fichier extrait (octets).
const MAX_BYTES := 768 * 1024 * 1024


## Dossier temporaire racine des imports (sous %TEMP%).
static func temp_root() -> String:
	var t: String = OS.get_environment("TEMP")
	if t.is_empty():
		t = OS.get_user_data_dir()
	return t.replace("\\", "/").path_join("horreur_fab_import")


## Décompresse zip_path dans un dossier neuf de temp_root(). Renvoie ce dossier ("" si échec).
static func unpack(zip_path: String, log: Array[String]) -> String:
	var dest: String = temp_root().path_join(_slug(zip_path.get_file().get_basename()))
	clear(dest)
	DirAccess.make_dir_recursive_absolute(dest)
	if not _extract(zip_path, dest, log, 0):
		return ""
	return dest


## Supprime un dossier temporaire (seulement s'il est sous temp_root()).
static func clear(dir: String) -> void:
	if not dir.begins_with(temp_root()) or not DirAccess.dir_exists_absolute(dir):
		return
	for f: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	for d: String in DirAccess.get_directories_at(dir):
		clear(dir.path_join(d))
	DirAccess.remove_absolute(dir)


## Tous les fichiers d'un dossier, récursivement (chemins absolus).
static func list_files(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f: String in DirAccess.get_files_at(dir):
		out.append(dir.path_join(f))
	for d: String in DirAccess.get_directories_at(dir):
		out.append_array(list_files(dir.path_join(d)))
	return out


static func _extract(zip_path: String, dest: String, log: Array[String], depth: int) -> bool:
	var zr := ZIPReader.new()
	if zr.open(zip_path) != OK:
		log.append("zip illisible : " + zip_path)
		return false
	for entry: String in zr.get_files():
		var rel: String = entry.replace("\\", "/")
		if rel.ends_with("/"):
			continue
		if not _safe(rel):
			log.append("ignoré (chemin refusé) : " + rel)
			continue
		var ext: String = rel.get_extension().to_lower()
		if not ALLOWED.has(ext):
			log.append("ignoré (type non pris) : " + rel)
			continue
		var data: PackedByteArray = zr.read_file(entry)
		if data.size() > MAX_BYTES:
			log.append("ignoré (trop gros) : " + rel)
			continue
		var out: String = dest.path_join(rel)
		DirAccess.make_dir_recursive_absolute(out.get_base_dir())
		var fa := FileAccess.open(out, FileAccess.WRITE)
		if fa == null:
			log.append("écriture impossible : " + out)
			continue
		fa.store_buffer(data)
		fa.close()
		# Zip imbriqué (certains packs Fab) : un niveau, dans un sous-dossier, puis on l'efface.
		if ext == "zip":
			if depth == 0:
				_extract(out, out.get_basename(), log, depth + 1)
			DirAccess.remove_absolute(out)
	zr.close()
	return true


static func _safe(rel: String) -> bool:
	if rel.is_empty() or rel.begins_with("/") or rel.contains(":"):
		return false
	for part: String in rel.split("/"):
		if part == "..":
			return false
	return true


static func _slug(s: String) -> String:
	var out: String = ""
	for c: String in s.to_lower():
		out += c if (c >= "a" and c <= "z") or (c >= "0" and c <= "9") else "_"
	return out
