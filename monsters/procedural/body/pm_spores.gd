class_name PMSpores
extends RefCounted
## Combo Sporulant : nuage de spores qui monte lentement du corps.


static func make(p: PMPhenotype, spec: PMBodySpec) -> CPUParticles3D:
	var parts := CPUParticles3D.new()
	parts.name = &"Spores"
	parts.amount = 40
	parts.lifetime = 4.0
	parts.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	parts.emission_box_extents = spec.bounds.size * 0.4
	parts.position = spec.bounds.get_center()
	parts.direction = Vector3.UP
	parts.spread = 60.0
	parts.gravity = Vector3(0.0, 0.05, 0.0)
	parts.initial_velocity_min = 0.02
	parts.initial_velocity_max = 0.12
	parts.scale_amount_min = 0.5
	parts.scale_amount_max = 1.5
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.02 * p.scale
	var mat := StandardMaterial3D.new()
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.7, 0.8, 0.5, 0.55)
	quad.material = mat
	parts.mesh = quad
	return parts
