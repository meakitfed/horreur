class_name LookEyes
extends BoneAttachment3D
## Les deux yeux d'un personnage, attachés à la tête : un globe par œil, iris, pupille et paupières
## dessinés par shader (eye.gdshader) d'après la direction du regard dans le repère de la tête.

static var _hidden: ShaderMaterial

var _style: LookEyeStyle
var _materials: Array[ShaderMaterial] = []


## Yeux du modèle ; null si le modèle n'a pas les pièces attendues (il garde alors les siens).
static func create(model: CharacterModel, style: LookEyeStyle) -> LookEyes:
	for mi: MeshInstance3D in model.parts("Head"):
		var skin := Color(0.5, 0.36, 0.26)
		var surface: int = -1
		for s: int in mi.mesh.get_surface_count():
			var src: Material = mi.mesh.surface_get_material(s)
			if src == null:
				continue
			if style.source_materials.has(src.resource_name):
				surface = s
			elif src.resource_name == style.skin_material:
				skin = (mi.get_surface_override_material(s) as BaseMaterial3D).albedo_color
		if surface < 0:
			continue
		var e := LookEyes.new()
		e.name = "Eyes"
		e.bone_name = "Head"
		e._style = style
		model.skeleton.add_child(e)
		e._build(mi, surface, skin, model.skeleton)
		return e
	return null


func _build(mi: MeshInstance3D, surface: int, skin: Color, sk: Skeleton3D) -> void:
	var verts: PackedVector3Array = mi.mesh.surface_get_arrays(surface)[Mesh.ARRAY_VERTEX]
	var to_head: Transform3D = LookModifier.bind_pose(sk, "Head").affine_inverse()
	var sphere := SphereMesh.new()
	sphere.radius = _style.radius
	sphere.height = _style.radius * 2.0
	sphere.radial_segments = 24
	sphere.rings = 12
	for side: float in [1.0, -1.0]:
		var ball := MeshInstance3D.new()
		ball.name = "EyeL" if side > 0.0 else "EyeR"
		ball.mesh = sphere
		var out := Vector3(_style.outward.x * side, _style.outward.y, _style.outward.z).normalized()
		ball.transform = to_head * Transform3D(Basis.IDENTITY, _center(verts, side) - out * _style.depth)
		ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := ShaderMaterial.new()
		m.shader = _style.shader
		m.set_shader_parameter(&"skin_color", skin)
		ball.material_override = m
		_materials.append(m)
		add_child(ball)
	if _hidden == null:
		_hidden = ShaderMaterial.new()
		_hidden.shader = _style.hide_shader
	mi.set_surface_override_material(surface, _hidden)
	set_gaze(0.0, 0.0, 0.0)


## Centre du cube d'origine du côté side (+1 : gauche du personnage).
static func _center(verts: PackedVector3Array, side: float) -> Vector3:
	var box := AABB()
	var first: bool = true
	for v: Vector3 in verts:
		if v.x * side > 0.0:
			box = AABB(v, Vector3.ZERO) if first else box.expand(v)
			first = false
	return box.get_center()


## Direction des yeux par rapport à la tête (radians) ; blink : 0 ouvert, 1 fermé.
func set_gaze(p_yaw: float, p_pitch: float, blink: float) -> void:
	var top: float = deg_to_rad(_style.lid_top) + p_pitch * _style.lid_follow
	var bottom: float = deg_to_rad(_style.lid_bottom) + minf(p_pitch, 0.0) * 0.3
	for i: int in _materials.size():
		var side: float = 1.0 if i == 0 else -1.0
		var dir: Vector3 = LookModifier.aim(p_yaw + side * deg_to_rad(_style.splay), p_pitch) * Vector3.BACK
		_materials[i].set_shader_parameter(&"gaze", dir)
		_materials[i].set_shader_parameter(&"lids", Vector2(lerpf(top, bottom, blink), bottom))
