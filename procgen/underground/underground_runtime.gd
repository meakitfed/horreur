class_name UndergroundRuntime
extends Node
## En jeu, pour la caméra locale : obscurité sous terre (la lumière ambiante, le ciel et le
## brouillard éclairé du monde n'y entrent pas, seule la lampe compte) et masquage des réseaux
## quand la caméra est dehors, loin de leurs entrées et des trappes (le terrain ne fait pas
## occultation : sans cela, les galeries proches seraient dessinées sous le sol).
## Le plan d'eau est masqué dans les galeries (paramètre global underground_inside) et, vu de
## dehors, au-dessus des souterrains (masque underground_water_mask : bouches, puits).
## Ordre : process_priority après la météo et DayLight, qui réécrivent l'environnement à chaque
## image ; les valeurs d'origine sont reprises dès qu'un autre système les a changées.

## Part de l'ambiance gardée sous terre (0 = noir).
const AMBIENT_KEEP := 0.03
const FOG_KEEP := 0.05
## Vitesse d'adaptation (1/s).
const FADE := 3.0
## Rayon autour d'une entrée ou d'une trappe où le réseau reste affiché depuis dehors (m).
const OPEN_RANGE := 30.0
## Marge verticale du test « dans une galerie » (m).
const INSIDE_MARGIN := 0.6
## Intervalle entre deux tests de position (s).
const CHECK_EVERY := 0.2
const PRIORITY := 120

var networks: Array[UndergroundNetwork] = []
## Masque du plan d'eau au-dessus des souterrains (UndergroundWaterMask) et côté de la carte.
var water_mask: Texture2D
var map_size: float = 0.0
var roots: Array[Node3D] = []
## Environnement piloté (tests) ; sinon celui de la caméra.
var environment: Environment

var _depth: float = 0.0
var _inside: bool = false
var _check_left: float = 0.0
var _src: Dictionary[StringName, Variant] = {}
var _wrote: Dictionary[StringName, Variant] = {}


func _init() -> void:
	name = "UndergroundRuntime"
	process_priority = PRIORITY


func _enter_tree() -> void:
	if water_mask != null:
		RenderingServer.global_shader_parameter_set(&"underground_water_mask", water_mask)
		RenderingServer.global_shader_parameter_set(&"underground_mask_size", map_size)


func _exit_tree() -> void:
	if _inside:
		RenderingServer.global_shader_parameter_set(&"underground_inside", 0.0)
	if water_mask != null:
		RenderingServer.global_shader_parameter_set(&"underground_mask_size", 0.0)


func _process(dt: float) -> void:
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null:
		return
	_check_left -= dt
	if _check_left <= 0.0:
		_check_left = CHECK_EVERY
		_update(cam.global_position)
	_depth = lerpf(_depth, 1.0 if _inside else 0.0, 1.0 - exp(-FADE * dt))
	var env: Environment = environment
	if env == null:
		env = cam.environment if cam.environment != null else get_viewport().world_3d.environment if get_viewport().world_3d != null else null
	if env != null:
		apply(env, _depth)


## La caméra est-elle dans une galerie (case couverte, entre le sol et le plafond) ?
func is_inside(p: Vector3) -> bool:
	for n: UndergroundNetwork in networks:
		var c: UndergroundNetwork.Cell = n.cell_at_world(Vector2(p.x, p.z))
		if c == null or c.role == UndergroundNetwork.Role.TRENCH:
			continue
		var y0: float = n.level_y(c.level) - INSIDE_MARGIN
		if p.y > y0 and p.y < n.level_y(c.level) + c.rise + maxf(UndergroundShapes.ENV_H, c.ceil + 1.6):
			return true
	return false


func _update(p: Vector3) -> void:
	var was: bool = _inside
	_inside = is_inside(p)
	if _inside != was:
		# Le plan d'eau du monde (env/water.gdshader) passe sous terre : masqué dans les galeries.
		RenderingServer.global_shader_parameter_set(&"underground_inside", 1.0 if _inside else 0.0)
	for k: int in networks.size():
		if k >= roots.size() or not is_instance_valid(roots[k]):
			continue
		roots[k].visible = _inside or _near_opening(networks[k], p)


func _near_opening(n: UndergroundNetwork, p: Vector3) -> bool:
	for e: UndergroundNetwork.Entrance in n.entrances:
		if e.outside.distance_to(p) < OPEN_RANGE:
			return true
	for l: UndergroundNetwork.Link in n.links:
		if l.basement.distance_to(p) < OPEN_RANGE:
			return true
	return false


## Assombrit env d'une part depth (0 = rien, 1 = sous terre).
func apply(env: Environment, depth: float) -> void:
	_fade(env, &"ambient_light_energy", lerpf(1.0, AMBIENT_KEEP, depth))
	_fade(env, &"ambient_light_sky_contribution", lerpf(1.0, 0.0, depth))
	_fade(env, &"fog_light_energy", lerpf(1.0, FOG_KEEP, depth))
	_fade(env, &"volumetric_fog_emission_energy", lerpf(1.0, FOG_KEEP, depth))
	_fade(env, &"volumetric_fog_ambient_inject", lerpf(1.0, 0.0, depth))
	_fade(env, &"background_energy_multiplier", lerpf(1.0, AMBIENT_KEEP, depth))


## Multiplie la propriété par k depuis sa valeur d'origine (reprise si quelqu'un l'a changée).
func _fade(env: Environment, prop: StringName, k: float) -> void:
	var cur: float = float(env.get(prop))
	if not _wrote.has(prop) or not is_equal_approx(cur, float(_wrote[prop])):
		_src[prop] = cur
	var v: float = float(_src[prop]) * k
	env.set(prop, v)
	_wrote[prop] = v
