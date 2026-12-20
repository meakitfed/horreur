class_name MineLightsRuntime
extends Node3D
## Éclairage allumable des mines, en jeu : construit les luminaires, les sources (OmniLight3D,
## éteintes au départ), les commandes (corps d'interaction + levier mobile) des circuits décidés
## par MineLightPlanner, puis anime les circuits allumés avec les comportements des maisons
## (LightCircuit / LightBehaviour : démarrage lent, scintillement, claquement…).
## Budget : seules les MAX_ACTIVE sources allumées les plus proches de la caméra (à moins de
## ACTIVE_DISTANCE) sont actives, et au plus MAX_SHADOWS portent une ombre (les plus proches).
## Réseau : la commande est adressée par ce nœud (chemin identique chez tous, le monde vient de
## la graine) et l'id du circuit, avec l'état voulu (net_set_circuit) : rejouée telle quelle chez
## tous les joueurs par NetInteract, sans bascule croisée si deux joueurs manœuvrent ensemble.

const MAX_ACTIVE := 10
const MAX_SHADOWS := 3
const ACTIVE_DISTANCE := 38.0
const SHADOW_DISTANCE := 16.0
const INTERVAL := 0.2
const FIXTURES_VISIBLE := 45.0
const FADE_BEGIN := 26.0
const FADE_LENGTH := 10.0
const VOLUMETRIC := 0.5
const CUE_DB: Dictionary = {&"pop": 2.0, &"tink": -10.0, &"crackle": -8.0, &"flick": -16.0}


## Éléments construits d'un circuit.
class Rig:
	var circuit: MineCircuit
	var lights: Array[OmniLight3D] = []
	var base_energy := PackedFloat32Array()
	var base_color := PackedColorArray()
	var range_full := PackedFloat32Array()
	var priority := PackedFloat32Array()
	var incandescent: Array[bool] = []
	var allowed: Array[bool] = []
	var shadow: Array[bool] = []
	var glow: Array[BaseMaterial3D] = []
	var glow_k := PackedFloat32Array()
	var interactable: Interactable
	var lever: MeshInstance3D
	var click: AudioStreamPlayer3D
	var sfx: AudioStreamPlayer3D
	var hum: AudioStreamPlayer3D
	var sound_pos := Vector3.ZERO

	func wants_light() -> bool:
		var s: LightCircuit = circuit.state
		return s.on and not s.no_light


var circuits: Array[MineCircuit] = []
var rigs: Array[Rig] = []
## Dernier décompte du budget (tests, mesures).
var active_count: int = 0
var shadow_count: int = 0

var _timer: float = 0.0
var _bus: StringName = &"SFXIndoor"


func setup(p_circuits: Array[MineCircuit]) -> void:
	circuits = p_circuits
	if AudioServer.get_bus_index(_bus) < 0:
		_bus = &"Master"
	for c: MineCircuit in circuits:
		rigs.append(_build(c))
	set_process(false)


# --- Construction --------------------------------------------------------------------------

func _build(c: MineCircuit) -> Rig:
	var rig := Rig.new()
	rig.circuit = c
	var holder := Node3D.new()
	holder.name = "Circuit%d" % c.id
	add_child(holder)
	var merge := LightingModels.Merge.new()
	var glow_map: Dictionary = {}
	for fi: int in c.fixtures.size():
		_build_fixture(rig, holder, merge, glow_map, c.fixtures[fi], fi)
	_build_switch(rig, holder, merge)
	if not merge.is_empty():
		var mi := MeshInstance3D.new()
		mi.name = "Static"
		mi.mesh = merge.commit()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_range(mi)
		holder.add_child(mi)
	var sw: MineLightSwitch = c.switch_arch
	if sw.hum > 0.0 or c.state.behaviour.buzz > 0.0:
		rig.hum = _player(holder, "Hum", rig.sound_pos if sw.hum > 0.0 else c.fixtures[0].lights[0])
		rig.hum.stream = LightingSounds.get_stream(&"hum")
		rig.hum.pitch_scale = sw.hum_pitch if sw.hum > 0.0 else 1.0
	return rig


