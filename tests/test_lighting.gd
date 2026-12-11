extends TestCase
## Éclairage des maisons (feature lighting) :
## - registre : archétypes lisibles (luminaires, comportements, interrupteurs), modèles connus ;
## - déterminisme du tirage (circuits, luminaires, interrupteurs, comportements) ;
## - tout est éteint au départ ;
## - chaque circuit posé a un interrupteur accessible (rayon d'interaction depuis la pièce), près
##   d'une ouverture de la pièce, à 1,1 m ;
## - manœuvre par interaction simulée (Interactable.interact, puis vrai InteractionRay + action) :
##   lumière et émission synchronisées, invite mise à jour ; circuit mort, ampoule qui claque,
##   néon qui hésite ;
## - tirage selon l'état de la maison ; budget global de lumières et d'ombres respecté.

const SEEDS: Array[int] = [3, 42, 1074, 1222, 77]
const LightingFeatureScript := preload("res://procgen/house/features/lighting/lighting_feature.gd")


func run(tree: SceneTree) -> void:
	_check_registry()
	_check_health()
	for s: int in SEEDS:
		await _check_house(tree, s)
	await _check_toggle(tree, 42)
	await _check_budget(tree)


func _check_registry() -> void:
	var ids: Dictionary = {}
	for fx: LightFixture in LightingRegistry.fixtures():
		check(fx != null and fx.id != &"" and not ids.has(fx.id), "luminaire invalide ou en double")
		if fx == null:
			continue
		ids[fx.id] = true
		if fx.model.begins_with("proc:"):
			check(LightingModels.PROCEDURAL.has(StringName(fx.model.substr(5))), "%s : modèle procédural inconnu %s" % [fx.id, fx.model])
			check(not LightingModels.procedural(StringName(fx.model.substr(5)), 0.3).is_empty(), "%s : modèle procédural vide" % fx.id)
		else:
			check(not LightingModels.catalog_parts(StringName(fx.model)).is_empty(), "%s : modèle du catalogue introuvable %s" % [fx.id, fx.model])
		if fx.bulb_model != "":
			check(not LightingModels.catalog_parts(StringName(fx.bulb_model)).is_empty(), "%s : ampoule introuvable" % fx.id)
	var behaviours: Array[LightBehaviour] = LightingRegistry.behaviours()
	check(behaviours.size() == LightingRegistry.BEHAVIOURS.size() and behaviours.size() >= 10, "comportements illisibles")
	for b: LightBehaviour in behaviours:
		check(b != null and b.id != &"", "comportement invalide")
	for sw: LightSwitchStyle in LightingRegistry.switches():
		check(sw != null and sw.id != &"" and not LightingModels.switch_static(sw).is_empty() and not LightingModels.switch_lever(sw).is_empty(), "style d'interrupteur invalide")
	for st: HouseStyle in HouseArchetypes.styles():
		var ok: bool = false
		for sw: LightSwitchStyle in LightingRegistry.switches():
			ok = ok or sw.accepts(st.era, st.id)
		check(ok, "aucun interrupteur pour le style %s" % st.id)


## Une maison ruinée tire plus de pannes et moins de circuits parfaits qu'une maison saine.
func _check_health() -> void:
	var perfect: LightBehaviour = LightingRegistry.behaviour(&"perfect")
	var dead: LightBehaviour = LightingRegistry.behaviour(&"dead")
	var neon: LightBehaviour = LightingRegistry.behaviour(&"neon_strikes")
	check(perfect != null and dead != null and neon != null, "comportements de base absents")
	if perfect == null or dead == null or neon == null:
		return
	var share: Callable = func(b: LightBehaviour, h: float, kind: StringName) -> float:
		var total: float = 0.0
		for x: LightBehaviour in LightingRegistry.behaviours():
			total += x.weight_for(h, kind)
		return b.weight_for(h, kind) / total
	check(float(share.call(perfect, 1.0, &"bulb")) > float(share.call(perfect, 0.0, &"bulb")) * 2.0, "santé : pas plus de circuits parfaits dans une maison saine")
	check(float(share.call(dead, 0.0, &"bulb")) > float(share.call(dead, 1.0, &"bulb")) * 2.0, "santé : pas plus de circuits morts dans une maison ruinée")
	check(neon.weight_for(1.0, &"bulb") == 0.0 and neon.weight_for(1.0, &"tube") > 0.0, "néon tiré pour une ampoule")
	# Tirage réel : sur beaucoup de circuits, une santé basse donne moins de circuits parfaits.
	var rng := RandomNumberGenerator.new()
	var counts: Array[int] = [0, 0]
	for k: int in 2:
		rng.seed = 7
		var h: float = 1.0 if k == 0 else 0.05
		for i: int in 400:
			var b: Archetype = Archetype.pick(rng, LightingRegistry.behaviours(), func(a: Archetype) -> float: return (a as LightBehaviour).weight_for(h, &"bulb"))
			counts[k] += 1 if b == perfect else 0
	check(counts[0] > counts[1] * 2, "tirage : %d parfaits (sain) contre %d (ruiné)" % counts)


