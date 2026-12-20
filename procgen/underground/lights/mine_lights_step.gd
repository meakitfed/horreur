extends GenStep
## Éclairage allumable des mines : dans certaines zones du souterrain (surtout des salles, parfois
## un croisement ou un tronçon de galerie, avec leurs voisines câblées), des luminaires de mine
## éteints et une commande (levier, sectionneur, groupe électrogène) qui les allume.
## Lit ctx.underground_zones (étape underground) ; publie ses emplacements dans
## ctx.underground_reserved (évités par le décor de underground_ambience). Archétypes et
## réglages : MineLightRegistry ; plan : MineLightPlanner ; en jeu : MineLightsRuntime.
## Doc : docs/monde/SOUTERRAINS.md (section « Éclairage allumable »).


## Rayon gardé autour d'un luminaire, place d'accès devant une commande (m).
const FIXTURE_R := 0.45
const SWITCH_ACCESS := 0.5


func id() -> String:
	return "underground_lights"


func run(ctx: GenContext, out: Node3D) -> void:
	if ctx.underground_zones.is_empty():
		return
	var planner := MineLightPlanner.new(ctx.underground_zones, MineLightRegistry.TUNING, ctx.rng(id()))
	var circuits: Array[MineCircuit] = planner.plan()
	_reserve(ctx, circuits)
	await ctx.checkpoint()
	var rt := MineLightsRuntime.new()
	rt.name = "MineLights"
	out.add_child(rt)
	rt.setup(circuits)
	await ctx.checkpoint()


## Publie les emplacements des commandes et des luminaires : le décor (underground_ambience,
## après cette étape) ne s'y pose pas. Une commande garde un peu de place devant elle (accès).
func _reserve(ctx: GenContext, circuits: Array[MineCircuit]) -> void:
	for c: MineCircuit in circuits:
		if c.switch_arch != null:
			var p: Vector3 = c.switch_xf * c.switch_arch.center
			ctx.underground_reserved.append(Vector4(p.x, p.y, p.z, c.switch_arch.size.length() * 0.5 + SWITCH_ACCESS))
		for f: MineCircuit.Fixture in c.fixtures:
			var o: Vector3 = f.xf.origin
			ctx.underground_reserved.append(Vector4(o.x, o.y, o.z, FIXTURE_R))
			for b: Vector3 in f.bulbs:
				ctx.underground_reserved.append(Vector4(b.x, b.y, b.z, FIXTURE_R))
