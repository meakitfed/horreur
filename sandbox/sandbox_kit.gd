class_name SandboxKit
extends RefCounted
## Éléments de construction du bac à sable : blocs, vitres, textes, lampes. Matériaux partagés par couleur.

const LIGHTS := &"sandbox_light"
const TEXT_COLOR := Color(0.96, 0.95, 0.9)
## Pixels de police par hauteur de ligne : texte net de près.
const FONT_PX := 72

var tuning: SandboxTuning
var _materials: Dictionary[Color, StandardMaterial3D] = {}


func _init(p_tuning: SandboxTuning) -> void:
	tuning = p_tuning


func material(color: Color) -> StandardMaterial3D:
	if not _materials.has(color):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = 0.85
		if color.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.05
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_materials[color] = m
	return _materials[color]


## Bloc plein : maillage et collision (couche 1, vue et pas arrêtés).
func block(parent: Node, size: Vector3, center: Vector3, color: Color, surface: StringName = &"stone") -> StaticBody3D:
	var body := StaticBody3D.new()
	fill(body, size, color)
	body.set_meta(&"surface", surface)
	body.position = center
	parent.add_child(body)
	return body


## Donne à un corps la forme et l'aspect d'une boîte centrée sur lui.
func fill(body: CollisionObject3D, size: Vector3, color: Color) -> void:
	body.add_child(slab(size, Vector3.ZERO, color))
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)


## Boîte sans collision.
func slab(size: Vector3, center: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material(color)
	mi.position = center
	if color.a < 1.0:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## Texte de `height` m par ligne, tourné vers +Z ; width : largeur (m) avant retour à la ligne (0 : aucun).
func label(parent: Node, text: String, at: Vector3, height: float, width: float = 0.0, color: Color = TEXT_COLOR) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = FONT_PX
	l.pixel_size = height / FONT_PX
	l.outline_size = 14
	l.modulate = color
	l.outline_modulate = Color(0.02, 0.02, 0.02)
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if width > 0.0:
		l.width = width / l.pixel_size
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.position = at
	parent.add_child(l)
	return l


func light(parent: Node, at: Vector3) -> void:
	var o := OmniLight3D.new()
	o.light_energy = tuning.light_energy
	o.light_color = tuning.light_color
	o.omni_range = tuning.light_range
	o.light_volumetric_fog_energy = 0.1
	o.position = at
	o.add_to_group(LIGHTS)
	parent.add_child(o)
	parent.add_child(slab(Vector3(0.7, 0.05, 0.25), at + Vector3.UP * 0.1, Color(0.9, 0.88, 0.8)))
