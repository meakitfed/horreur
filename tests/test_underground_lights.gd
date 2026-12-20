extends TestCase
## Éclairage allumable des mines (procgen/underground/lights/) :
## - plan : déterministe, au moins un circuit par réseau, jamais toutes les zones, jamais dans une
##   tranchée ni un escalier, une zone dans un seul circuit, luminaires acceptés par leur zone,
##   lumières sous la voûte et au-dessus de la tête, dans l'air (rayon depuis le sol), commande
##   près d'une zone du circuit ;
## - en jeu : tout est éteint au départ, la commande allume (lumières visibles, invite changée) et
##   éteint ; l'aiguillage réseau (NetInteract) envoie l'état voulu, rejoué sans bascule croisée ;
##   budget de sources et d'ombres respecté quand tout est allumé ;
## - catalogue : chaque archétype a sa ligne dans docs/CATALOGUE.md.

const SEEDS: Array[int] = [1, 42]
const LIGHTS_STEP := preload("res://procgen/underground/lights/mine_lights_step.gd")


func run(tree: SceneTree) -> void:
	_check_catalogue()
	for s: int in SEEDS:
		var root := Node3D.new()
		tree.root.add_child(root)
		var ctx := GenContext.new(s)
		var out: Node3D
		for script: Script in GenPipeline.STEPS:
			var step: GenStep = script.new()
			out = Node3D.new()
			out.name = step.id().to_pascal_case()
			root.add_child(out)
			await step.run(ctx, out)
			if script == LIGHTS_STEP:
				break
		var rt: MineLightsRuntime = out.get_node_or_null("MineLights") as MineLightsRuntime
		check(rt != null, "graine %d : pas de MineLightsRuntime" % s)
		if rt == null:
			root.queue_free()
			continue
		_check_plan(ctx, rt.circuits, s)
		await physics_frames(tree, 3)
		_check_air(ctx, rt.circuits, root.get_world_3d().direct_space_state, s)
		await _check_runtime(tree, root, rt, s)
		root.queue_free()
		await tree.process_frame


func _check_plan(ctx: GenContext, circuits: Array[MineCircuit], s: int) -> void:
	var again: Array[MineCircuit] = MineLightPlanner.new(ctx.underground_zones, MineLightRegistry.TUNING, ctx.rng("underground_lights")).plan()
	check(again.size() == circuits.size(), "graine %d : plan non déterministe (nombre)" % s)
	for i: int in mini(again.size(), circuits.size()):
		check(again[i].describe() == circuits[i].describe(), "graine %d : circuit %d non déterministe" % [s, i])
	var zones: Array[UndergroundZone] = ctx.underground_zones
	var owner: Dictionary[int, int] = {}
	var per_net: Dictionary[int, int] = {}
	for c: MineCircuit in circuits:
		per_net[c.network] = per_net.get(c.network, 0) + 1
		check(c.light_count() > 0 and c.light_count() <= MineLightRegistry.TUNING.max_lights, "graine %d : circuit %d avec %d lumières" % [s, c.id, c.light_count()])
		check(c.switch_arch != null and c.state.behaviour != null, "graine %d : circuit %d sans commande ou comportement" % [s, c.id])
		check(not c.state.on, "graine %d : circuit %d allumé au départ" % [s, c.id])
		for zid: int in c.zones:
			var z: UndergroundZone = zones[zid]
			check(MineLightPlanner.LIT_KINDS.has(z.kind), "graine %d : zone %d (%s) éclairée" % [s, zid, z.kind])
			check(not owner.has(zid), "graine %d : zone %d dans deux circuits" % [s, zid])
			owner[zid] = c.id
			check(z.network == c.network, "graine %d : circuit %d sur deux réseaux" % [s, c.id])
		for f: MineCircuit.Fixture in c.fixtures:
			var z: UndergroundZone = zones[f.zone]
			check(c.zones.has(f.zone), "graine %d : luminaire hors des zones du circuit %d" % [s, c.id])
			check(f.arch.accepts(z), "graine %d : %s refusé par la zone %d (%s)" % [s, f.arch.id, z.id, z.kind])
			var box: AABB = z.bounds.grow(0.6)
			for p: Vector3 in f.lights:
				check(box.has_point(p), "graine %d : lumière de %s hors de sa zone %d (%s)" % [s, f.arch.id, z.id, p])
		var near: bool = false
		for zid: int in c.zones:
			if zones[zid].bounds.grow(1.5).has_point(c.switch_xf.origin):
				near = true
		check(near, "graine %d : commande du circuit %d loin de ses zones" % [s, c.id])
	for n: UndergroundNetwork in ctx.underground:
		check(per_net.get(n.id, 0) > 0, "graine %d : réseau %d sans circuit" % [s, n.id])
	var lit_rooms: int = 0
	var rooms: int = 0
	for z: UndergroundZone in zones:
		if z.kind == &"room":
			rooms += 1
			if owner.has(z.id):
				lit_rooms += 1
	check(owner.size() < zones.size(), "graine %d : toutes les zones sont éclairées" % s)
	print("graine %d : %d circuits, %d zones éclairées sur %d (salles %d/%d)" % [s, circuits.size(), owner.size(), zones.size(), lit_rooms, rooms])


