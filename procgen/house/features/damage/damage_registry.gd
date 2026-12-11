class_name DamageRegistry
extends RefCounted
## Registre des archétypes de dégâts (procgen/house/archetypes/damage/*.tres, DamageArchetype).
## Ajouter un dégât = un .tres (copier un voisin) + une ligne ici. Nouveau comportement : un script
## features/damage/kinds/<nom>.gd (extends DamageKind) référencé par le .tres (implementation).
## Ordre = ordre des tirages (garder l'ordre pour le déterminisme ; ajouter à la fin).

const ARCHETYPES: PackedStringArray = [
	"res://procgen/house/archetypes/damage/wall_plaster_lath.tres",
	"res://procgen/house/archetypes/damage/wall_plaster_brick.tres",
	"res://procgen/house/archetypes/damage/wall_paint_peel.tres",
	"res://procgen/house/archetypes/damage/wall_breach.tres",
	"res://procgen/house/archetypes/damage/wall_collapse.tres",
	"res://procgen/house/archetypes/damage/floor_boards.tres",
	"res://procgen/house/archetypes/damage/floor_hole.tres",
	"res://procgen/house/archetypes/damage/floor_hole_small.tres",
	"res://procgen/house/archetypes/damage/floor_sag.tres",
	"res://procgen/house/archetypes/damage/floor_weak.tres",
	"res://procgen/house/archetypes/damage/ceiling_sag.tres",
	"res://procgen/house/archetypes/damage/ceiling_hole.tres",
	"res://procgen/house/archetypes/damage/roof_tiles.tres",
	"res://procgen/house/archetypes/damage/roof_hole.tres",
]

static var _all: Array[DamageArchetype] = []
static var _kinds: Dictionary = {} ## Script -> DamageKind


static func all() -> Array[DamageArchetype]:
	if _all.is_empty():
		for p: String in ARCHETYPES:
			var a: DamageArchetype = load(p) as DamageArchetype
			if a == null or a.implementation == null:
				push_error("Dégâts : archétype invalide %s" % p)
				continue
			_all.append(a)
	return _all


## Implémentation (partagée, sans état) d'un archétype.
static func kind_of(a: DamageArchetype) -> DamageKind:
	if not _kinds.has(a.implementation):
		_kinds[a.implementation] = a.implementation.new() as DamageKind
	return _kinds[a.implementation]


static func find(id: StringName) -> DamageArchetype:
	for a: DamageArchetype in all():
		if a.id == id:
			return a
	return null