func _check_house(tree: SceneTree, s: int) -> void:
	var sigs: PackedStringArray = []
	for k: int in 2:
		var house := ProceduralHouse.new()
		house.house_seed = s
		tree.root.add_child(house)
		var circuits: Array[LightCircuit] = LightingFeatureScript.circuits_of(house.ctx)
		var parts: PackedStringArray = []
		for c: LightCircuit in circuits:
			parts.append(c.describe())
		sigs.append("\n".join(parts))
		if k == 0:
			var summary: PackedStringArray = []
			for c: LightCircuit in circuits:
				summary.append("%s/%s%s" % [c.fixtures[0].arch.id, c.behaviour.id, "" if c.fixtures[0].placed else "(non posée)"])
			print("graine %d (%s, santé %.2f, %.1f ms plan, %.1f ms détail) : %s" % [s, house.ctx.style.id, LightingPlanner.house_health(house.ctx),
					float(house.ctx.timings.get("lighting/plan", 0.0)), float(house.ctx.timings.get("lighting/detail", 0.0)), ", ".join(summary)])
			await physics_frames(tree, 3)
			_check_circuits(house, circuits, s)
		house.queue_free()
		await tree.process_frame
	check(sigs[0] == sigs[1], "graine %d : éclairage non déterministe" % s)
	check(sigs[0] != "", "graine %d : aucun circuit" % s)


func _check_circuits(house: ProceduralHouse, circuits: Array[LightCircuit], s: int) -> void:
	var ctx: HouseContext = house.ctx
	var rt: LightingRuntime = house.find_child("Runtime", true, false) as LightingRuntime
	check(rt != null, "graine %d : pas de runtime d'éclairage" % s)
	if rt == null:
		return
	for l: Node in rt.find_children("*", "OmniLight3D", true, false):
		check(not (l as OmniLight3D).visible, "graine %d : lumière allumée au départ" % s)
	var space: PhysicsDirectSpaceState3D = house.get_world_3d().direct_space_state
	var lit_rooms: Dictionary = {}
	var main_rooms: Dictionary = {}
	for c: LightCircuit in circuits:
		check(not c.on and c.level_now == 0.0, "graine %d : circuit %d allumé au départ" % [s, c.id])
		var placed: bool = false
		for f: LightCircuit.Fixture in c.fixtures:
			placed = placed or f.placed
		if not placed:
			continue
		lit_rooms[Vector2i(c.level, c.room)] = true
		if c.role == &"main":
			main_rooms[Vector2i(c.level, c.room)] = true
		var rig: LightingRuntime.Rig = rt.rig_of(c.id)
		check(rig != null and rig.interactable != null, "graine %d : circuit %d sans interrupteur" % [s, c.id])
		if rig == null or rig.interactable == null:
			continue
		var body: StaticBody3D = rig.interactable.get_parent() as StaticBody3D
		var target: Vector3 = house.to_global(body.position)
		var from: Vector3
		if c.wall_switch != null:
			var sw: LightCircuit.Switch = c.wall_switch
			var fp: FloorPlan = ctx.plan.levels[c.level]
			check(absf(sw.xf.origin.y - fp.floor_y - LightingPlanner.SWITCH_Y) < 0.01, "graine %d : interrupteur %d pas à 1,1 m" % [s, c.id])
			var room: HousePlan.Room = fp.rooms[c.room]
			var p := Vector2(sw.xf.origin.x, sw.xf.origin.z) + Vector2(sw.xf.basis.z.x, sw.xf.basis.z.z) * 0.1
			check(room.rect.has_point(p) and fp.room_at(p) == c.room, "graine %d : interrupteur %d hors de sa pièce" % [s, c.id])
			var o: HousePlan.Opening = sw.opening
			check(o != null and (o.room_a == c.room or o.room_b == c.room), "graine %d : interrupteur %d loin de toute porte de la pièce" % [s, c.id])
			if o != null:
				var u: float = sw.xf.origin.x if o.along_x else sw.xf.origin.z
				check(absf(u - o.center) < o.width * 0.5 + 0.4, "graine %d : interrupteur %d trop loin de la porte" % [s, c.id])
			from = house.to_global(sw.xf.origin + sw.xf.basis.z * 0.32 + Vector3.UP * 0.25)
		else:
			var center: Vector2 = ctx.plan.levels[c.level].rooms[c.room].rect.get_center()
			var d := Vector3(center.x - body.position.x, 0.0, center.y - body.position.z)
			d = d.normalized() if d.length() > 0.01 else Vector3.BACK
			from = house.to_global(body.position + d * 0.55 + Vector3.UP * 0.2)
		var q := PhysicsRayQueryParameters3D.create(from, target, 1 | Interactable.LAYER)
		var hit: Dictionary = space.intersect_ray(q)
		check(not hit.is_empty() and Interactable.of(hit["collider"]) == rig.interactable, "graine %d : interrupteur du circuit %d (%s) inaccessible (touché %s)" % [s, c.id, c.fixtures[0].arch.id, (hit["collider"] as Node).name if not hit.is_empty() else "rien"])
	# Chaque pièce éclairée par un circuit principal a son interrupteur ; la plupart des pièces
	# sont éclairées.
	var rooms: int = 0
	for fp: FloorPlan in ctx.plan.levels:
		rooms += fp.rooms.size()
	check(main_rooms.size() >= int(rooms * 0.7), "graine %d : %d pièces éclairées sur %d" % [s, main_rooms.size(), rooms])