## Ajoute les morceaux pieces (repère xf) : statiques fusionnés, lumineux avec la copie du circuit.
func _add_pieces(rig: Rig, merge: LightingModels.Merge, glow_map: Dictionary, pieces: Array[LightingModels.Piece], xf: Transform3D) -> void:
	for p: LightingModels.Piece in pieces:
		var m: Material = p.mesh.surface_get_material(0) if p.mesh.get_surface_count() > 0 else null
		var g: float = LightingModels.glow_factor(m) if p.glow > 0.0 else 0.0
		merge.add(p.mesh, xf * p.xf, _glow(rig, glow_map, m, g) if g > 0.0 else null)


func _build_fixture(rig: Rig, holder: Node3D, merge: LightingModels.Merge, glow_map: Dictionary, f: MineCircuit.Fixture, fi: int) -> void:
	var a: MineLightFixture = f.arch
	match a.mount:
		MineLightFixture.Mount.HANG:
			var wire: LightingModels.Piece = MineLightModels.cord(Vector3.ZERO, Vector3.DOWN * f.drop)
			merge.add(wire.mesh, f.xf * wire.xf)
			var low: Transform3D = f.xf * Transform3D(Basis.IDENTITY, Vector3.DOWN * f.drop)
			if MineLightModels.is_procedural(a) or not _catalog(rig, holder, glow_map, StringName(a.model), low, "Model%d" % fi):
				_add_pieces(rig, merge, glow_map, MineLightModels.bulb(), low)
		MineLightFixture.Mount.STRING:
			for k: int in f.cable.size() - 1:
				var cp: LightingModels.Piece = MineLightModels.cord(f.cable[k], f.cable[k + 1], 0.006)
				merge.add(cp.mesh, cp.xf)
			for b: Vector3 in f.bulbs:
				var lead: LightingModels.Piece = MineLightModels.cord(b, b + Vector3.DOWN * MineLightPlanner.BULB_LEAD)
				merge.add(lead.mesh, lead.xf)
				_add_pieces(rig, merge, glow_map, MineLightModels.bulb(), Transform3D(Basis.IDENTITY, b + Vector3.DOWN * MineLightPlanner.BULB_LEAD))
		MineLightFixture.Mount.WALL:
			_add_pieces(rig, merge, glow_map, MineLightModels.hook(), f.xf)
			var tip := Vector3(0.0, 0.0, MineLightModels.HOOK)
			var h: float = MineLightModels.model_height(a)
			var lantern: Transform3D = f.xf * Transform3D(Basis.IDENTITY, tip + Vector3.DOWN * (h + 0.03))
			if MineLightModels.is_procedural(a) or not _catalog(rig, holder, glow_map, StringName(a.model), lantern, "Model%d" % fi):
				_add_pieces(rig, merge, glow_map, MineLightModels.bulb(), f.xf * Transform3D(Basis.IDENTITY, tip))
	for p: Vector3 in f.lights:
		_add_light(rig, holder, a, p)


## Modèle du catalogue (un MeshInstance3D par morceau, maillages partagés). Faux s'il est absent.
func _catalog(rig: Rig, holder: Node3D, glow_map: Dictionary, model_id: StringName, xf: Transform3D, node_name: String) -> bool:
	var parts: Array[HouseMeshCache.Part] = LightingModels.catalog_parts(model_id)
	if parts.is_empty():
		return false
	for k: int in parts.size():
		var part: HouseMeshCache.Part = parts[k]
		var mi := MeshInstance3D.new()
		mi.name = "%s_%d" % [node_name, k]
		mi.mesh = part.mesh
		mi.transform = xf * part.xf
		for s: int in part.mesh.get_surface_count():
			var m: Material = part.mesh.surface_get_material(s)
			var g: float = LightingModels.glow_factor(m)
			if g > 0.0:
				mi.set_surface_override_material(s, _glow(rig, glow_map, m, g))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_range(mi)
		holder.add_child(mi)
	return true


func _glow(rig: Rig, glow_map: Dictionary, m: Material, k: float) -> Material:
	if m == null or not m is BaseMaterial3D:
		return m
	if not glow_map.has(m):
		var d: BaseMaterial3D = LightingModels.glow_copy(m)
		glow_map[m] = d
		rig.glow.append(d)
		rig.glow_k.append(k)
	return glow_map[m]


