extends WeatherEffect
## Pluie lointaine : deux rideaux cylindriques centrés sur la caméra (au-delà des gouttes
## particules), qui donnent la profondeur d'une averse sans particules supplémentaires.
## Un seul draw par rideau ; cachés sans pluie.

## Rayon (m) et graine de chaque rideau.
const LAYERS: Array[Vector2] = [Vector2(22.0, 1.0), Vector2(42.0, 7.0)]
const HEIGHT: float = 60.0

var _meshes: Array[MeshInstance3D] = []
var _materials: Array[ShaderMaterial] = []


func id() -> StringName:
	return &"rain_curtain"


func setup() -> void:
	var shader: Shader = preload("res://weather/shaders/rain_curtain.gdshader")
	for layer: Vector2 in LAYERS:
		var cyl := CylinderMesh.new()
		cyl.top_radius = layer.x
		cyl.bottom_radius = layer.x
		cyl.height = HEIGHT
		cyl.radial_segments = 48
		cyl.rings = 1
		cyl.cap_top = false
		cyl.cap_bottom = false
		var mat := ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter(&"radius", layer.x)
		mat.set_shader_parameter(&"half_height", HEIGHT * 0.5)
		mat.set_shader_parameter(&"seed", layer.y)
		var mi := MeshInstance3D.new()
		mi.mesh = cyl
		mi.material_override = mat
		mi.layers = VFX_LAYER
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 16.0
		mi.top_level = true
		mi.visible = false
		add_child(mi)
		_meshes.append(mi)
		_materials.append(mat)


func apply(state: WeatherPreset, _delta: float) -> void:
	var on: bool = state.rain_intensity > 0.001 and state.rain_curtain_opacity > 0.001
	var cam: Camera3D = weather.camera()
	for i: int in _meshes.size():
		var mi: MeshInstance3D = _meshes[i]
		mi.visible = on
		if not on:
			continue
		_materials[i].set_shader_parameter(&"opacity", state.rain_curtain_opacity)
		_materials[i].set_shader_parameter(&"fall_speed", state.rain_fall_speed)
		if cam != null:
			# Centré un peu sous la caméra : le rideau couvre l'horizon et le relief en contrebas.
			mi.global_position = cam.global_position + Vector3.DOWN * 8.0
