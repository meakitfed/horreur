class_name PMMaterials
extends RefCounted
## Matériaux d'un monstre procédural : peau (shader partagé, paramètres par monstre) et yeux.

const SKIN_SHADER := preload("res://monsters/procedural/body/pm_skin.gdshader")


static func make_skin(p: PMPhenotype) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SKIN_SHADER
	mat.set_shader_parameter(&"base_color", p.skin_color)
	mat.set_shader_parameter(&"dark_color", p.skin_dark)
	mat.set_shader_parameter(&"skin_type", p.skin_type)
	mat.set_shader_parameter(&"veins", p.veins)
	mat.set_shader_parameter(&"spots", p.spots)
	mat.set_shader_parameter(&"wetness", p.wetness * 0.8)
	mat.set_shader_parameter(&"translucency", p.translucency)
	mat.set_shader_parameter(&"blood", p.blood)
	mat.set_shader_parameter(&"inner_glow", 1.0 if p.has_fx(&"lantern") else 0.0)
	mat.set_shader_parameter(&"glow_color", p.eye_color)
	mat.set_shader_parameter(&"pattern_scale", 1.0 / maxf(p.scale, 0.3))
	mat.set_shader_parameter(&"seed_offset", float(p.genome.seed_id % 997) * 0.37)
	return mat


static func make_eyes(p: PMPhenotype) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = p.eye_color.darkened(0.6)
	mat.emission_enabled = true
	mat.emission = p.eye_color
	mat.emission_energy_multiplier = p.eye_glow
	mat.roughness = 0.08
	mat.metallic_specular = 0.9
	return mat
