class_name MonsterRegistry
extends RefCounted
## Monstres qui apparaissent dans le monde généré (étape procgen/monster), dans cet ordre.
## Ajouter un monstre = une ligne ici, vers sa MonsterDef.

const DEFS: Array[MonsterDef] = [
	preload("res://monsters/grand_maigre/grand_maigre.tres"),
]
