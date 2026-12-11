class_name AssetUsage
extends RefCounted
## Anti-répétition : compte les entrées déjà tirées dans une portée (maison, étage, pièce…).
## Chaque tirage d'une entrée multiplie son poids futur par `penalty` dans cette portée.
## Les portées s'emboîtent : une pièce (enfant) hérite de la pénalité de la maison (parent),
## et marquer dans l'enfant marque aussi le parent.
##   var house := AssetUsage.new(0.35)
##   var room := house.child(0.1)   # forte pénalité dans la pièce, plus faible dans la maison

var penalty: float = 0.25
var parent: AssetUsage = null
var _counts: Dictionary[StringName, int] = {}


func _init(p_penalty: float = 0.25, p_parent: AssetUsage = null) -> void:
	penalty = p_penalty
	parent = p_parent


func child(p_penalty: float = 0.25) -> AssetUsage:
	return AssetUsage.new(p_penalty, self)


func count(id: StringName) -> int:
	return _counts.get(id, 0)


## Facteur multiplicatif du poids d'une entrée (1 si jamais tirée).
func factor(id: StringName) -> float:
	var f: float = pow(penalty, count(id))
	if parent != null:
		f *= parent.factor(id)
	return f


func mark(id: StringName) -> void:
	_counts[id] = count(id) + 1
	if parent != null:
		parent.mark(id)
