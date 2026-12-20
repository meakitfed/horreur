extends GenStep
## Ambiance des souterrains (décor narratif, poussière, sons) : après underground (réseaux,
## zones, racines, paysage sonore dans ctx) et underground_lights, dont le décor évite les
## emplacements (ctx.underground_reserved). Pose tout sous la racine de chaque réseau
## (ctx.underground_roots, masquée avec lui). Détail : UndergroundAmbience.

const KIT: UndergroundKit = preload("res://procgen/underground/underground_kit.tres")


func id() -> String:
	return "underground_ambience"


func run(ctx: GenContext, _out: Node3D) -> void:
	var by_net: Dictionary[int, Array] = {}
	for z: UndergroundZone in ctx.underground_zones:
		if not by_net.has(z.network):
			by_net[z.network] = []
		(by_net[z.network] as Array).append(z)
	for i: int in mini(ctx.underground.size(), ctx.underground_roots.size()):
		var n: UndergroundNetwork = ctx.underground[i]
		var zs: Array[UndergroundZone] = []
		zs.assign(by_net.get(n.id, []))
		var amb := UndergroundAmbience.new(ctx, n, UndergroundField.new(n), KIT)
		await amb.build(zs, ctx.underground_roots[i], ctx.underground_soundscape, ctx.underground_reserved)
		await ctx.checkpoint()