func _check_toggle(tree: SceneTree, s: int) -> void:
	var house := ProceduralHouse.new()
	house.house_seed = s
	tree.root.add_child(house)
	await physics_frames(tree, 2)
	var rt: LightingRuntime = house.find_child("Runtime", true, false) as LightingRuntime
	var rig: LightingRuntime.Rig = null
	for r: LightingRuntime.Rig in rt.rigs:
		if r.circuit.wall_switch != null and not r.glow.is_empty():
			rig = r
			break
	check(rig != null, "pas de circuit à interrupteur mural")
	if rig == null:
		house.queue_free()
		return
	var c: LightCircuit = rig.circuit
	var user := Node3D.new()
	tree.root.add_child(user)
	# Parfait : allumé, lumière et émission synchronisées.
	c.behaviour = LightingRegistry.behaviour(&"perfect")
	rig.interactable.interact(user)
	await physics_frames(tree, 4)
	check(c.on and rig.lights[0].visible and rig.lights[0].light_energy > 0.1, "allumage : lumière éteinte")
	check(rig.glow[0].emission_energy_multiplier > 0.1, "allumage : ampoule sans émission")
	check(rig.interactable.prompt == "Éteindre", "invite non mise à jour : %s" % rig.interactable.prompt)
	check(rig.click != null and rig.click.playing, "pas de clic à l'interrupteur")
	rig.interactable.interact(user)
	await physics_frames(tree, 2)
	check(not c.on and not rig.lights[0].visible and rig.glow[0].emission_energy_multiplier == 0.0, "extinction : lumière ou émission restée")
	# Mort : clic, pas de lumière.
	c.behaviour = LightingRegistry.behaviour(&"dead")
	rig.interactable.interact(user)
	await physics_frames(tree, 30)
	check(c.on and not rig.lights[0].visible, "circuit mort allumé")
	rig.interactable.interact(user)
	# Claquement : l'ampoule grille et reste grillée.
	c.behaviour = LightingRegistry.behaviour(&"burnout")
	rig.interactable.interact(user)
	var popped: bool = await wait_frames_until(tree, func() -> bool: return c.broken, 1200)
	check(popped and not rig.lights[0].visible and rig.sfx != null, "l'ampoule n'a pas claqué")
	rig.interactable.interact(user)
	c.behaviour = LightingRegistry.behaviour(&"perfect")
	rig.interactable.interact(user)
	await physics_frames(tree, 4)
	check(not rig.lights[0].visible, "ampoule grillée rallumée")
	rig.interactable.interact(user)
	c.broken = false
	# Néon qui hésite : éclairs et tintements avant de se stabiliser.
	c.behaviour = LightingRegistry.behaviour(&"neon_strikes")
	rig.interactable.interact(user)
	var stable: bool = await wait_frames_until(tree, func() -> bool: return c.t > c.program_end + 0.1, 2000)
	check(stable and rig.lights[0].visible and c.cue_names.has(&"tink"), "néon : pas d'amorçage")
	rig.interactable.interact(user)
	# S'éteint tout seul.
	c.behaviour = LightingRegistry.behaviour(&"auto_off")
	rig.interactable.interact(user)
	var off: bool = await wait_frames_until(tree, func() -> bool: return c.dark, 120 * 45)
	check(off and c.on and not rig.lights[0].visible, "extinction spontanée absente")
	rig.interactable.interact(user)
	c.behaviour = LightingRegistry.behaviour(&"perfect")

	# Vrai rayon d'interaction : un joueur devant l'interrupteur appuie sur « interact ».
	var sw: LightCircuit.Switch = c.wall_switch
	var body := CharacterBody3D.new()
	body.collision_layer = 0
	tree.root.add_child(body)
	var cam := Camera3D.new()
	body.add_child(cam)
	var ray := InteractionRay.new()
	cam.add_child(ray)
	var target: Vector3 = house.to_global(sw.xf.origin)
	cam.global_position = house.to_global(sw.xf.origin + sw.xf.basis.z * 0.9 + Vector3.UP * 0.4)
	cam.look_at(target)
	await physics_frames(tree, 3)
	check(ray.target == rig.interactable, "interrupteur non visé par le rayon du joueur")
	Input.action_press(&"interact")
	await physics_frames(tree, 2)
	Input.action_release(&"interact")
	await physics_frames(tree, 4)
	check(c.on and rig.lights[0].visible, "interaction par le rayon : lumière éteinte")
	# Détail déchargé puis rechargé : l'état est conservé.
	house.unload_detail()
	await house.load_detail()
	var rt2: LightingRuntime = house.find_child("Runtime", true, false) as LightingRuntime
	var rig2: LightingRuntime.Rig = rt2.rig_of(c.id) if rt2 != null else null
	await physics_frames(tree, 3)
	check(rig2 != null and rig2.lights[0].visible and rig2.interactable.prompt == "Éteindre", "état perdu au rechargement du détail")
	body.queue_free()
	user.queue_free()
	house.queue_free()
	await tree.process_frame


