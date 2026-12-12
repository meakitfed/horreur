class_name PerceptionFX
extends CanvasLayer
## Rendu local de la vue troublée du joueur local : shader plein écran (perception.gdshader) piloté
## par son PerceptionProfile, lissé (tuning.perception_smoothing). Masqué quand tout est à 0.
## Couche -1 : sous l'interface (réticule, HUD, menus), au-dessus de la 3D.

const SHADER: Shader = preload("res://survival/perception/perception.gdshader")
## Stat -> paramètre du shader.
const PARAMS: Dictionary[StringName, StringName] = {
	Stat.VISION_BLUR: &"blur", Stat.VISION_WOBBLE: &"wobble", Stat.VISION_DOUBLE: &"double_vision",
	Stat.VISION_TUNNEL: &"tunnel", Stat.VISION_TINT: &"tint", Stat.VISION_DARK: &"dark",
}

var tuning: SurvivalTuning
## Stats du joueur local (posé par SurvivalGame).
var stats: SurvivorStats
var material: ShaderMaterial
var rect: ColorRect
## Valeurs affichées (lissées vers le profil).
var current: Dictionary[StringName, float] = {}
var current_tint: Color = Color(1.0, 1.0, 1.0)


func _init(t: SurvivalTuning = null) -> void:
	name = &"PerceptionFX"
	layer = -1
	tuning = t if t != null else SurvivalRegistry.tuning()
	material = ShaderMaterial.new()
	material.shader = SHADER
	rect = ColorRect.new()
	rect.name = &"Screen"
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.material = material
	rect.visible = false
	add_child(rect)
	for stat: StringName in PARAMS:
		current[stat] = 0.0


func _process(dt: float) -> void:
	var target: PerceptionProfile = stats.profile if stats != null and is_instance_valid(stats) else null
	update_view(target, dt)


## Rapproche l'affichage du profil (dt <= 0 : immédiat) et pousse les paramètres au shader.
func update_view(target: PerceptionProfile, dt: float) -> void:
	var w: float = 1.0 if dt <= 0.0 else 1.0 - exp(-tuning.perception_smoothing * dt)
	var any: bool = false
	for stat: StringName in PARAMS:
		var goal: float = target.get_value(stat) if target != null else 0.0
		var v: float = lerpf(current[stat], goal, w)
		if absf(v - goal) < PerceptionProfile.EPSILON * 0.5:
			v = goal
		current[stat] = v
		any = any or v > PerceptionProfile.EPSILON
	var goal_tint: Color = target.tint_color if target != null else Color(1.0, 1.0, 1.0)
	current_tint = current_tint.lerp(goal_tint, w)
	rect.visible = any
	if not any:
		return
	for stat: StringName in PARAMS:
		material.set_shader_parameter(PARAMS[stat], current[stat])
	material.set_shader_parameter(&"tint_color", Vector3(current_tint.r, current_tint.g, current_tint.b))
