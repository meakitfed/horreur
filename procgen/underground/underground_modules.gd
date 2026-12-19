class_name UndergroundModules
extends RefCounted
## Registre des modules de galerie. Ajouter un module = un .tres dans modules/ (UndergroundModule)
## + une ligne ici. Plusieurs modules qui conviennent à la même case sont tirés au poids.

const LIST: Array[UndergroundModule] = [
	preload("res://procgen/underground/modules/cul_de_sac.tres"),
	preload("res://procgen/underground/modules/couloir.tres"),
	preload("res://procgen/underground/modules/virage.tres"),
	preload("res://procgen/underground/modules/croisement_t.tres"),
	preload("res://procgen/underground/modules/croisement.tres"),
	preload("res://procgen/underground/modules/salle.tres"),
	preload("res://procgen/underground/modules/pente.tres"),
	preload("res://procgen/underground/modules/tranchee.tres"),
	preload("res://procgen/underground/modules/escalier_cave.tres"),
]


static func by_id(id: StringName) -> UndergroundModule:
	for m: UndergroundModule in LIST:
		if m.id == id:
			return m
	return null


## Forme attendue pour une case.
static func shape_of(c: UndergroundNetwork.Cell) -> UndergroundModule.Shape:
	match c.role:
		UndergroundNetwork.Role.TRENCH:
			return UndergroundModule.Shape.TRENCH
		UndergroundNetwork.Role.LINK:
			return UndergroundModule.Shape.STAIR
	if c.is_slope():
		return UndergroundModule.Shape.SLOPE
	if c.room:
		return UndergroundModule.Shape.ROOM
	return UndergroundModule.Shape.CORRIDOR


## Choisit le module d'une case (renseigne module et turn). Faux si aucun ne convient.
static func assign(c: UndergroundNetwork.Cell, rng: RandomNumberGenerator) -> bool:
	var shape: UndergroundModule.Shape = shape_of(c)
	var fits: Array[UndergroundModule] = []
	var turns: Array[int] = []
	var total: float = 0.0
	for m: UndergroundModule in LIST:
		if m.shape != shape:
			continue
		var t: int = m.turn_for(c.mask)
		if t < 0:
			continue
		fits.append(m)
		turns.append(t)
		total += m.weight
	if fits.is_empty():
		return false
	var roll: float = rng.randf() * total
	for k: int in fits.size():
		roll -= fits[k].weight
		if roll <= 0.0 or k == fits.size() - 1:
			c.module = fits[k].id
			c.turn = turns[k]
			return true
	return false
