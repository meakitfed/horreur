class_name TorchProp
extends Node3D
## Lampe torche tenue en main (maillages générés) : corps cylindrique noir, tête plus large,
## verre émissif quand elle est allumée. Axe : -Z (le faisceau part de Tip).
## Tenue par GripLibrary.TORCH (grip/defs/torch.tres), placée par HandProps.

const BODY_RADIUS := 0.017
const BODY_LENGTH := 0.16

var tip: Node3D
var _lens_mat := StandardMaterial3D.new()


static func create() -> TorchProp:
	var t := TorchProp.new()
	t.name = "Torch"
	t._build()
	return t


## Forme du corps de la lampe pour la prise (boîte : le cylindre est couché sur -Z).
static func grip_shape() -> GripShape:
	var s := GripShape.new()
	s.size = Vector3(BODY_RADIUS * 2.0, BODY_RADIUS * 2.0, BODY_LENGTH)
	return s


func _build() -> void:
	var body_mat := StandardMaterial3D.new()
	body_mat.albedo_color = Color(0.06, 0.06, 0.065)
	body_mat.roughness = 0.5
	body_mat.metallic = 0.6
	_add_cylinder(BODY_RADIUS, BODY_RADIUS, BODY_LENGTH, Vector3(0.0, 0.0, 0.0), body_mat)
	_add_cylinder(0.026, 0.019, 0.05, Vector3(0.0, 0.0, -0.1), body_mat)
	_lens_mat.albedo_color = Color(1.0, 0.95, 0.85)
	_lens_mat.emission = Color(1.0, 0.93, 0.8)
	_add_cylinder(0.022, 0.022, 0.004, Vector3(0.0, 0.0, -0.126), _lens_mat)
	tip = Node3D.new()
	tip.name = "Tip"
	tip.position = Vector3(0.0, 0.0, -0.14)
	add_child(tip)
	set_lit(false)


func set_lit(on: bool) -> void:
	_lens_mat.emission_enabled = on


func set_render(layers: int, shadow: GeometryInstance3D.ShadowCastingSetting) -> void:
	for c: Node in get_children():
		if c is MeshInstance3D:
			(c as MeshInstance3D).layers = layers
			(c as MeshInstance3D).cast_shadow = shadow


func _add_cylinder(top: float, bottom: float, h: float, pos: Vector3, mat: Material) -> void:
	var cyl := CylinderMesh.new()
	cyl.top_radius = top
	cyl.bottom_radius = bottom
	cyl.height = h
	cyl.radial_segments = 12
	cyl.rings = 1
	cyl.material = mat
	var mi := MeshInstance3D.new()
	mi.mesh = cyl
	mi.position = pos
	mi.rotation.x = -PI * 0.5  # Axe du cylindre (Y) couché sur -Z.
	add_child(mi)