func _add_light(rig: Rig, holder: Node3D, a: MineLightFixture, p: Vector3) -> void:
	var l := OmniLight3D.new()
	l.name = "Light%d" % rig.lights.size()
	l.position = p
	l.omni_range = a.light_range
	l.omni_attenuation = a.attenuation
	l.light_color = a.color
	l.light_energy = 0.0
	l.light_volumetric_fog_energy = VOLUMETRIC
	l.light_specular = 0.5
	l.shadow_enabled = false
	l.shadow_bias = 0.08
	l.shadow_normal_bias = 0.8
	l.distance_fade_enabled = true
	l.distance_fade_begin = FADE_BEGIN
	l.distance_fade_length = FADE_LENGTH
	l.distance_fade_shadow = SHADOW_DISTANCE - 2.0
	l.visible = false
	holder.add_child(l)
	rig.lights.append(l)
	rig.base_energy.append(a.energy)
	rig.base_color.append(a.color)
	rig.range_full.append(a.light_range)
	rig.priority.append(a.shadow_priority)
	rig.incandescent.append(a.incandescent)
	rig.allowed.append(false)
	rig.shadow.append(false)


func _build_switch(rig: Rig, holder: Node3D, merge: LightingModels.Merge) -> void:
	var c: MineCircuit = rig.circuit
	var sw: MineLightSwitch = c.switch_arch
	for p: LightingModels.Piece in MineLightModels.switch_body(sw.model):
		merge.add(p.mesh, c.switch_xf * p.xf)
	rig.lever = MeshInstance3D.new()
	rig.lever.name = "Lever"
	rig.lever.mesh = MineLightModels.lever_mesh(sw.model)
	rig.lever.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_range(rig.lever)
	holder.add_child(rig.lever)
	_set_lever(rig)
	var body := StaticBody3D.new()
	body.name = "Switch"
	body.collision_layer = Interactable.LAYER | (1 if sw.solid else 0)
	body.collision_mask = 0
	body.transform = c.switch_xf
	var cs := CollisionShape3D.new()
	cs.name = "Shape"
	var shape := BoxShape3D.new()
	shape.size = sw.size
	cs.shape = shape
	cs.position = sw.center
	body.add_child(cs)
	var it := Interactable.new()
	it.name = "Interactable"
	it.prompt = _prompt(c)
	it.gesture = &"switch"
	it.set_meta(&"mine_circuit", c.id)  # Adresse réseau stable (net_route_interact).
	body.add_child(it)
	it.interacted.connect(func(_by: Node3D) -> void: net_set_circuit(c.id, not c.state.on))
	rig.interactable = it
	holder.add_child(body)
	rig.sound_pos = c.switch_xf * sw.center


static func _prompt(c: MineCircuit) -> String:
	return c.switch_arch.prompt_off if c.state.on else c.switch_arch.prompt_on


func _set_lever(rig: Rig) -> void:
	var c: MineCircuit = rig.circuit
	rig.lever.transform = c.switch_xf * MineLightModels.lever_xf(c.switch_arch.model, c.state.on)


# --- Réseau et commande --------------------------------------------------------------------

## NetInteract : la commande d'un circuit envoie l'état voulu (allumé si éteint, et inversement).
func net_route_interact(it: Interactable) -> Array:
	if not it.has_meta(&"mine_circuit"):
		return []
	var id: int = int(it.get_meta(&"mine_circuit"))
	if id < 0 or id >= circuits.size():
		return []
	return [self, &"net_set_circuit", [id, not circuits[id].state.on]]


## Met le circuit id dans l'état voulu (sans effet s'il y est déjà).
func net_set_circuit(id: int, on: bool) -> void:
	if id < 0 or id >= rigs.size():
		return
	var rig: Rig = rigs[id]
	var s: LightCircuit = rig.circuit.state
	if s.on == on:
		return
	s.set_on(on)
	_play(rig, true, rig.circuit.switch_arch.click_sound, -4.0)
	_set_lever(rig)
	rig.interactable.prompt = _prompt(rig.circuit)
	update_budget()
	_apply(rig, s.advance(0.0))
	_cues(rig)
	if on:
		set_process(true)


# --- Animation et budget -------------------------------------------------------------------

func _process(delta: float) -> void:
	_timer -= delta
	if _timer <= 0.0:
		_timer = INTERVAL
		update_budget()
	var any: bool = false
	for rig: Rig in rigs:
		var s: LightCircuit = rig.circuit.state
		if not s.on:
			continue
		any = true
		_apply(rig, s.advance(delta))
		_cues(rig)
	if not any:
		set_process(false)


