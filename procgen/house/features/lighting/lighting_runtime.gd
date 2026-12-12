class_name LightingRuntime
extends Node3D
## Éclairage chargé d'une maison (détail streamé, créé par la feature lighting) : modèles des
## luminaires et des interrupteurs, sources OmniLight3D, corps d'interaction (Interactable), sons
## 3D posés sur les luminaires. Fait vivre les circuits (LightCircuit + LightBehaviour) image par
## image tant qu'un circuit est allumé, et se soumet au budget global (LightingBudget).
## L'état des circuits vit dans les LightCircuit (contexte de la maison) : au rechargement du
## détail, on retrouve les lumières comme on les a laissées.

## Distances de visibilité (m) : luminaires, organes d'interrupteur.
const FIXTURES_VISIBLE := 35.0
const LEVER_VISIBLE := 14.0
## Fondu des sources et de leurs ombres (m).
const FADE_BEGIN := 28.0
const FADE_LENGTH := 10.0
const SHADOW_FADE := 14.0
## Source sans ombre : portée limitée à sa pièce (distance au coin le plus loin + marge), sinon
## elle éclaire les pièces voisines et le dehors à travers les murs.
const UNSHADOWED_MARGIN := 0.4
## Diffusion dans le brouillard volumétrique (légère).
const VOLUMETRIC := 0.35
## Volume des indices sonores (dB).
const CUE_DB: Dictionary = {&"pop": 2.0, &"tink": -10.0, &"crackle": -8.0, &"flick": -16.0}

static var _lever_meshes: Dictionary = {}


## Un circuit chargé : ses nœuds et son état de budget.
class Rig:
	var circuit: LightCircuit
	var lights: Array[OmniLight3D] = []
	var base_energy := PackedFloat32Array()
	var base_color: Array[Color] = []
	var priority := PackedFloat32Array()
	var allowed: Array[bool] = []
	var shadow: Array[bool] = []
	## Portée pleine (avec ombre) et portée bornée à la pièce (sans ombre).
	var range_full := PackedFloat32Array()
	var range_room := PackedFloat32Array()
	var glow: Array[BaseMaterial3D] = []
	var glow_k := PackedFloat32Array()
	var incandescent: bool = true
	var buzzes: float = 0.0
	var lever: Node3D
	var interactable: Interactable
	var sound_pos := Vector3.ZERO
	var click_pos := Vector3.ZERO
	var click_sound: StringName = &"click_toggle"
	var sfx: AudioStreamPlayer3D
	var click: AudioStreamPlayer3D
	var hum: AudioStreamPlayer3D

	func wants_light() -> bool:
		return circuit.on and not circuit.no_light and not circuit.dark

	func reset_budget() -> void:
		for i: int in allowed.size():
			allowed[i] = false
			shadow[i] = false


var rigs: Array[Rig] = []
var _bus: StringName = &"SFXIndoor"


func _enter_tree() -> void:
	LightingBudget.register(self)


func _exit_tree() -> void:
	LightingBudget.unregister(self)


## Crée les nœuds des circuits (repère de la maison). Rend la main par ctx.step().
func setup(ctx: HouseContext, circuits: Array[LightCircuit]) -> void:
	if AudioServer.get_bus_index(_bus) < 0:
		_bus = &"Master"
	var merge := LightingModels.Merge.new()
	for c: LightCircuit in circuits:
		var rig := Rig.new()
		rig.circuit = c
		var glow_map: Dictionary = {}
		var first: bool = true
		for fi: int in c.fixtures.size():
			var f: LightCircuit.Fixture = c.fixtures[fi]
			if not f.placed:
				continue
			_build_fixture(ctx, c, rig, glow_map, merge, f, fi)
			if first:
				first = false
				rig.sound_pos = f.light_pos
				rig.click_pos = f.light_pos
				if c.owns_switch():
					_build_own_switch(c, rig, f)
		if first:
			continue
		if c.wall_switch != null:
			_build_wall_switch(c, rig, merge)
		rigs.append(rig)
		await ctx.step()
	if not merge.is_empty():
		var mi := MeshInstance3D.new()
		mi.name = "Fixtures"
		mi.mesh = merge.commit()
		# Abat-jour, coupelles, cages : autour de la source, ils projetteraient d'immenses ombres
		# sur les murs dès qu'elle porte une ombre.
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_range(mi, FIXTURES_VISIBLE)
		add_child(mi)
	var any_on: bool = false
	for rig: Rig in rigs:
		_set_lever(rig)
		_apply(rig, rig.circuit.level_now)
		any_on = any_on or rig.circuit.on
	set_process(any_on)
	if any_on:
		LightingBudget.update(self)


