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
	# Anti-flash (PMLightTuning) : rugosité plancher, liseré selon la matière, émission bornée et lente.
	var t: PMLightTuning = PMLightTuning.shared()
	mat.set_shader_parameter(&"roughness_min", t.skin_roughness_min)
	mat.set_shader_parameter(&"specular_aa", t.skin_specular_aa)
	mat.set_shader_parameter(&"rim", t.rim_for(p.skin_type))
	mat.set_shader_parameter(&"emission_cap", t.skin_emission_cap)
	mat.set_shader_parameter(&"pulse_hz", t.skin_pulse_hz)
	mat.set_shader_parameter(&"pulse_depth", t.skin_pulse_depth)
	return mat


## Yeux : reflet tapetum lissé (shader pm_eyes + PMEyeGlow, à mettre à jour à chaque image).
static func make_eyes(p: PMPhenotype) -> PMEyeGlow:
	return PMEyeGlow.new(p)
