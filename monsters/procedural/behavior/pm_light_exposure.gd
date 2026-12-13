class_name PMLightExposure
extends RefCounted
## Exposition d'un point au faisceau d'une lampe (0 = noir, 1 = plein faisceau), sans bord franc :
## extinction douce (smoothstep) au bord du cône et en fin de portée. Partagé par le monde du jeu
## (PMGameWorld) et les tests, pour que les yeux ne s'allument plus d'un coup à chaque balayage.


## light_pos / axis : position et direction (normalisée) du faisceau ; spot_angle en degrés.
static func cone(light_pos: Vector3, axis: Vector3, spot_angle: float, spot_range: float,
		point: Vector3, t: PMLightTuning = null) -> float:
	var tuning: PMLightTuning = t if t != null else PMLightTuning.shared()
	var to: Vector3 = point - light_pos
	var dist: float = to.length()
	if dist < 0.01 or spot_range <= 0.0 or dist >= spot_range:
		return 0.0
	var cone_deg: float = spot_angle * tuning.cone_scale
	if cone_deg <= 0.0:
		return 0.0
	var a: float = rad_to_deg(axis.angle_to(to / dist)) / cone_deg
	if a >= 1.0:
		return 0.0
	var angular: float = 1.0 - smoothstep(1.0 - tuning.cone_soft_edge, 1.0, a)
	var reach: float = 1.0 - smoothstep(tuning.cone_full_range, 1.0, dist / spot_range)
	return clampf(angular * reach, 0.0, 1.0)


## Même calcul pour un SpotLight3D de la scène (0 si éteinte ou invisible).
static func of_spot(light: SpotLight3D, point: Vector3, t: PMLightTuning = null) -> float:
	if light == null or not light.is_visible_in_tree() or light.light_energy < 0.05:
		return 0.0
	return cone(light.global_position, -light.global_transform.basis.z.normalized(),
			light.spot_angle, light.spot_range, point, t)
