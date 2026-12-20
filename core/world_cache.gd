class_name WorldCache
extends RefCounted
## Monde réutilisé d'un lancement à l'autre en solo (builds de debug seulement : éditeur, build de dev).
## Le monde découle entièrement de sa graine : on mémorise la graine du dernier monde solo dans
## FILE, avec l'empreinte de la génération (contenu de core/ et procgen/ + GEN_VERSION). Si
## l'empreinte change (code ou données de génération modifiés), le fichier est supprimé et la partie
## solo suivante tire un nouveau monde. Multijoueur non concerné (l'hôte tire sa graine comme avant).
## Effacer à la main : supprimer FILE (%APPDATA%/Godot/app_userdata/Horreur/world_cache.cfg).

const FILE := "user://world_cache.cfg"
## À incrémenter si la génération change hors de core/ et procgen/ (ex. assets ou monstres lus par
## la génération) : l'empreinte automatique ne voit que ces deux dossiers.
const GEN_VERSION := 1
const DIRS: PackedStringArray = ["res://core", "res://procgen"]


## Graine de la partie solo : celle du dernier monde si l'empreinte n'a pas changé, sinon fallback.
static func solo_seed(fallback: int) -> int:
	if not OS.is_debug_build():
		return fallback
	var cfg := ConfigFile.new()
	if cfg.load(FILE) != OK:
		return fallback
	if str(cfg.get_value("world", "gen_hash", "")) != gen_hash():
		clear()
		print("WorldCache : génération modifiée, ancien monde supprimé")
		return fallback
	var s: int = int(cfg.get_value("world", "seed", fallback))
	print("WorldCache : monde du lancement précédent réutilisé (graine %d)" % s)
	return s


## Mémorise la graine du monde solo courant.
static func remember(world_seed: int) -> void:
	if not OS.is_debug_build():
		return
	var cfg := ConfigFile.new()
	cfg.set_value("world", "seed", world_seed)
	cfg.set_value("world", "gen_hash", gen_hash())
	cfg.save(FILE)


static func clear() -> void:
	if FileAccess.file_exists(FILE):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(FILE))


## Empreinte de la génération : GEN_VERSION et contenu de tous les fichiers de DIRS (hors .uid et
## .import), dans l'ordre des chemins.
static func gen_hash() -> String:
	var files: PackedStringArray = []
	for d: String in DIRS:
		_collect(d, files)
	files.sort()
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(str(GEN_VERSION).to_utf8_buffer())
	for f: String in files:
		h.update(f.to_utf8_buffer())
		var bytes: PackedByteArray = FileAccess.get_file_as_bytes(f)
		if not bytes.is_empty():
			h.update(bytes)
	return h.finish().hex_encode()


static func _collect(dir: String, out: PackedStringArray) -> void:
	for f: String in DirAccess.get_files_at(dir):
		if not f.ends_with(".uid") and not f.ends_with(".import"):
			out.append(dir.path_join(f))
	for sub: String in DirAccess.get_directories_at(dir):
		_collect(dir.path_join(sub), out)
