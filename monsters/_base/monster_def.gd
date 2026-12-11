class_name MonsterDef
extends Resource
## Définition d'un monstre pour le monde généré : sa scène, combien en faire apparaître, où,
## et des réglages qui écrasent ceux de la scène. Une def par monstre (`monsters/<nom>/<nom>.tres`),
## enregistrée dans MonsterRegistry.DEFS ; l'étape procgen/monster les fait toutes apparaître.

## Identifiant (snake_case, = nom du dossier). Sert aussi de clé d'aléatoire : placement déterministe.
@export var id: StringName = &""
## Scène dont la racine est un Monster.
@export var scene: PackedScene
## Nombre d'exemplaires dans le monde.
@export_range(0, 5000) var count: int = 1

@export_group("Apparition")
## Les monstres apparaissent sur un point de route (le navmesh couvre les routes), au moins à
## cette distance (m, à plat) du point d'apparition du joueur.
@export var min_player_distance: float = 60.0
## Distance minimale (m) à tout monstre déjà posé, quel qu'il soit.
@export var min_spacing: float = 30.0
## Biomes dominants autorisés au point d'apparition. Vide : tous.
@export var biomes: Array[BiomeMap.Biome] = []

@export_group("Réglages")
## Valeurs qui écrasent celles de la scène, appliquées dès l'entrée dans l'arbre.
## Clé « propriété » pour la racine (ex. "chase_speed"), « Noeud:propriété » pour un enfant
## (ex. "Perception:sight_range").
@export var settings: Dictionary = {}


## Crée un exemplaire sous parent, réglages appliqués (une fois dans l'arbre, pour que les
## nœuds de base créés par Monster existent). Le monstre n'a pas encore réfléchi.
func spawn_under(parent: Node, node_name: String, xform: Transform3D) -> Monster:
	var monster: Monster = scene.instantiate() as Monster
	assert(monster != null, "MonsterDef %s : la racine de la scène n'est pas un Monster" % id)
	monster.name = node_name
	monster.transform = xform
	parent.add_child(monster)
	for key: Variant in settings:
		var path: String = str(key)
		var node: Node = monster
		var property: String = path
		var sep: int = path.rfind(":")
		if sep >= 0:
			node = monster.get_node_or_null(NodePath(path.substr(0, sep)))
			property = path.substr(sep + 1)
		if node == null or not property in node:
			push_error("MonsterDef %s : réglage inconnu « %s »" % [id, path])
			continue
		node.set(property, settings[key])
	return monster


## Vrai si ce monstre peut apparaître dans ce biome dominant.
func allows_biome(biome: int) -> bool:
	return biomes.is_empty() or biomes.has(biome)
