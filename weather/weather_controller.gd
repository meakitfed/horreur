class_name WeatherController
extends Node3D
## Météo : passe en douceur d'un WeatherPreset à l'autre et fait tourner les effets
## (WeatherRegistry.EFFECTS), qui chacun lisent l'état interpolé.
##
## API pour les autres systèmes (ne jamais aller chercher les nœuds de la météo) :
## - shaders : paramètres globaux déclarés dans project.godot, `global uniform float weather_rain;`
##   weather_rain, weather_snow (0..1, intensités réelles), weather_wetness, weather_puddles
##   (0..1, humidité et flaques réelles du sol, qui montent et sèchent lentement),
##   weather_wind_dir (vec2 xz normalisé), weather_wind_strength (m/s, rafales comprises),
##   weather_lightning (0..1, flash en cours). Fonctions prêtes à l'emploi pour les matériaux :
##   res://weather/shaders/weather_surface.gdshaderinc ;
## - GDScript : `WeatherController.active` (la météo en cours, peut être null), ses signaux
##   `preset_changed` et `lightning_struck`, `state` (lecture seule), `wind`, `flash`,
##   `get_global(nom)`, `set_preset(...)`, `strike_lightning()`.

## Début d'une transition vers un nouveau preset.
signal preset_changed(preset: WeatherPreset)
## Un éclair vient de frapper : distance (m) et direction horizontale (vers l'impact).
## Le tonnerre arrive distance / 343 s plus tard.
signal lightning_struck(distance: float, direction: Vector3)

## Météo active (la dernière entrée dans l'arbre), pour les systèmes qui veulent la lire.
static var active: WeatherController

const USER_PRESET_DIR: String = "res://weather/presets/user/"
const USER_PRESET_FALLBACK_DIR: String = "user://weather_presets/"

@export var world_environment: WorldEnvironment
## Lumière principale (la lune) : son énergie suit le preset.
@export var moon: DirectionalLight3D
## Son de vent existant : son volume suit le preset et les rafales.
@export var wind_audio: AudioStreamPlayer
## Preset au lancement (null : le premier de WeatherRegistry.PRESETS, la nuit claire).
@export var initial_preset: WeatherPreset
## Crée le HUD de réglage (touche F1, action « weather_hud »).
@export var debug_hud: bool = true
## Durée par défaut d'une transition entre deux presets (s).
@export_range(0.0, 120.0, 0.5) var transition_time: float = 8.0
## Graine de l'aléatoire de la météo (éclairs, rafales) : même graine, même suite d'événements.
@export var rng_seed: int = 1
## Temps pour qu'un sol sec soit trempé sous une pluie d'intensité 1 (s).
@export_range(1.0, 600.0, 1.0) var wetting_time: float = 45.0
## Temps pour qu'un sol trempé sèche complètement sans pluie (s).
@export_range(1.0, 3600.0, 1.0) var drying_time: float = 300.0

## État courant interpolé (lecture seule pour les autres systèmes).
var state: WeatherPreset
## Preset visé, modifiable en direct (le HUD règle ses valeurs).
var target: WeatherPreset
## Vent réel de l'image (m/s, rafales comprises), publié par l'effet vent.
var wind: Vector3 = Vector3.ZERO
## Flash d'éclair en cours (0..1), publié par l'effet éclairs.
var flash: float = 0.0
## Environment utilisé (copie de celui de world_environment : le .tres n'est jamais modifié).
var environment: Environment
var rng := RandomNumberGenerator.new()
## HUD de réglage (null si debug_hud est faux).
var hud: WeatherHUD

var _from: WeatherPreset
var _t: float = 1.0
var _duration: float = 0.0
var _effects: Array[WeatherEffect] = []
var _globals: Dictionary[StringName, Variant] = {}


func _enter_tree() -> void:
	active = self


func _exit_tree() -> void:
	if active == self:
		active = null


func _ready() -> void:
	rng.seed = rng_seed
	if world_environment != null and world_environment.environment != null:
		environment = world_environment.environment.duplicate(true)
		world_environment.environment = environment
	var first: WeatherPreset = initial_preset if initial_preset != null else WeatherRegistry.PRESETS[0]
	target = first.duplicate()
	state = first.duplicate()
	_from = first.duplicate()
	for script: GDScript in WeatherRegistry.EFFECTS:
		var fx: WeatherEffect = script.new()
		fx.weather = self
		fx.name = String(fx.id()).to_pascal_case()
		add_child(fx)
		_effects.append(fx)
	for fx: WeatherEffect in _effects:
		fx.setup()
	_apply_effects(0.0)
	if debug_hud:
		hud = WeatherHUD.new()
		hud.name = "WeatherHUD"
		hud.weather = self
		add_child(hud)


