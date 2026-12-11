extends TestCase
## Génère 30 maisons meublées (détail compris) : temps par maison (selon le nombre de niveaux),
## aucun meuble solide devant une porte (sur chaque niveau), cage d'escalier vide, meubles au bon
## niveau, zone intérieure sur tous les niveaux, contains_point et entrée valides.


func run(tree: SceneTree) -> void:
	var house := ProceduralHouse.new()
	tree.root.add_child(house)
	var total_ms: float = 0.0
	var by_levels: Dictionary = {}
	for s: int in 30:
		var house_seed: int = 1000 + s * 37
		var t0: int = Time.get_ticks_usec()
		house.regenerate(house_seed)
		var ms: float = (Time.get_ticks_usec() - t0) / 1000.0
		total_ms += ms
		var plan: HousePlan = house.plan
		var n: int = plan.levels.size()
		var acc: Vector2 = by_levels.get(n, Vector2.ZERO)
		by_levels[n] = acc + Vector2(ms, 1.0)
		check(plan.reachable().size() == plan.room_count(), "graine %d : pièces inaccessibles" % house_seed)
		var solids: int = 0
		for prop: HouseProp in house.ctx.props:
			if not prop.solid:
				continue
			solids += 1
			var foot: Rect2 = prop.foot
			var level: int = prop.level
			var fp: FloorPlan = plan.levels[level]
			for o: HousePlan.Opening in fp.openings:
				if not o.is_door():
					continue
				var z: Rect2
				if o.along_x:
					z = Rect2(o.u0(), o.line - 0.6, o.width, 1.2)
				else:
					z = Rect2(o.line - 0.6, o.u0(), 1.2, o.width)
				check(not z.grow(-0.02).intersects(foot), "graine %d : meuble %s devant une porte (%.2f, %.2f, niveau %d)" % [house_seed, prop.model, o.center, o.line, level])
			# Intérieur de la cage (le rectangle de la pièce comprend la moitié des cloisons).
			check(not plan.cage.has_area() or not plan.cage.grow(-HousePlan.INT_T).intersects(foot), "graine %d : meuble %s dans la cage d'escalier" % [house_seed, prop.model])
			# Meuble au niveau de sa pièce : posé sur son plancher ou sur un autre meuble.
			check(prop.box.position.y >= fp.floor_y - 0.02 and prop.box.position.y < fp.ceiling_y(), "graine %d : meuble %s hors de son niveau" % [house_seed, prop.model])
		# Zone intérieure : une boîte par pièce de chaque niveau.
		var zone: Area3D = house.find_child("IndoorZone", true, false) as Area3D
		check(zone != null and zone.get_child_count() == plan.room_count(), "graine %d : zone intérieure incomplète" % house_seed)
		# Entrée devant la porte (et le perron), hors de la maison ; le centre est dedans.
		var entrance: Vector3 = house.get_entrance_transform().origin
		check(not house.contains_point(entrance), "graine %d : point d'entrée dans la maison" % house_seed)
		check(house.contains_point(house.to_global(Vector3(plan.ground().rooms[0].rect.get_center().x, 0.0, plan.ground().rooms[0].rect.get_center().y))), "graine %d : contains_point" % house_seed)
		print("%s | %s | %.1f ms, meubles solides %d" % [plan.describe(), house.ctx.history.describe(), ms, solids])
	var parts: PackedStringArray = []
	for n: int in [1, 2, 3, 4]:
		if by_levels.has(n):
			var v: Vector2 = by_levels[n]
			parts.append("%d niveau(x) : %.1f ms (%d)" % [n, v.x / v.y, int(v.y)])
	print("moyenne %.1f ms par maison ; %s" % [total_ms / 30.0, ", ".join(parts)])
	house.queue_free()
	await tree.process_frame
