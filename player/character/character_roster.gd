class_name CharacterRoster
extends RefCounted
## Les personnages jouables (4 au choix dans le menu). Modèles CC0 de Quaternius (Ultimate
## Modular Men/Women) dans assets/characters/models/ ; leurs animations (natives + Universal
## Animation Library reciblée) sont précalculées par tools/bake_character_anims.gd dans
## assets/characters/anims/<id>.res (une AnimationLibrary par personnage, noms ci-dessous).
## Ajouter un personnage : un modèle du même squelette (62 os Quaternius) + une ligne ici, puis
## relancer l'outil de précalcul.

## Noms des animations de la bibliothèque (communs à tous les personnages).
const ANIMS: Array[StringName] = [
	&"idle", &"walk", &"run", &"crouch_idle", &"crouch_walk",
	&"jump_start", &"fall", &"land", &"wave", &"door", &"switch", &"strike", &"pickup",
]

## id, nom affiché, description courte, modèle, bibliothèque d'animations, nœuds masqués.
const DEFS: Array[Dictionary] = [
	{"id": &"victor", "name": "Victor", "desc": "Inspecteur",
		"model": "res://assets/characters/models/victor.glb", "hide": ["Pistol"]},
	{"id": &"leo", "name": "Léo", "desc": "Étudiant",
		"model": "res://assets/characters/models/leo.glb", "hide": []},
	{"id": &"camille", "name": "Camille", "desc": "Photographe",
		"model": "res://assets/characters/models/camille.glb", "hide": []},
	{"id": &"ines", "name": "Inès", "desc": "Technicienne",
		"model": "res://assets/characters/models/ines.glb", "hide": []},
]


static func count() -> int:
	return DEFS.size()


## Définition du personnage index (borné : un index invalide donne le premier).
static func get_def(index: int) -> Dictionary:
	return DEFS[clampi(index, 0, DEFS.size() - 1)]


static func anim_path(index: int) -> String:
	return "res://assets/characters/anims/%s.res" % String(get_def(index)["id"])