func _process(delta: float) -> void:
	if _t < 1.0:
		_t = 1.0 if _duration <= 0.0 else minf(1.0, _t + delta / _duration)
	WeatherPreset.blend(state, _from, target, smoothstep(0.0, 1.0, _t))
	_apply_effects(delta)


## Passe au preset donné (copié : l'original n'est pas modifié) en `transition` secondes
## (négatif : transition_time ; 0 : immédiat).
func set_preset(preset: WeatherPreset, transition: float = -1.0) -> void:
	_from = state.duplicate()
	target = preset.duplicate()
	_duration = transition_time if transition < 0.0 else transition
	_t = 0.0 if _duration > 0.0 else 1.0
	if _t >= 1.0:
		state.copy_from(target)
		for fx: WeatherEffect in _effects:
			fx.snap(state)
	preset_changed.emit(target)


## Passe au preset nommé (display_name ou nom de fichier sans extension). Faux s'il n'existe pas.
func set_preset_by_name(preset_name: String, transition: float = -1.0) -> bool:
	for p: WeatherPreset in presets():
		if p.display_name == preset_name or p.resource_path.get_file().get_basename() == preset_name:
			set_preset(p, transition)
			return true
	return false


## Vrai pendant une transition entre deux presets.
func is_transitioning() -> bool:
	return _t < 1.0


## Tous les presets : ceux du registre puis ceux sauvegardés depuis le HUD.
func presets() -> Array[WeatherPreset]:
	var out: Array[WeatherPreset] = WeatherRegistry.PRESETS.duplicate()
	for dir: String in [USER_PRESET_DIR, USER_PRESET_FALLBACK_DIR]:
		if not DirAccess.dir_exists_absolute(dir):
			continue
		var files: PackedStringArray = DirAccess.get_files_at(dir)
		files.sort()
		for f: String in files:
			# Jeu exporté : les .tres importés sont listés en « .tres.remap ».
			var file: String = f.trim_suffix(".remap")
			if file.ends_with(".tres"):
				var p: WeatherPreset = load(dir + file) as WeatherPreset
				if p != null and not out.has(p):
					out.append(p)
	return out


## Sauvegarde le preset visé dans weather/presets/user/ (ou user:// si res:// est en lecture
## seule, jeu exporté). Renvoie le chemin, vide en cas d'échec.
func save_target(file_name: String) -> String:
	var safe: String = file_name.validate_filename().to_snake_case()
	if safe.is_empty():
		safe = "preset"
	for dir: String in [USER_PRESET_DIR, USER_PRESET_FALLBACK_DIR]:
		DirAccess.make_dir_recursive_absolute(dir)
		var path: String = dir + safe + ".tres"
		var copy: WeatherPreset = target.duplicate()
		if ResourceSaver.save(copy, path) == OK:
			return path
	return ""


## L'effet d'identifiant `effect_id`, ou null.
func effect(effect_id: StringName) -> WeatherEffect:
	for fx: WeatherEffect in _effects:
		if fx.id() == effect_id:
			return fx
	return null


## Déclenche un éclair tout de suite (s'il y a un effet « lightning »).
func strike_lightning() -> void:
	var fx: WeatherEffect = effect(&"lightning")
	if fx != null and fx.has_method(&"strike"):
		fx.call(&"strike")


## Publie un paramètre shader global (déclaré dans project.godot) et le garde en mémoire.
func set_global(param: StringName, value: Variant) -> void:
	if _globals.get(param) == value:
		return
	_globals[param] = value
	RenderingServer.global_shader_parameter_set(param, value)


## Dernière valeur publiée d'un paramètre global (null si jamais publié).
func get_global(param: StringName) -> Variant:
	return _globals.get(param)


## Caméra qui regarde le monde (null en headless sans caméra).
func camera() -> Camera3D:
	return get_viewport().get_camera_3d() if is_inside_tree() else null


func _apply_effects(delta: float) -> void:
	for fx: WeatherEffect in _effects:
		fx.apply(state, delta)