func _build_fixture(ctx: HouseContext, c: LightCircuit, rig: Rig, glow_map: Dictionary, merge: LightingModels.Merge, f: LightCircuit.Fixture, fi: int) -> void:
	var fx: LightFixture = f.arch
	if fx.model.begins_with("proc:"):
		for piece: LightingModels.Piece in LightingModels.procedural(StringName(fx.model.substr(5)), f.drop):
			var xf: Transform3D = f.xf * piece.xf
			if piece.glow > 0.0:
				merge.add(piece.mesh, xf, _glow(rig, glow_map, piece.mesh.surface_get_material(0), piece.glow))
			else:
				merge.add(piece.mesh, xf)
	else:
		_catalog_model(rig, glow_map, StringName(fx.model), f.xf, "Model%d_%d" % [c.id, fi])
	if fx.bulb_model != "":
		var y: float = -0.024 - f.drop - 0.056 if fx.model.begins_with("proc:") else -LightingModels.catalog_size(StringName(fx.model)).y
		var bxf: Transform3D = f.xf * Transform3D(Basis(Vector3.RIGHT, PI), Vector3(0.0, y, 0.0))
		_catalog_model(rig, glow_map, StringName(fx.bulb_model), bxf, "Bulb%d_%d" % [c.id, fi])
	var l := OmniLight3D.new()
	l.name = "Light%d_%d" % [c.id, fi]
	l.position = f.light_pos
	l.omni_range = fx.light_range
	l.omni_attenuation = fx.attenuation
	l.light_color = f.color
	l.light_energy = 0.0
	l.light_volumetric_fog_energy = VOLUMETRIC * (1.4 if fx.kind == &"chandelier" else 1.0)
	l.light_specular = 0.6
	l.shadow_enabled = false
	l.shadow_blur = 1.2
	# Biais modérés : la structure projette ses deux faces (HouseMeshBatch), un gros biais
	# décollerait l'ombre du pied des murs et laisserait filer la lumière dessous.
	l.shadow_bias = 0.08
	l.shadow_normal_bias = 0.6
	l.distance_fade_enabled = true
	l.distance_fade_begin = FADE_BEGIN
	l.distance_fade_length = FADE_LENGTH
	l.distance_fade_shadow = SHADOW_FADE
	l.visible = false
	add_child(l)
	rig.lights.append(l)
	rig.base_energy.append(f.energy)
	rig.base_color.append(f.color)
	rig.priority.append(fx.shadow_priority)
	rig.range_full.append(fx.light_range)
	rig.range_room.append(minf(fx.light_range, _room_reach(ctx, c, f.light_pos) + UNSHADOWED_MARGIN))
	rig.allowed.append(false)
	rig.shadow.append(false)
	rig.incandescent = fx.incandescent
	rig.buzzes = maxf(rig.buzzes, 0.18 if fx.kind == &"tube" else 0.0)


## Distance de la source au coin le plus éloigné de sa pièce (plancher ou plafond).
static func _room_reach(ctx: HouseContext, c: LightCircuit, p: Vector3) -> float:
	if c.level < 0 or c.level >= ctx.plan.levels.size():
		return INF
	var fp: FloorPlan = ctx.plan.levels[c.level]
	if c.room < 0 or c.room >= fp.rooms.size():
		return INF
	var r: Rect2 = fp.rooms[c.room].rect
	var dx: float = maxf(absf(p.x - r.position.x), absf(p.x - r.end.x))
	var dz: float = maxf(absf(p.z - r.position.y), absf(p.z - r.end.y))
	var dy: float = maxf(absf(p.y - fp.floor_y), absf(p.y - fp.ceiling_y()))
	return Vector3(dx, dy, dz).length()


## Modèle du catalogue : un MeshInstance3D par morceau (maillages partagés), surfaces lumineuses
## remplacées par les copies du circuit.
func _catalog_model(rig: Rig, glow_map: Dictionary, id: StringName, xf: Transform3D, node_name: String) -> void:
	var parts: Array[HouseMeshCache.Part] = LightingModels.catalog_parts(id)
	for k: int in parts.size():
		var p: HouseMeshCache.Part = parts[k]
		var mi := MeshInstance3D.new()
		mi.name = "%s_%d" % [node_name, k]
		mi.mesh = p.mesh
		mi.transform = xf * p.xf
		for s: int in p.mesh.get_surface_count():
			var m: Material = p.mesh.surface_get_material(s)
			var g: float = LightingModels.glow_factor(m)
			if g > 0.0:
				mi.set_surface_override_material(s, _glow(rig, glow_map, m, g))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_range(mi, FIXTURES_VISIBLE)
		add_child(mi)


