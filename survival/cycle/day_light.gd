class_name DayLight
extends Node
## Rendu du jour, local (nœud « DayLight » de SurvivalGame) : par-dessus la météo, selon
## DayCycle.daylight() (0 = la nuit de la météo, intacte ; 1 = plein soleil).
## Le jour n'est pas beau : un soleil blanc et bas (la lumière de la lune réorientée, ses ombres
## découpent des rayons dans la brume par les fenêtres et les trous), un ciel et un brouillard
## délavés en blanc, une exposition qui brûle dehors (l'œil s'adapte dans une maison : l'extérieur
## reste aveuglant par les ouvertures), des couleurs passées.
## Ordre : process_priority élevé, après WeatherController ; ce que la météo réécrit à chaque image
## (lune, ciel, ambiance, brouillard) est mélangé depuis sa valeur ; le reste (exposition, halo,
## saturation, direction du soleil) depuis la valeur de base capturée au premier passage.

const NODE_NAME := &"DayLight"
const SUN_COLOR := Color(1.0, 0.95, 0.84)
const FOG_COLOR := Color(0.96, 0.93, 0.86)
const FOG_ALBEDO := Color(0.95, 0.93, 0.88)
const SUN_FOG_ENERGY := 3.0
const GLOW_INTENSITY := 1.3
const GLOW_BLOOM := 0.3
const SATURATION := 0.3
## Lissage de l'adaptation de l'œil dedans / dehors (1/s) et fréquence du test « dans une maison » (s).
const ADAPT_SPEED := 1.5
const INDOOR_CHECK := 0.5

var game: SurvivalGame
var cycle: DayCycle
## Tests (ou scène sans météo) : environnement et soleil à piloter à la place de la météo.
var environment: Environment
var sun: DirectionalLight3D

var _base: Dictionary[StringName, Variant] = {}
var _base_env: Environment
var _base_sun: DirectionalLight3D
var _indoor: bool = false
var _indoor_left: float = 0.0
var _adapt: float = 0.0
var _last: float = 0.0


func _init() -> void:
	name = NODE_NAME
	process_priority = 100


func _process(dt: float) -> void:
	if cycle == null:
		return
	var d: float = cycle.daylight()
	if d <= 0.0 and _last <= 0.0:
		return
	_indoor_left -= dt
	if _indoor_left <= 0.0:
		_indoor_left = INDOOR_CHECK
		_indoor = _camera_indoor()
	_adapt = lerpf(_adapt, 1.0 if _indoor else 0.0, 1.0 - exp(-ADAPT_SPEED * dt))
	apply(d)


## Applique la lumière du jour d (0..1) à l'environnement et au soleil courants.
func apply(d: float) -> void:
	_last = d
	var weather: WeatherController = WeatherController.active
	var env: Environment = environment if environment != null else (weather.environment if weather != null else null)
	var light: DirectionalLight3D = sun if sun != null else (weather.moon if weather != null else null)
	var live: bool = weather != null and environment == null
	_capture(env, light)
	var t: SurvivalTuning = cycle.tuning
	if light != null:
		var e0: float = light.light_energy if live else float(_base[&"sun_energy"])
		var f0: float = light.light_volumetric_fog_energy if live else float(_base[&"sun_fog"])
		light.light_energy = lerpf(e0, t.day_sun_energy, d)
		light.light_volumetric_fog_energy = lerpf(f0, SUN_FOG_ENERGY, d)
		light.light_color = (_base[&"sun_color"] as Color).lerp(SUN_COLOR, d)
		var q0: Quaternion = _base[&"sun_rot"]
		var yaw: float = (_base[&"sun_basis"] as Basis).get_euler().y
		var q1 := Quaternion.from_euler(Vector3(-deg_to_rad(t.day_sun_elevation_deg), yaw, 0.0))
		light.quaternion = q0.slerp(q1, d)
	if env == null:
		return
	env.ambient_light_energy = lerpf(env.ambient_light_energy if live else float(_base[&"ambient"]), t.day_ambient_energy, d)
	env.fog_light_color = (env.fog_light_color if live else _base[&"fog_color"] as Color).lerp(FOG_COLOR, d)
	env.fog_sky_affect = lerpf(env.fog_sky_affect if live else float(_base[&"fog_sky"]), 1.0, d)
	env.volumetric_fog_albedo = (env.volumetric_fog_albedo if live else _base[&"vol_albedo"] as Color).lerp(FOG_ALBEDO, d)
	if env.sky != null and env.sky.sky_material != null:
		var s0: float = float(env.sky.sky_material.get(&"energy_multiplier")) if live else float(_base[&"sky"])
		env.sky.sky_material.set(&"energy_multiplier", lerpf(s0, t.day_sky_energy, d))
	var exposure: float = lerpf(t.day_exposure, t.day_indoor_exposure, _adapt)
	env.tonemap_exposure = lerpf(float(_base[&"exposure"]), exposure, d)
	env.glow_intensity = lerpf(float(_base[&"glow"]), GLOW_INTENSITY, d)
	env.glow_bloom = lerpf(float(_base[&"bloom"]), GLOW_BLOOM, d)
	env.adjustment_saturation = lerpf(float(_base[&"saturation"]), SATURATION, d)


## Valeurs de nuit capturées une fois par environnement / soleil (restaurées à d = 0).
func _capture(env: Environment, light: DirectionalLight3D) -> void:
	if light != null and light != _base_sun:
		_base_sun = light
		_base[&"sun_energy"] = light.light_energy
		_base[&"sun_fog"] = light.light_volumetric_fog_energy
		_base[&"sun_color"] = light.light_color
		_base[&"sun_rot"] = light.quaternion
		_base[&"sun_basis"] = light.basis
	if env != null and env != _base_env:
		_base_env = env
		_base[&"ambient"] = env.ambient_light_energy
		_base[&"fog_color"] = env.fog_light_color
		_base[&"fog_sky"] = env.fog_sky_affect
		_base[&"vol_albedo"] = env.volumetric_fog_albedo
		_base[&"sky"] = float(env.sky.sky_material.get(&"energy_multiplier")) if env.sky != null and env.sky.sky_material != null else 1.0
		_base[&"exposure"] = env.tonemap_exposure
		_base[&"glow"] = env.glow_intensity
		_base[&"bloom"] = env.glow_bloom
		_base[&"saturation"] = env.adjustment_saturation


## La caméra courante est-elle dans une maison ?
func _camera_indoor() -> bool:
	if game == null or game.shelter == null or not is_inside_tree():
		return false
	var cam: Camera3D = get_viewport().get_camera_3d()
	return cam != null and game.shelter.house_at(cam.global_position) != null
