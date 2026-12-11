class_name AssetCatalog
extends Resource
## Catalogue data-driven des assets de assets/library/ : requêtes par catégorie et étiquettes,
## tirage pondéré déterministe (un seul rng.randf() par tirage) et anti-répétition (AssetUsage).
##   var cat := AssetCatalog.load_default()
##   var rng := ctx.rng("house_props")
##   var usage := AssetUsage.new(0.3)
##   var lamp := cat.pick(rng, &"light_ceiling", ["room:kitchen"], [], ["state:ruined"], usage)
##   if lamp: add_child(lamp.instantiate())
## Le fichier catalog.tres est généré par build_catalog.gd depuis catalog_source.json.

const DEFAULT_PATH := "res://assets/library/catalog.tres"

## Entrées triées par id (ordre stable : condition du déterminisme).
@export var entries: Array[AssetEntry] = []

static var _default: AssetCatalog = null
var _by_id: Dictionary[StringName, AssetEntry] = {}


static func load_default() -> AssetCatalog:
	if _default == null:
		_default = load(DEFAULT_PATH)
	return _default


func get_entry(id: StringName) -> AssetEntry:
	if _by_id.size() != entries.size():
		_by_id.clear()
		for e: AssetEntry in entries:
			_by_id[e.id] = e
	return _by_id.get(id, null)


func categories() -> Array[StringName]:
	var out: Array[StringName] = []
	for e: AssetEntry in entries:
		if not out.has(e.category):
			out.append(e.category)
	return out


## Entrées d'une catégorie (&"" = toutes) qui ont toutes les étiquettes de `all_tags`,
## au moins une de `any_tags` (si non vide) et aucune de `none_tags`.
## Astuce : room:any est traité comme compatible avec toute pièce demandée dans any_tags.
func query(category: StringName, all_tags: PackedStringArray = PackedStringArray(),
		any_tags: PackedStringArray = PackedStringArray(),
		none_tags: PackedStringArray = PackedStringArray()) -> Array[AssetEntry]:
	var out: Array[AssetEntry] = []
	for e: AssetEntry in entries:
		if category != &"" and e.category != category:
			continue
		if _matches(e, all_tags, any_tags, none_tags):
			out.append(e)
	return out


## Tirage pondéré dans une requête. Renvoie null si rien ne correspond.
func pick(rng: RandomNumberGenerator, category: StringName,
		all_tags: PackedStringArray = PackedStringArray(),
		any_tags: PackedStringArray = PackedStringArray(),
		none_tags: PackedStringArray = PackedStringArray(),
		usage: AssetUsage = null) -> AssetEntry:
	return pick_from(rng, query(category, all_tags, any_tags, none_tags), usage)


## Tirage pondéré (poids x pénalité d'usage) parmi des candidats ; marque l'entrée tirée dans `usage`.
## Consomme toujours exactement un rng.randf() (même s'il n'y a qu'un candidat).
static func pick_from(rng: RandomNumberGenerator, candidates: Array[AssetEntry], usage: AssetUsage = null) -> AssetEntry:
	var r: float = rng.randf()
	if candidates.is_empty():
		return null
	var weights := PackedFloat64Array()
	var total: float = 0.0
	for e: AssetEntry in candidates:
		var w: float = maxf(e.weight, 0.0)
		if usage != null:
			w *= usage.factor(e.id)
		weights.append(w)
		total += w
	var chosen: AssetEntry = candidates[candidates.size() - 1]
	if total <= 0.0:
		chosen = candidates[mini(int(r * candidates.size()), candidates.size() - 1)]
	else:
		var acc: float = 0.0
		var target: float = r * total
		for i: int in candidates.size():
			acc += weights[i]
			if target < acc:
				chosen = candidates[i]
				break
	if usage != null:
		usage.mark(chosen.id)
	return chosen


static func _matches(e: AssetEntry, all_tags: PackedStringArray, any_tags: PackedStringArray,
		none_tags: PackedStringArray) -> bool:
	for t: String in all_tags:
		if not _has(e, t):
			return false
	for t: String in none_tags:
		if e.tags.has(t):
			return false
	if any_tags.is_empty():
		return true
	for t: String in any_tags:
		if _has(e, t):
			return true
	return false


static func _has(e: AssetEntry, t: String) -> bool:
	if e.tags.has(t):
		return true
	# room:any convient à toute pièce intérieure.
	return t.begins_with("room:") and t != "room:exterior" and e.tags.has("room:any")
