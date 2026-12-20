class_name UndergroundAtmosphere
extends Node
## En jeu, sous terre, pour la caméra locale : air de mine, épais et sale. Passe après la météo et
## UndergroundRuntime (qui coupe déjà ambiance, ciel et lumière du brouillard) et teinte ce qui
## reste : brume volumétrique couleur poussière (plus de bleu de la nuit dehors), plus diffusante
## vers l'avant (le faisceau de la lampe se dessine), brouillard de profondeur presque noir qui
## avale le fond des galeries ; poussière en suspension autour de la caméra, visible seulement dans
## la lumière. Valeurs d'origine reprises dès qu'un autre système les réécrit (comme le runtime).
## Porte aussi le paysage sonore (UndergroundSoundscape).

const PRIORITY := 125
const CHECK_EVERY := 0.2
const FADE := 2.5
## Cibles sous terre.
const FOG_ALBEDO := Color(0.23, 0.2, 0.16)
const FOG_EMISSION := Color(0, 0, 0)
const FOG_DENSITY := 0.045
const FOG_ANISOTROPY := 0.72
const FOG_LENGTH := 28.0
const DEPTH_COLOR := Color(0.012, 0.011, 0.01)
const DEPTH_DENSITY := 0.07
const DEPTH_END := 26.0
## Poussière autour de la caméra.
const MOTES := 240
const MOTES_BOX := Vector3(5.0, 2.2, 5.0)

var runtime: UndergroundRuntime
var soundscape: UndergroundSoundscape
## Environnement piloté (tests) ; sinon celui de la caméra.
var environment: Environment
var depth: float = 0.0

var _inside: bool = false
var _check_left: float = 0.0
var _src: Dictionary[StringName, Variant] = {}
var _wrote: Dictionary[StringName, Variant] = {}
var _motes: GPUParticles3D


func _init(p_runtime: UndergroundRuntime = null, p_soundscape: UndergroundSoundscape = null) -> void:
	name = "UndergroundAtmosphere"
	process_priority = PRIORITY
	runtime = p_runtime
	soundscape = p_soundscape


func _ready() -> void:
	if soundscape != null:
		if runtime != null:
			soundscape.inside = runtime.is_inside
		if soundscape.get_parent() == null:
			add_child(soundscape)
	_motes = make_motes()
	add_child(_motes)


func _process(dt: float) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return
	_check_left -= dt
	if _check_left <= 0.0:
		_check_left = CHECK_EVERY
		_inside = runtime != null and runtime.is_inside(cam.global_position)
	depth = lerpf(depth, 1.0 if _inside else 0.0, 1.0 - exp(-FADE * dt))
	var env: Environment = environment
	if env == null:
		env = cam.environment if cam.environment != null else get_viewport().world_3d.environment if get_viewport().world_3d != null else null
	if env != null and (depth > 0.001 or not _wrote.is_empty()):
		apply(env, depth)
	if _motes != null:
		_motes.emitting = depth > 0.5
		_motes.global_position = cam.global_position


## Mélange env vers l'air de mine d'une part d (0 = dehors, 1 = sous terre).
func apply(env: Environment, d: float) -> void:
	_blend(env, &"volumetric_fog_albedo", FOG_ALBEDO, d)
	_blend(env, &"volumetric_fog_emission", FOG_EMISSION, d)
	_blend(env, &"volumetric_fog_density", FOG_DENSITY, d)
	_blend(env, &"volumetric_fog_anisotropy", FOG_ANISOTROPY, d)
	_blend(env, &"volumetric_fog_length", FOG_LENGTH, d)
	_blend(env, &"fog_light_color", DEPTH_COLOR, d)
	_blend(env, &"fog_density", DEPTH_DENSITY, d)
	_blend(env, &"fog_depth_end", DEPTH_END, d)
	if d <= 0.001:
		# Dehors : les valeurs d'origine sont rendues, on lâche la main.
		_wrote.clear()
		_src.clear()


## Propriété mélangée de sa valeur d'origine (reprise si quelqu'un l'a changée) vers target.
func _blend(env: Environment, prop: StringName, target: Variant, d: float) -> void:
	var cur: Variant = env.get(prop)
	if not _wrote.has(prop) or cur != _wrote[prop]:
		_src[prop] = cur
	var v: Variant
	if target is Color:
		v = (_src[prop] as Color).lerp(target as Color, d)
	else:
		v = lerpf(float(_src[prop]), float(target), d)
	env.set(prop, v)
	_wrote[prop] = env.get(prop)


## Particules de poussière (repère monde : elles restent en place quand la caméra bouge).
static func make_motes() -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "Motes"
	p.amount = MOTES
	p.lifetime = 10.0
	p.preprocess = 10.0
	p.local_coords = false
	p.emitting = false
	p.visibility_aabb = AABB(-MOTES_BOX * 1.5, MOTES_BOX * 3.0)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	m.emission_box_extents = MOTES_BOX
	m.direction = Vector3(0, 1, 0)
	m.spread = 180.0
	m.initial_velocity_min = 0.01
	m.initial_velocity_max = 0.06
	m.gravity = Vector3(0, -0.012, 0)
	m.damping_min = 0.02
	m.damping_max = 0.05
	m.turbulence_enabled = true
	m.turbulence_noise_strength = 0.3
	m.turbulence_noise_scale = 2.0
	m.turbulence_influence_min = 0.02
	m.turbulence_influence_max = 0.06
	m.scale_min = 0.5
	m.scale_max = 1.4
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.2, Color(1, 1, 1, 1))
	fade.add_point(0.8, Color(1, 1, 1, 1))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	m.color_ramp = ramp
	p.process_material = m
	var quad := QuadMesh.new()
	quad.size = Vector2(0.012, 0.012)
	var mat := StandardMaterial3D.new()
	# Éclairée (pas unshaded) : la poussière n'apparaît que dans le faisceau d'une lampe.
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(0.85, 0.8, 0.7, 0.55)
	mat.roughness = 1.0
	mat.backlight_enabled = true
	mat.backlight = Color(0.5, 0.47, 0.42)
	quad.material = mat
	p.draw_pass_1 = quad
	return p
