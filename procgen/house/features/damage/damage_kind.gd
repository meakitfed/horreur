class_name DamageKind
extends RefCounted
## Implémentation d'un type de dégâts (features/damage/kinds/<nom>.gd), partagée par les
## archétypes (DamageArchetype.implementation) qui la référencent. Sans état : tout ce qui est
## propre à un dégât est dans son DamageSite.
## Cycle :
## 1. plan(planner, arch, rng, hint) : choisit un emplacement valide (sans rien modifier), ou null.
##    hint (DamagePlanner.Hint) non nul : tirage en cascade (sous une fuite), près de hint.center.
## 2. apply(planner, site) : modifie le contexte (trous, brèches, réservations, zones mouillées,
##    cascades d'eau via planner.water()).
## 3. build(ctx, site, out) : structure permanente (collisions, surfaces qui remplacent celles
##    retirées du maillage de la géométrie, corps, planchers affaiblis).
## 4. detail(ctx, site, out) : visuel streamé sans collision, fonction pure de (ctx, site).
## Réglages : site.arch.param("damage/<nom>", défaut).


## Sorties d'une passe : lots de maillage (intérieur, extérieur) et nœud parent.
class Out:
	var interior := DamageGeom.new()
	var exterior := DamageGeom.new()
	var root: Node3D
	## Zones de sol mouillées par la pluie à dessiner (Vector3(x, y, z) du coin, Vector2 taille) :
	## [Rect2, y].
	var wet: Array[Array] = []
	## Decals : [chemin, Transform3D, taille, alpha].
	var decals: Array[Array] = []


func plan(_p: DamagePlanner, _arch: DamageArchetype, _rng: RandomNumberGenerator, _hint: DamagePlanner.Hint) -> DamageSite:
	return null


func apply(_p: DamagePlanner, _site: DamageSite) -> void:
	pass


func build(_ctx: HouseContext, _site: DamageSite, _out: Out) -> void:
	pass


func detail(_ctx: HouseContext, _site: DamageSite, _out: Out) -> void:
	pass


static func param(arch: DamageArchetype, key: String, default: Variant) -> Variant:
	return arch.param("damage/" + key, default)


## Matériau mis à nu tiré dans le catalogue (catégorie damage, étiquettes de l'archétype).
static func exposed_material(ctx: HouseContext, arch: DamageArchetype, rng: RandomNumberGenerator, use: String, fallback: String) -> String:
	if arch.materials.is_empty() or ctx.catalog == null:
		return fallback
	var e: AssetEntry = ctx.catalog.pick(rng, &"damage", PackedStringArray([use]), arch.materials, PackedStringArray(), ctx.usage)
	return "cat:%s" % e.id if e != null else fallback


## Revêtement d'une face de mur en u (comme la géométrie : segment imposé, sinon pièce ou façade).
static func face_material(ctx: HouseContext, w: HouseWall, side: int, u: float) -> Material:
	var seg: HouseWall.WallSegment = w.segment_at(side, u)
	if seg != null and seg.material != null:
		return seg.material
	var rid: int = w.room_at(side, u)
	if rid < 0:
		return ctx.palette.foundation_wet if w.fp.kind == FloorPlan.Kind.BASEMENT else ctx.palette.exterior_wet
	return ctx.palette.room_walls[w.fp.rooms[rid].uid]


static func floor_material(ctx: HouseContext, level: int, room: int) -> Material:
	var uid: int = ctx.plan.levels[level].rooms[room].uid
	var region: SurfaceRegion = ctx.floors[uid]
	return region.material if region.material != null else ctx.palette.room_floors[uid]


static func ceiling_material(ctx: HouseContext, level: int, room: int) -> Material:
	var region: SurfaceRegion = ctx.ceilings[ctx.plan.levels[level].rooms[room].uid]
	return region.material if region.material != null else ctx.palette.ceiling
