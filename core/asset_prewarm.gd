class_name AssetPrewarm
extends RefCounted
## Préchargement, sur les threads de chargement, des ressources dont chaque génération a besoin :
## modèles (mobilier, végétation), matériaux de l'environnement, decals, archétypes des maisons.
## Lancé dès le menu (start) : le chargement avance pendant que les joueurs se retrouvent. La
## génération appelle collect() avant de commencer : les ressources sont alors en cache et le restent.
## Pas le catalogue (assets/library, ~1,8 Go) : le décor charge à la demande ce qu'il tire.
## Sans effet sur le déterminisme : seul le moment du chargement change.

const DIRS: Array[String] = [
	"res://assets/models/",
	"res://env/materials/",
	"res://assets/decals/",
	"res://procgen/house/archetypes/",
]
const EXTENSIONS: Array[String] = ["gltf", "glb", "tres", "res", "png", "jpg"]

static var _pending: PackedStringArray = []
## Références gardées : une ressource sans référence sortirait du cache.
static var _kept: Array[Resource] = []
static var _started: bool = false


## Lance le chargement en tâche de fond (une seule fois par session).
static func start() -> void:
	if _started:
		return
	_started = true
	# Sans affichage (tests), le rendu factice ne supporte pas la création de textures depuis
	# plusieurs threads à la fois : on laisse la génération charger à la demande.
	if DisplayServer.get_name() == "headless":
		return
	for dir: String in DIRS:
		for path: String in _list(dir):
			if ResourceLoader.has_cached(path):
				continue
			if ResourceLoader.load_threaded_request(path) == OK:
				_pending.append(path)


## Récupère ce qui a été lancé (attend ce qui est encore en cours).
static func collect() -> void:
	for path: String in _pending:
		var res: Resource = ResourceLoader.load_threaded_get(path)
		if res != null:
			_kept.append(res)
	_pending.clear()


## Ressources du dossier et de ses sous-dossiers (noms d'origine, aussi dans un jeu exporté).
static func _list(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for name: String in ResourceLoader.list_directory(dir):
		if name.ends_with("/"):
			out.append_array(_list(dir + name))
		elif EXTENSIONS.has(name.get_extension().to_lower()):
			out.append(dir + name)
	return out