func _glow(rig: Rig, glow_map: Dictionary, m: Material, k: float) -> Material:
	if m == null or not m is BaseMaterial3D:
		return m
	if not glow_map.has(m):
		var d: BaseMaterial3D = LightingModels.glow_copy(m)
		glow_map[m] = d
		rig.glow.append(d)
		rig.glow_k.append(k)
	return glow_map[m]


## Interrupteur porté par le luminaire (lampe, douille à tirette) : corps autour de la lampe.
func _build_own_switch(c: LightCircuit, rig: Rig, f: LightCircuit.Fixture) -> void:
	var size := Vector3(0.36, 0.5, 0.36)
	var center := Vector3(0.0, 0.25, 0.0)
	rig.click_sound = &"click_lamp"
	match f.arch.mount:
		LightFixture.Mount.FLOOR:
			size = Vector3(0.5, 1.7, 0.5)
			center = Vector3(0.0, 0.85, 0.0)
		LightFixture.Mount.CEILING:
			# Douille à tirette : la chaînette pend sous la douille.
			size = Vector3(0.22, 0.4, 0.22)
			center = Vector3(0.0, -0.3, 0.0)
			rig.click_sound = &"click_chain"
	var xf: Transform3D = f.xf * Transform3D(Basis.IDENTITY, center)
	rig.click_pos = xf.origin
	_make_body(c, rig, "Lamp%d" % c.id, xf, size)


func _build_wall_switch(c: LightCircuit, rig: Rig, merge: LightingModels.Merge) -> void:
	var sw: LightCircuit.Switch = c.wall_switch
	for piece: LightingModels.Piece in LightingModels.switch_static(sw.style):
		merge.add(piece.mesh, sw.xf * piece.xf)
	if not is_nan(sw.conduit_top):
		var length: float = sw.conduit_top - sw.xf.origin.y - 0.04
		if length > 0.05:
			var cp: LightingModels.Piece = LightingModels.conduit(sw.style, length)
			merge.add(cp.mesh, sw.xf * cp.xf)
	var lever := MeshInstance3D.new()
	lever.name = "Lever%d" % c.id
	lever.mesh = _lever_mesh(sw.style)
	_range(lever, LEVER_VISIBLE)
	add_child(lever)
	rig.lever = lever
	rig.click_sound = sw.style.click
	rig.click_pos = sw.xf.origin
	_make_body(c, rig, "Switch%d" % c.id, sw.xf * Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.03)), Vector3(0.13, 0.17, 0.07))


static func _lever_mesh(style: LightSwitchStyle) -> Mesh:
	if not _lever_meshes.has(style):
		var m := LightingModels.Merge.new()
		for piece: LightingModels.Piece in LightingModels.switch_lever(style):
			m.add(piece.mesh, piece.xf)
		_lever_meshes[style] = m.commit()
	return _lever_meshes[style]


func _make_body(c: LightCircuit, rig: Rig, node_name: String, xf: Transform3D, size: Vector3) -> void:
	var body := StaticBody3D.new()
	body.name = node_name
	body.collision_layer = Interactable.LAYER
	body.collision_mask = 0
	body.transform = xf
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var shape := BoxShape3D.new()
	shape.size = size
	cs.shape = shape
	body.add_child(cs)
	var it := Interactable.new()
	it.name = "Interactable"
	it.prompt = _prompt(c)
	it.gesture = &"switch"
	it.set_meta(&"light_circuit", c.id)  # Adresse réseau stable (ProceduralHouse.net_route_interact).
	body.add_child(it)
	it.interacted.connect(func(_by: Node3D) -> void: toggle(rig))
	rig.interactable = it
	add_child(body)


static func _prompt(c: LightCircuit) -> String:
	return "Éteindre" if c.on else "Allumer"


