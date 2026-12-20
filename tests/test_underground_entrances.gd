extends TestCase
## Entrées de mine (UndergroundEntranceTypes) : registre, galeries en paroi (une seule case à
## ciel ouvert, plate, sol au-dessus de l'eau, parvis au niveau du sol), puits (orifice percé dans
## le terrain, échelle du sol à la margelle, montée d'un corps de joueur jusqu'à la sortie), et
## masque de l'eau au-dessus des galeries.

const SEEDS: Array[int] = [1, 42]
const UNDERGROUND_STEP := preload("res://procgen/underground/underground_step.gd")


func run(tree: SceneTree) -> void:
	_check_registry()
	var kinds: Dictionary[int, int] = {}
	for s: int in SEEDS:
		var root := Node3D.new()
		tree.root.add_child(root)
		var ctx := GenContext.new(s)
		for script: Script in GenPipeline.STEPS:
			var step: GenStep = script.new()
			var out := Node3D.new()
			out.name = step.id().to_pascal_case()
			root.add_child(out)
			await step.run(ctx, out)
			if script == UNDERGROUND_STEP:
				break
		await physics_frames(tree, 3)
		for n: UndergroundNetwork in ctx.underground:
			var walk: bool = not n.links.is_empty()
			for e: UndergroundNetwork.Entrance in n.entrances:
				kinds[e.kind] = kinds.get(e.kind, 0) + 1
				if e.kind == UndergroundEntranceType.Kind.SHAFT:
					await _check_shaft(tree, ctx, root, n, e, s)
				else:
					walk = true
					_check_portal(ctx, n, e, s)
			check(walk, "graine %d réseau %d : aucune entrée praticable à pied (galerie ou cave)" % [s, n.id])
		_check_water_mask(ctx, s)
		root.queue_free()
		await tree.process_frame
	print("entrées : %s (0 = galerie en paroi, 1 = puits)" % kinds)
	check(kinds.get(UndergroundEntranceType.Kind.SHAFT, 0) > 0, "aucun puits sur les graines testées")
	check(kinds.get(UndergroundEntranceType.Kind.PORTAL, 0) > 0, "aucune galerie en paroi sur les graines testées")


func _check_registry() -> void:
	var ids: Dictionary[StringName, bool] = {}
	for t: UndergroundEntranceType in UndergroundEntranceTypes.LIST:
		check(not ids.has(t.id), "entrée %s en double" % t.id)
		ids[t.id] = true
		check(t.weight > 0.0, "entrée %s : poids nul" % t.id)
	check(not UndergroundEntranceTypes.of_kind(UndergroundEntranceType.Kind.PORTAL).is_empty(), "aucune galerie en paroi au registre")
	check(not UndergroundEntranceTypes.of_kind(UndergroundEntranceType.Kind.SHAFT).is_empty(), "aucun puits au registre")


## Galerie en paroi : une seule case à ciel ouvert (plate), sol au-dessus de l'eau, parvis au
## niveau du sol devant la bouche.
func _check_portal(ctx: GenContext, n: UndergroundNetwork, e: UndergroundNetwork.Entrance, s: int) -> void:
	var tag: String = "graine %d réseau %d entrée %s" % [s, n.id, e.cell]
	var c: UndergroundNetwork.Cell = n.get_cell(e.cell)
	check(c.role == UndergroundNetwork.Role.TRENCH and is_zero_approx(c.rise), "%s : la bouche n'est pas une case plate à ciel ouvert" % tag)
	var nb: UndergroundNetwork.Cell = n.get_cell(e.cell - UndergroundNetwork.DIRS[e.side])
	check(nb != null and nb.role != UndergroundNetwork.Role.TRENCH, "%s : tranchée de plus d'une case" % tag)
	var y0: float = n.level_y(c.level)
	check(y0 >= ctx.water_level + UNDERGROUND_STEP.TUNING.entrance_above_water - 0.01, "%s : sol sous le niveau de l'eau" % tag)
	check(absf(e.outside.y - y0) < 0.35, "%s : parvis à %.2f m du sol de la galerie" % [tag, e.outside.y - y0])


