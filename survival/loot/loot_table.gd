class_name LootTable
extends Resource
## Table de butin d'un type de pièce (loot/defs/<id>.tres + 1 ligne SurvivalRegistry.LOOT).
## Une table sans room_types sert les pièces qu'aucune autre ne sert. Tirage déterministe : le
## générateur vient de la graine de l'emplacement (LootPlacer).

@export var id: StringName = &""
## Types de pièce servis (HousePlan.RoomType) ; vide = table par défaut.
@export var room_types: Array[HousePlan.RoomType] = []
## Surfaces servies (LootSpot.FLOOR, LootSpot.FURNITURE) ; vide = toutes.
@export var surfaces: Array[StringName] = []
## Chance qu'un emplacement servi reçoive un objet.
@export_range(0.0, 1.0) var fill_chance: float = 0.5
@export var entries: Array[LootEntry] = []


func is_default() -> bool:
	return room_types.is_empty()


func serves(room_type: int, surface: StringName) -> bool:
	return (room_types.is_empty() or room_types.has(room_type)) and (surfaces.is_empty() or surfaces.has(surface))


## Tire le contenu d'un emplacement (null = rien). Consomme toujours le même nombre de tirages
## pour un même résultat : déterministe pour un même générateur.
func roll(rng: RandomNumberGenerator) -> ItemStack:
	if rng.randf() >= fill_chance or entries.is_empty():
		return null
	var total: float = 0.0
	for e: LootEntry in entries:
		total += maxf(e.weight, 0.0)
	if total <= 0.0:
		return null
	var r: float = rng.randf() * total
	for e: LootEntry in entries:
		r -= maxf(e.weight, 0.0)
		if r < 0.0 and e.item != null:
			var stack := ItemStack.new(e.item.id, rng.randi_range(maxi(e.min_count, 1), maxi(e.max_count, e.min_count)))
			for c: ItemComponent in e.item.components:
				c.init_state(stack, rng)
			return stack
	return null