## Manœuvre l'interrupteur du circuit (appelé par l'Interactable).
func toggle(rig: Rig) -> void:
	var c: LightCircuit = rig.circuit
	c.toggle()
	_play(rig, &"click", rig.click_sound, rig.click_pos, -4.0)
	_set_lever(rig)
	if rig.interactable != null:
		rig.interactable.prompt = _prompt(c)
	LightingBudget.update(self)
	var lvl: float = c.advance(0.0)
	_apply(rig, lvl)
	_cues(rig)
	if c.on:
		set_process(true)


## Rig du circuit d'identifiant id (null si absent ou non chargé).
func rig_of(id: int) -> Rig:
	for r: Rig in rigs:
		if r.circuit.id == id:
			return r
	return null


func _process(delta: float) -> void:
	LightingBudget.tick(self, delta)
	var any: bool = false
	for rig: Rig in rigs:
		var c: LightCircuit = rig.circuit
		if not c.on:
			continue
		any = true
		_apply(rig, c.advance(delta))
		_cues(rig)
	if not any:
		set_process(false)


## Appelé par le budget après réévaluation.
func apply_budget() -> void:
	for rig: Rig in rigs:
		_apply(rig, rig.circuit.level_now)


func _apply(rig: Rig, level: float) -> void:
	var c: LightCircuit = rig.circuit
	var b: LightBehaviour = c.behaviour
	var lvl: float = maxf(level, 0.0)
	var lit: bool = lvl > 0.004
	var col := Color.WHITE
	for i: int in rig.lights.size():
		var l: OmniLight3D = rig.lights[i]
		col = rig.base_color[i] * b.tint
		if rig.incandescent:
			col = col.lerp(LightingModels.EMBER, pow(1.0 - clampf(lvl, 0.0, 1.0), 2.0) * 0.7)
		var vis: bool = lit and rig.allowed[i]
		l.visible = vis
		if vis:
			l.light_energy = rig.base_energy[i] * lvl * b.energy_scale
			l.light_color = col
			l.shadow_enabled = rig.shadow[i]
			l.omni_range = rig.range_full[i] if rig.shadow[i] else rig.range_room[i]
	for k: int in rig.glow.size():
		var m: BaseMaterial3D = rig.glow[k]
		m.emission_energy_multiplier = rig.glow_k[k] * lvl * b.energy_scale * LightingModels.GLOW_ENERGY
		if m.has_meta(&"flat_glow"):
			m.emission = col
	# Bourdonnement du secteur.
	var buzz: float = maxf(b.buzz, rig.buzzes) if lit else 0.0
	if buzz > 0.0:
		if rig.hum == null:
			rig.hum = _player("Hum%d" % c.id, rig.sound_pos)
			rig.hum.stream = LightingSounds.get_stream(&"hum")
		rig.hum.volume_db = linear_to_db(buzz) - 14.0
		if not rig.hum.playing:
			rig.hum.play()
	elif rig.hum != null and rig.hum.playing:
		rig.hum.stop()


func _cues(rig: Rig) -> void:
	var c: LightCircuit = rig.circuit
	for cue: StringName in c.pending_cues:
		_play(rig, &"sfx", cue, rig.sound_pos, float(CUE_DB.get(cue, -10.0)))
	c.pending_cues.clear()


func _set_lever(rig: Rig) -> void:
	if rig.lever != null:
		rig.lever.transform = rig.circuit.wall_switch.xf * LightingModels.lever_xf(rig.circuit.wall_switch.style, rig.circuit.on)


## Joue un son ponctuel sur le lecteur `slot` (créé à la demande) du circuit.
func _play(rig: Rig, slot: StringName, sound: StringName, pos: Vector3, db: float) -> void:
	var p: AudioStreamPlayer3D = rig.click if slot == &"click" else rig.sfx
	if p == null:
		p = _player("%s%d" % [String(slot).capitalize(), rig.circuit.id], pos)
		if slot == &"click":
			rig.click = p
		else:
			rig.sfx = p
	p.stream = LightingSounds.get_stream(sound)
	p.volume_db = db
	p.pitch_scale = rig.circuit.rng.randf_range(0.94, 1.06)
	p.play()


func _player(node_name: String, pos: Vector3) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.name = node_name
	p.position = pos
	p.bus = _bus
	p.unit_size = 2.5
	p.max_distance = 22.0
	p.attenuation_filter_cutoff_hz = 6000.0
	add_child(p)
	return p


static func _range(gi: GeometryInstance3D, visible_end: float) -> void:
	gi.visibility_range_end = visible_end
	gi.visibility_range_end_margin = 3.0
	gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