## Chaque source est dans l'air (rayon depuis le point de marche le plus proche, 1 m au-dessus)
## et, sauf les lanternes de paroi, au-dessus de la tête (rayon vers le sol réel).
func _check_air(ctx: GenContext, circuits: Array[MineCircuit], space: PhysicsDirectSpaceState3D, s: int) -> void:
	var bad: int = 0
	var total: int = 0
	var first: String = ""
	for c: MineCircuit in circuits:
		for f: MineCircuit.Fixture in c.fixtures:
			var z: UndergroundZone = ctx.underground_zones[f.zone]
			for p: Vector3 in f.lights:
				var from: Vector3 = z.floor_points[0]
				for q: Vector3 in z.floor_points:
					if q.distance_squared_to(p) < from.distance_squared_to(p):
						from = q
				from += Vector3.UP * 1.0
				var ray := PhysicsRayQueryParameters3D.create(from, p)
				ray.collision_mask = 1
				total += 1
				if not space.intersect_ray(ray).is_empty():
					bad += 1
					if first.is_empty():
						first = "%s zone %d (%s) %s" % [f.arch.id, z.id, z.kind, p]
				if f.arch.mount == MineLightFixture.Mount.WALL:
					continue
				var down := PhysicsRayQueryParameters3D.create(p, p + Vector3.DOWN * 6.0)
				down.collision_mask = 1
				var hit: Dictionary = space.intersect_ray(down)
				if not hit.is_empty():
					var h: float = p.y - (hit[&"position"] as Vector3).y
					check(h >= 1.75, "graine %d : %s trop bas, zone %d (%s), %.2f m du sol" % [s, f.arch.id, z.id, z.kind, h])
	check(bad * 10 <= total, "graine %d : %d / %d lumières dans la roche (ex. %s)" % [s, bad, total, first])


func _check_runtime(tree: SceneTree, root: Node3D, rt: MineLightsRuntime, s: int) -> void:
	check(rt.rigs.size() == rt.circuits.size(), "graine %d : circuits non construits" % s)
	if rt.rigs.is_empty():
		return
	for rig: MineLightsRuntime.Rig in rt.rigs:
		for l: OmniLight3D in rig.lights:
			check(not l.visible, "graine %d : lumière visible au départ" % s)
	var rig: MineLightsRuntime.Rig = rt.rigs[0]
	var c: MineCircuit = rig.circuit
	c.state.behaviour = LightingRegistry.behaviour(&"perfect")
	var it: Interactable = rig.interactable
	check(it != null and Interactable.of(it.get_parent()) == it, "graine %d : commande non visable" % s)
	var off_prompt: String = it.prompt
	it.interact(null)
	await physics_frames(tree, 4)
	check(c.state.on, "graine %d : la commande n'allume pas" % s)
	check(it.prompt != off_prompt, "graine %d : invite inchangée après allumage" % s)
	check(_visible(rig) > 0, "graine %d : aucune lumière visible une fois allumé" % s)
	it.interact(null)
	await physics_frames(tree, 2)
	check(not c.state.on and _visible(rig) == 0, "graine %d : la commande n'éteint pas" % s)

	# Aiguillage réseau : état voulu envoyé, rejoué chez soi, idempotent.
	var relay := NetInteract.new()
	relay.root = root
	root.add_child(relay)
	var route: Array = rt.net_route_interact(it)
	check(route.size() == 3 and route[0] == rt and route[1] == &"net_set_circuit" and route[2] == [c.id, true], "graine %d : adresse réseau inattendue %s" % [s, route])
	var old_router: Callable = Interactable.router
	Interactable.router = relay.route
	Interactable.request(it, null)
	check(c.state.on, "graine %d : l'interaction aiguillée n'allume pas" % s)
	rt.net_set_circuit(c.id, true)
	check(c.state.on and c.state.presses == 3, "graine %d : état voulu rejoué deux fois = bascule" % s)
	Interactable.request(it, null)
	check(not c.state.on, "graine %d : l'interaction aiguillée n'éteint pas" % s)
	Interactable.router = old_router

	# Budget : tout allumé.
	for r: MineLightsRuntime.Rig in rt.rigs:
		r.circuit.state.behaviour = LightingRegistry.behaviour(&"perfect")
		rt.net_set_circuit(r.circuit.id, true)
	await physics_frames(tree, 4)
	rt.update_budget()
	var vis: int = 0
	var shadows: int = 0
	for r: MineLightsRuntime.Rig in rt.rigs:
		vis += _visible(r)
		for l: OmniLight3D in r.lights:
			if l.visible and l.shadow_enabled:
				shadows += 1
	check(vis > 0 and vis <= MineLightsRuntime.MAX_ACTIVE, "graine %d : %d sources actives (max %d)" % [s, vis, MineLightsRuntime.MAX_ACTIVE])
	check(shadows <= MineLightsRuntime.MAX_SHADOWS, "graine %d : %d ombres (max %d)" % [s, shadows, MineLightsRuntime.MAX_SHADOWS])
	for r: MineLightsRuntime.Rig in rt.rigs:
		rt.net_set_circuit(r.circuit.id, false)


static func _visible(rig: MineLightsRuntime.Rig) -> int:
	var n: int = 0
	for l: OmniLight3D in rig.lights:
		if l.visible and l.light_energy > 0.0:
			n += 1
	return n


func _check_catalogue() -> void:
	var text: String = FileAccess.get_file_as_string("res://docs/CATALOGUE.md")
	for f: MineLightFixture in MineLightRegistry.FIXTURES:
		check(text.contains("`%s`" % f.id), "luminaire de mine `%s` absent de CATALOGUE.md" % f.id)
	for sw: MineLightSwitch in MineLightRegistry.SWITCHES:
		check(text.contains("`%s`" % sw.id), "commande de mine `%s` absente de CATALOGUE.md" % sw.id)
		check(MineLightModels.SWITCHES.has(sw.model), "commande `%s` : modèle %s inconnu" % [sw.id, sw.model])