## Toutes les lumières de trois maisons allumées : budget global et par maison respectés.
func _check_budget(tree: SceneTree) -> void:
	var scene := Node3D.new()
	tree.root.add_child(scene)
	var cam := Camera3D.new()
	scene.add_child(cam)
	cam.current = true
	var houses: Array[ProceduralHouse] = []
	for i: int in 3:
		var h := ProceduralHouse.new()
		h.house_seed = 500 + i
		h.position = Vector3(i * 22.0, 0.0, 0.0)
		scene.add_child(h)
		houses.append(h)
	cam.global_position = Vector3(0.0, 1.6, 0.0)
	var wanted: int = 0
	for h: ProceduralHouse in houses:
		var rt: LightingRuntime = h.find_child("Runtime", true, false) as LightingRuntime
		for rig: LightingRuntime.Rig in rt.rigs:
			rig.circuit.behaviour = LightingRegistry.behaviour(&"perfect")
			rig.circuit.broken = false
			rt.toggle(rig)
			wanted += rig.lights.size()
	await physics_frames(tree, 30)
	var visible: int = 0
	var shadows: int = 0
	for h: ProceduralHouse in houses:
		var hs: int = 0
		for n: Node in h.find_children("*", "OmniLight3D", true, false):
			var l: OmniLight3D = n
			if l.visible:
				visible += 1
				if l.shadow_enabled:
					shadows += 1
					hs += 1
				check(l.global_position.distance_to(cam.global_position) <= LightingBudget.ACTIVE_DISTANCE, "lumière active hors distance")
		check(hs <= LightingBudget.SHADOWS_PER_HOUSE, "budget d'ombres par maison dépassé : %d" % hs)
	print("budget : %d sources voulues, %d actives, %d ombrées" % [wanted, visible, shadows])
	check(visible <= LightingBudget.MAX_ACTIVE, "trop de lumières actives : %d" % visible)
	check(shadows <= LightingBudget.MAX_SHADOWS, "trop d'ombres : %d" % shadows)
	check(visible > 0 and (wanted <= LightingBudget.MAX_ACTIVE or visible >= mini(LightingBudget.MAX_ACTIVE, 4)), "budget : aucune lumière active (%d voulues)" % wanted)
	scene.queue_free()
	await tree.process_frame


static func wait_frames_until(tree: SceneTree, condition: Callable, frames: int) -> bool:
	for i: int in frames:
		if condition.call():
			return true
		await tree.process_frame
	return condition.call()