## Réévalue les sources autorisées et les ombres (les plus proches de la caméra d'abord).
func update_budget() -> void:
	var eye: Variant = null
	if is_inside_tree():
		var cam: Camera3D = get_viewport().get_camera_3d()
		if cam != null:
			eye = cam.global_position
	var cands: Array[Array] = [] ## [distance, priorité, rig, indice]
	for rig: Rig in rigs:
		for i: int in rig.lights.size():
			rig.allowed[i] = false
			rig.shadow[i] = false
		if not rig.wants_light():
			continue
		for i: int in rig.lights.size():
			var d: float = 0.0 if eye == null else rig.lights[i].global_position.distance_to(eye)
			cands.append([d, rig.priority[i], rig, i])
	cands.sort_custom(func(a: Array, b: Array) -> bool: return float(a[0]) < float(b[0]) if float(a[0]) != float(b[0]) else float(a[1]) > float(b[1]))
	active_count = 0
	shadow_count = 0
	for cnd: Array in cands:
		if active_count >= MAX_ACTIVE or float(cnd[0]) > ACTIVE_DISTANCE:
			break
		var rig: Rig = cnd[2]
		rig.allowed[cnd[3]] = true
		active_count += 1
		if shadow_count < MAX_SHADOWS and float(cnd[1]) > 0.0 and float(cnd[0]) <= SHADOW_DISTANCE:
			rig.shadow[cnd[3]] = true
			shadow_count += 1
	for rig: Rig in rigs:
		_apply(rig, rig.circuit.state.level_now)


func _apply(rig: Rig, level: float) -> void:
	var s: LightCircuit = rig.circuit.state
	var b: LightBehaviour = s.behaviour
	var lvl: float = maxf(level, 0.0) if s.on else 0.0
	var lit: bool = lvl > 0.004
	var col := Color.WHITE
	for i: int in rig.lights.size():
		var l: OmniLight3D = rig.lights[i]
		col = rig.base_color[i] * b.tint
		if rig.incandescent[i]:
			col = col.lerp(LightingModels.EMBER, pow(1.0 - clampf(lvl, 0.0, 1.0), 2.0) * 0.7)
		var vis: bool = lit and rig.allowed[i]
		l.visible = vis
		if vis:
			l.light_energy = rig.base_energy[i] * lvl * b.energy_scale
			l.light_color = col
			l.shadow_enabled = rig.shadow[i]
	for k: int in rig.glow.size():
		var m: BaseMaterial3D = rig.glow[k]
		m.emission_energy_multiplier = rig.glow_k[k] * lvl * b.energy_scale * LightingModels.GLOW_ENERGY
		if m.has_meta(&"flat_glow"):
			m.emission = col
	if rig.hum != null:
		var sw: MineLightSwitch = rig.circuit.switch_arch
		var amount: float = sw.hum if sw.hum > 0.0 and s.on else (b.buzz if lit else 0.0)
		if amount > 0.0:
			rig.hum.volume_db = linear_to_db(amount) - (8.0 if sw.hum > 0.0 else 14.0)
			if not rig.hum.playing and rig.hum.is_inside_tree():
				rig.hum.play()
		elif rig.hum.playing:
			rig.hum.stop()


func _cues(rig: Rig) -> void:
	for cue: StringName in rig.circuit.state.pending_cues:
		_play(rig, false, cue, float(CUE_DB.get(cue, -10.0)))
	rig.circuit.state.pending_cues.clear()


func _play(rig: Rig, click: bool, sound: StringName, db: float) -> void:
	var p: AudioStreamPlayer3D = rig.click if click else rig.sfx
	if p == null:
		var at: Vector3 = rig.sound_pos if click else rig.circuit.fixtures[0].lights[0]
		p = _player(get_node("Circuit%d" % rig.circuit.id) as Node3D, "Click" if click else "Sfx", at)
		if click:
			rig.click = p
		else:
			rig.sfx = p
	p.stream = LightingSounds.get_stream(sound)
	p.volume_db = db
	p.pitch_scale = rig.circuit.state.rng.randf_range(0.94, 1.06)
	if p.is_inside_tree():
		p.play()


func _player(holder: Node3D, node_name: String, pos: Vector3) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.name = node_name
	p.position = pos
	p.bus = _bus
	p.unit_size = 2.5
	p.max_distance = 24.0
	p.attenuation_filter_cutoff_hz = 6000.0
	holder.add_child(p)
	return p


static func _range(gi: GeometryInstance3D) -> void:
	gi.visibility_range_end = FIXTURES_VISIBLE
	gi.visibility_range_end_margin = 3.0
	gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
