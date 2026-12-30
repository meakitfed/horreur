class_name WorldLibrary
extends RefCounted
## Les mondes livrés avec le jeu : SEEDS (la même liste pour tous), et leurs données calculées au
## build par tools/mondes/calculer.gd (un fichier <graine>.monde par monde). Une partie tire sa graine ici ;
## World.generate relit alors les calculs au lieu de les refaire. Fichier absent ou périmé : le
## monde est calculé, à l'identique, seulement plus lentement.
## Dossier : « mondes » à côté de l'exécutable (jeu publié), « build/mondes » dans l'éditeur.
## Validité : dans l'éditeur, l'empreinte de la génération (WorldCache.gen_hash) écrite dans chaque
## fichier ; dans le jeu publié (scripts compilés, empreinte différente), la version du jeu dans VERSION_FILE.

const SEEDS: PackedInt32Array = [
	286793, 707961, 130326, 396891, 311308, 248745, 873661, 769018, 195418, 143178,
	553906, 769611, 838386, 425155, 47794, 95002, 430237, 193050, 415147, 377116,
	499413, 838894, 959489, 753777, 912091, 113571, 641169, 207848, 23542, 722881,
	943049, 280254, 147207, 620448, 320761, 682773, 542480, 210703, 937356, 212210,
	498171, 650957, 919594, 554903, 464588, 572276, 906228, 533123, 879248, 915380,
]
const EXTENSION := ".monde"
const VERSION_FILE := "version.txt"
const PLAYED_FILE := "user://mondes_joues.cfg"
const MAGIC := "horreur-monde-1"

## Dossier imposé (tests) ; vide : dossier normal.
static var dir_override: String = ""
static var _hash: String = ""


static func dir() -> String:
	if not dir_override.is_empty():
		return dir_override
	if OS.has_feature("template"):
		return OS.get_executable_path().get_base_dir().path_join("mondes")
	return ProjectSettings.globalize_path("res://build/mondes")


static func path_of(world_seed: int, folder: String = dir()) -> String:
	return folder.path_join(str(world_seed) + EXTENSION)


## Graine de la prochaine partie : au hasard parmi les mondes pas encore joués (puis on recommence),
## ceux dont les données sont là d'abord.
static func pick() -> int:
	var cfg := ConfigFile.new()
	cfg.load(PLAYED_FILE)
	var played: PackedInt32Array = cfg.get_value("mondes", "joues", PackedInt32Array())
	var pool: PackedInt32Array = _ready_seeds()
	if pool.is_empty():
		pool = SEEDS
	var fresh := PackedInt32Array()
	for s: int in pool:
		if not played.has(s):
			fresh.append(s)
	if fresh.is_empty():
		# Tous joués : nouveau tour, sans retomber sur le dernier.
		var last: int = played[played.size() - 1]
		played.clear()
		for s: int in pool:
			if s != last or pool.size() == 1:
				fresh.append(s)
	var chosen: int = fresh[randi() % fresh.size()]
	played.append(chosen)
	cfg.set_value("mondes", "joues", played)
	cfg.save(PLAYED_FILE)
	return chosen


static func _ready_seeds() -> PackedInt32Array:
	var out := PackedInt32Array()
	for s: int in SEEDS:
		if FileAccess.file_exists(path_of(s)):
			out.append(s)
	return out


## Données du monde, ou un WorldMemo vide si elles manquent ou sont périmées.
static func open(world_seed: int) -> WorldMemo:
	var path: String = path_of(world_seed)
	if not FileAccess.file_exists(path) or not _version_ok():
		return WorldMemo.new()
	var data: Dictionary = read(path, "" if OS.has_feature("template") else fingerprint())
	return WorldMemo.from_data(data)


static func _version_ok() -> bool:
	if not OS.has_feature("template"):
		return true
	return FileAccess.get_file_as_string(dir().path_join(VERSION_FILE)).strip_edges() == NetConfig.version()


## Empreinte de la génération (calculée une fois par lancement).
static func fingerprint() -> String:
	if _hash.is_empty():
		_hash = WorldCache.gen_hash()
	return _hash


## Contenu d'un fichier ; vide s'il est illisible ou si son empreinte n'est pas expected (non vide).
static func read(path: String, expected: String) -> Dictionary:
	var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	if f == null or f.get_pascal_string() != MAGIC:
		return {}
	if f.get_pascal_string() != expected and not expected.is_empty():
		return {}
	var v: Variant = f.get_var()
	return v if v is Dictionary else {}


## Vrai si le fichier existe avec cette empreinte (lit seulement l'en-tête).
static func is_current(path: String, expected: String) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var f := FileAccess.open_compressed(path, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
	return f != null and f.get_pascal_string() == MAGIC and f.get_pascal_string() == expected


## Écrit d'abord à côté puis renomme : un calcul interrompu ne laisse jamais un fichier à moitié écrit.
static func write(path: String, memo: WorldMemo, stamp: String) -> Error:
	var tmp: String = path + ".tmp"
	var f := FileAccess.open_compressed(tmp, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
	if f == null:
		return FileAccess.get_open_error()
	f.store_pascal_string(MAGIC)
	f.store_pascal_string(stamp)
	f.store_var(memo.data())
	f.close()
	return DirAccess.rename_absolute(tmp, path)
