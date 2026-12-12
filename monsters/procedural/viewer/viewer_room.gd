class_name PMViewerRoom
extends Node3D
## Box de la visionneuse : pièce de béton sale, ampoules nues qui grésillent, plafonnier central
## (lisible), lueur rouge d'urgence, brouillard volumétrique léger.

const SIZE: float = 14.0
const HEIGHT: float = 4.5

var _bulbs: Array[OmniLight3D] = []
var _bulb_base: PackedFloat32Array = []
var _center: SpotLight3D
var _time: float = 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 1337
	_environment()
	var concrete: StandardMaterial3D = _concrete(Color(0.36, 0.35, 0.33), 0.3)
	var wall_mat: StandardMaterial3D = _concrete(Color(0.42, 0.4, 0.36), 0.6)
	_box(Vector3(0.0, -0.05, 0.0), Vector3(SIZE, 0.1, SIZE), concrete, &"floor")
	_box(Vector3(0.0, HEIGHT + 0.05, 0.0), Vector3(SIZE, 0.1, SIZE), wall_mat, &"stone")
	for i: int in 4:
		var a: float = float(i) * PI * 0.5
		var pos := Vector3(sin(a), 0.0, cos(a)) * (SIZE * 0.5 + 0.05) + Vector3.UP * HEIGHT * 0.5
		var size := Vector3(SIZE + 0.2, HEIGHT, 0.1) if i % 2 == 0 else Vector3(0.1, HEIGHT, SIZE + 0.2)
		_box(pos, size, wall_mat, &"stone")
	# Plinthe sombre et taches d'humidité : bande basse plus foncée.
	var grime := StandardMaterial3D.new()
	grime.albedo_color = Color(0.12, 0.11, 0.1)
	grime.roughness = 0.9
	for i: int in 4:
		var a2: float = float(i) * PI * 0.5
		var pos2 := Vector3(sin(a2), 0.0, cos(a2)) * (SIZE * 0.5 - 0.01) + Vector3.UP * 0.35
		var size2 := Vector3(SIZE, 0.7, 0.04) if i % 2 == 0 else Vector3(0.04, 0.7, SIZE)
		_box(pos2, size2, grime, &"stone")
	_lights()


func _process(delta: float) -> void:
	_time += delta
	for i: int in _bulbs.size():
		var flicker: float = 1.0
		if _rng.randf() < delta * 1.5:
			flicker = _rng.randf_range(0.1, 0.6)  # grésillement
		flicker *= 0.92 + 0.08 * sin(_time * (7.0 + float(i) * 3.1))
		_bulbs[i].light_energy = lerpf(_bulbs[i].light_energy, _bulb_base[i] * flicker, minf(delta * 25.0, 1.0))
	_center.light_energy = 2.4 * (0.95 + 0.05 * sin(_time * 50.0))


func _environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.01, 0.01, 0.015)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.36, 0.45)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.1
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.08
	env.ssao_enabled = true
	env.ssao_intensity = 1.6
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.015
	env.volumetric_fog_albedo = Color(0.6, 0.62, 0.7)
	env.adjustment_enabled = true
	env.adjustment_saturation = 0.8
	env.adjustment_contrast = 1.1
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


func _lights() -> void:
	var spots: Array[Vector3] = [Vector3(-4.5, 3.6, -4.0), Vector3(4.8, 3.4, 3.5), Vector3(-3.5, 3.5, 4.5)]
	for pos: Vector3 in spots:
		var bulb := OmniLight3D.new()
		bulb.position = pos
		bulb.light_color = Color(1.0, 0.78, 0.5)
		bulb.light_energy = 1.6
		bulb.omni_range = 9.0
		bulb.shadow_enabled = true
		add_child(bulb)
		_bulbs.append(bulb)
		_bulb_base.append(1.6)
		_hanging_bulb(pos)
	var red := OmniLight3D.new()
	red.position = Vector3(6.4, 0.6, -6.4)
	red.light_color = Color(1.0, 0.1, 0.05)
	red.light_energy = 1.2
	red.omni_range = 7.0
	add_child(red)
	_center = SpotLight3D.new()
	_center.position = Vector3(0.0, HEIGHT - 0.1, 0.0)
	_center.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	_center.spot_angle = 38.0
	_center.spot_range = 8.0
	_center.light_color = Color(0.9, 0.92, 1.0)
	_center.light_energy = 2.4
	_center.shadow_enabled = true
	add_child(_center)


func _hanging_bulb(pos: Vector3) -> void:
	var cable := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.008
	cyl.bottom_radius = 0.008
	cyl.height = HEIGHT - pos.y
	cable.mesh = cyl
	cable.position = Vector3(pos.x, (HEIGHT + pos.y) * 0.5, pos.z)
	add_child(cable)
	var glass := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.06
	sphere.height = 0.14
	glass.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.75, 0.45)
	mat.emission_energy_multiplier = 6.0
	sphere.material = mat
	glass.position = pos - Vector3.UP * 0.08
	add_child(glass)


func _box(pos: Vector3, size: Vector3, mat: Material, surface: StringName) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = mat
	mi.mesh = box
	mi.position = pos
	mi.set_meta(&"surface", String(surface).replace("floor", "stone"))
	add_child(mi)


func _concrete(col: Color, stains: float) -> StandardMaterial3D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.02
	noise.fractal_octaves = 5
	var ramp := Gradient.new()
	ramp.set_color(0, col.darkened(0.55 * stains + 0.1))
	ramp.set_color(1, col.lightened(0.1))
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.noise = noise
	tex.color_ramp = ramp
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = tex
	mat.roughness = 0.92
	mat.uv1_triplanar = true
	mat.uv1_scale = Vector3(0.25, 0.25, 0.25)
	return mat
