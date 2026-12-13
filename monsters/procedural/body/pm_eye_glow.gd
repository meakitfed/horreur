class_name PMEyeGlow
extends RefCounted
## Reflet des yeux d'un monstre procédural (type tapetum) : le niveau suit l'exposition à la lampe
## et l'excitation par un ressort amorti critique, avec une vitesse de variation bornée. Plus aucun
## saut d'une image à l'autre, chez l'hôte comme chez les clients (l'exposition reçue par le réseau
## en escalier est lissée ici, puisque chaque machine appelle update() à chaque image).

const EYE_SHADER := preload("res://monsters/procedural/body/pm_eyes.gdshader")

var tuning: PMLightTuning
var material: ShaderMaterial
## Niveau lissé du reflet (0..1) et sa vitesse.
var level: float = 0.0
var level_speed: float = 0.0
## Énergie d'émission courante (lueur propre + reflet de face), bornée par eye_emission_cap.
var energy: float = 0.0

## Aspect (phase 5) : iris, pupille ronde ou fendue ; ouverture de la pupille (1 = dilatée).
var style: PMEyeTuning
var slit: bool = false
var pupil_open: float = 1.0

var _reflect_max: float = 0.0


func _init(p: PMPhenotype, t: PMLightTuning = null) -> void:
	tuning = t if t != null else PMLightTuning.shared()
	var gene: float = p.genome.get_gene(&"eye_glow") if p.genome != null else 1.0
	_reflect_max = tuning.eye_reflect_max * lerpf(tuning.eye_gene_min_factor, 1.0, clampf(gene, 0.0, 1.0))
	material = ShaderMaterial.new()
	material.shader = EYE_SHADER
	material.set_shader_parameter(&"albedo_color", p.eye_color.darkened(0.6))
	material.set_shader_parameter(&"eye_color", p.eye_color)
	material.set_shader_parameter(&"idle_energy", tuning.eye_idle)
	material.set_shader_parameter(&"sharpness", tuning.eye_reflect_sharpness)
	material.set_shader_parameter(&"emission_cap", tuning.eye_emission_cap)
	material.set_shader_parameter(&"eye_roughness", tuning.eye_roughness)
	material.set_shader_parameter(&"eye_specular", tuning.eye_specular)
	material.set_shader_parameter(&"specular_aa", tuning.skin_specular_aa)
	_apply_style(p)
	energy = _energy_for(0.0)
	_apply()


## À chaque image : exposition à la lampe (0..1) et excitation (0..1) visées.
func update(delta: float, exposure: float, excitement: float) -> void:
	var target: float = clampf(clampf(exposure, 0.0, 1.0) + clampf(excitement, 0.0, 1.0) * tuning.eye_excitement_weight, 0.0, 1.0)
	var before: float = energy
	var remaining: float = maxf(delta, 0.0)
	# Ressort amorti critique, intégré par petits pas (stable même si une image est longue).
	while remaining > 0.0:
		var dt: float = minf(remaining, tuning.eye_max_dt)
		remaining -= dt
		var w: float = tuning.eye_spring
		level_speed += (w * w * (target - level) - 2.0 * w * level_speed) * dt
		level = clampf(level + level_speed * dt, 0.0, 1.0)
	# Vitesse de variation bornée : garantie contre tout saut, quels que soient les réglages.
	var wanted: float = _energy_for(level)
	energy = move_toward(before, wanted, tuning.eye_max_rate * maxf(delta, 0.0))
	_apply()


func _energy_for(l: float) -> float:
	return minf(tuning.eye_idle + l * _reflect_max, tuning.eye_emission_cap)


func _apply() -> void:
	# Le shader ajoute la lueur propre ; on lui passe seulement la part « reflet ».
	material.set_shader_parameter(&"reflect_energy", maxf(energy - tuning.eye_idle, 0.0))
	# La pupille suit le niveau lissé (ressort) : elle se contracte sous la lampe, sans saut.
	pupil_open = clampf(1.0 - level * style.constrict_by_light, 0.0, 1.0)
	material.set_shader_parameter(&"pupil_open", pupil_open)


## Sclère, iris, forme de pupille (déterministe par la graine), cornée : PMEyeTuning.
func _apply_style(p: PMPhenotype) -> void:
	style = PMEyeTuning.shared()
	var seed_id: int = p.genome.seed_id if p.genome != null else 0
	slit = style.is_slit(seed_id)
	var m: ShaderMaterial = material
	m.set_shader_parameter(&"sclera_color", style.sclera_color)
	m.set_shader_parameter(&"sclera_veins", style.sclera_veins)
	m.set_shader_parameter(&"iris_radius", style.iris_radius)
	m.set_shader_parameter(&"iris_ring", style.iris_ring)
	m.set_shader_parameter(&"iris_fibers", style.iris_fibers)
	var size := Vector2(style.slit_width, style.slit_height) if slit else Vector2.ONE * style.round_radius
	m.set_shader_parameter(&"pupil_size", size)
	m.set_shader_parameter(&"pupil_dilate", style.dilate_max)
	m.set_shader_parameter(&"pupil_dilate_height", 0.0 if slit else 1.0)
	m.set_shader_parameter(&"glow_pupil", style.glow_pupil)
	m.set_shader_parameter(&"glow_iris", style.glow_iris)
	m.set_shader_parameter(&"glow_sclera", style.glow_sclera)
	m.set_shader_parameter(&"cornea_clearcoat", style.cornea_clearcoat)
	m.set_shader_parameter(&"cornea_roughness", style.cornea_roughness)
	m.set_shader_parameter(&"seed_offset", float(seed_id % 997) * 0.37)