## Puits : terrain percé, échelle du sol à la margelle, un corps monte et sort du trou.
func _check_shaft(tree: SceneTree, ctx: GenContext, root: Node3D, n: UndergroundNetwork, e: UndergroundNetwork.Entrance, s: int) -> void:
	var tag: String = "graine %d réseau %d puits %s" % [s, n.id, e.cell]
	var c: UndergroundNetwork.Cell = n.get_cell(e.cell)
	var center: Vector2 = n.to_world(n.cell_center(e.cell))
	check(c.shaft > 0.0 and c.open_count() == 1, "%s : pas un pied de puits en cul-de-sac" % tag)
	check(ctx.ground_holes.has_point(center), "%s : terrain non percé au-dessus" % tag)
	var ladder: Node3D = PlayerLadder.find(tree, Vector3(center.x, e.inside.y + 0.5, center.y) + _toward_ladder(n, c))
	check(ladder != null, "%s : pas d'échelle" % tag)
	if ladder == null:
		return
	var top: Vector3 = ladder.get_meta(&"ladder_top")
	var bottom: Vector3 = ladder.get_meta(&"ladder_bottom")
	check(absf(bottom.y - e.inside.y) < 0.4, "%s : pied de l'échelle à %.2f m du sol" % [tag, bottom.y - e.inside.y])
	check(top.y >= c.ground_top, "%s : échelle sous la margelle" % tag)
	# Montée : corps de joueur au pied, avancer en continu.
	var body := CharacterBody3D.new()
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.75
	cs.shape = cap
	cs.position = Vector3.UP * 0.875
	body.add_child(cs)
	root.add_child(body)
	body.global_position = bottom + Vector3.UP * 0.05
	var climber := PlayerLadder.new()
	var peak: float = -INF
	var out_h: float = 0.0
	for _i: int in 600:
		if not climber.climb(body, Vector2(0.0, -1.0)):
			body.velocity.y -= 9.8 / 60.0
		body.move_and_slide()
		peak = maxf(peak, body.global_position.y)
		out_h = Vector2(body.global_position.x - center.x, body.global_position.z - center.y).length()
		if out_h > c.shaft + 0.5 and body.global_position.y > c.ground_top - 0.4:
			break
		await tree.physics_frame
	check(peak > c.ground_top - 0.2, "%s : la montée s'arrête à %.2f m sous la margelle" % [tag, c.ground_top - peak])
	check(out_h > c.shaft + 0.4, "%s : le grimpeur ne sort pas du trou (%.2f m de l'axe)" % [tag, out_h])
	body.queue_free()


## Décalage (monde) du centre du puits vers l'échelle.
func _toward_ladder(n: UndergroundNetwork, c: UndergroundNetwork.Cell) -> Vector3:
	var back := Vector2.ZERO
	for side: int in 4:
		if c.mask & (1 << side):
			back = -Vector2(UndergroundNetwork.DIRS[side])
	var w: Vector2 = n.to_world(n.cell_center(c.at) + back * (c.shaft - 0.45)) - n.to_world(n.cell_center(c.at))
	return Vector3(w.x, 0.0, w.y)


## L'eau est masquée au-dessus des galeries sous un terrain sec, pas ailleurs.
func _check_water_mask(ctx: GenContext, s: int) -> void:
	var img: Image = UndergroundWaterMask.build(ctx, ctx.underground).get_image()
	var half: float = ctx.map_size * 0.5
	var masked: int = 0
	var wrong: int = 0
	for n: UndergroundNetwork in ctx.underground:
		for at: Vector2i in n.cells:
			var w: Vector2 = n.to_world(n.cell_center(at))
			var px := Vector2i(clampi(floori((w.x + half) / UndergroundWaterMask.TEXEL), 0, img.get_width() - 1), clampi(floori((w.y + half) / UndergroundWaterMask.TEXEL), 0, img.get_height() - 1))
			var dark: bool = img.get_pixelv(px).r < 0.5
			if ctx.height.sample(w) > ctx.water_level + 0.5:
				masked += 1 if dark else 0
				wrong += 0 if dark else 1
	check(masked > 0 and wrong == 0, "graine %d : masque de l'eau incomplet (%d cases non masquées)" % [s, wrong])
	var corner: Color = img.get_pixel(0, 0)
	check(corner.r > 0.5, "graine %d : eau masquée loin des souterrains" % s)
