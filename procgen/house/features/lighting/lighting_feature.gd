extends HouseFeature
## Éclairage : luminaires cohérents par pièce et par style de maison, interrupteurs muraux d'époque
## près de la porte d'arrivée (côté poignée, à 1,1 m), lampes posées avec leur propre interrupteur.
## Tout est éteint au départ ; chaque circuit a un comportement (LightBehaviour) tiré selon l'état
## de la maison : parfait, lent, clignotant, grésillant, qui claque, faible, néon hésitant, mort,
## qui s'éteint tout seul...
## - plan() : LightingPlanner (circuits, réservations &"switch" / &"light"), publiés sous
##   &"lighting/circuits" (Array[LightCircuit]).
## - build() : lampes posées sur les plateaux du mobilier (résolues ici, après tous les plan(),
##   réservées &"light" avant la copie des réservations du détail),
##   collision des lampadaires (couche 1 : le navmesh en tient compte).
## - build_detail() : LightingRuntime (modèles, sources, interrupteurs Interactable, sons), sous
##   le budget global LightingBudget. Les corps d'interaction sont sur Interactable.LAYER
##   seulement : ni le joueur ni le navmesh ne les voient.
## Archétypes : procgen/house/archetypes/lighting/ (fixtures, behaviours, switches), enregistrés
## dans LightingRegistry. Le monstre n'agit pas sur ces lumières.

const DATA := &"lighting/circuits"


func id() -> StringName:
	return &"lighting"


func furnishing() -> bool:
	return true


static func circuits_of(ctx: HouseContext) -> Array[LightCircuit]:
	var raw: Variant = ctx.data(DATA)
	if raw == null:
		return []
	return raw


func plan(ctx: HouseContext) -> void:
	var planner := LightingPlanner.new(ctx)
	for fp: FloorPlan in ctx.plan.levels:
		planner.plan_level(fp)
		await ctx.step()
	ctx.publish(DATA, planner.circuits)


func build(ctx: HouseContext, out: Node3D) -> void:
	var circuits: Array[LightCircuit] = circuits_of(ctx)
	LightingPlanner.resolve_lamps(ctx, circuits)
	var body: StaticBody3D = null
	for c: LightCircuit in circuits:
		for f: LightCircuit.Fixture in c.fixtures:
			if not f.placed or f.arch.mount != LightFixture.Mount.FLOOR:
				continue
			if body == null:
				body = StaticBody3D.new()
				body.name = "LampCollision"
				body.set_meta(&"surface", &"wood")
				out.add_child(body)
			var shape := CylinderShape3D.new()
			shape.radius = 0.15
			shape.height = 1.55
			var cs := CollisionShape3D.new()
			cs.name = "Shape%d" % body.get_child_count()
			cs.shape = shape
			cs.position = f.xf.origin + Vector3(0.0, 0.775, 0.0)
			body.add_child(cs)


func build_detail(ctx: HouseContext, out: Node3D) -> void:
	var circuits: Array[LightCircuit] = circuits_of(ctx)
	if circuits.is_empty():
		return
	var rt := LightingRuntime.new()
	rt.name = "Runtime"
	out.add_child(rt)
	await rt.setup(ctx, circuits)
