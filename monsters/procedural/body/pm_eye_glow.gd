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
