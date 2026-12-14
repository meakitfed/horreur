extends TestCase
## Monstres procéduraux, phase 1 (plus de flashs de lumière) : avec une lampe qui balaie la tête,
## l'énergie d'émission des yeux ne saute jamais d'une image à l'autre et reste sous son plafond ;
## l'exposition au cône n'a plus de bord franc ; même l'exposition « en escalier » reçue par le
## réseau (instantanés à 10 Hz) est lissée.
## Exigence « zéro flash » (14/12/2026) : aucune émission de peau, yeux à reflet faible et lent,
## rugosité plancher haute, pas de vernis sur la cornée ; et la dernière mesure à l'image des
## 20 graines d'audit (docs/monstres/captures/apres/flash.csv, mode « audit » de capture.gd)
## ne compte aucun saut attribué aux monstres.

const SEEDS: int = 30
const SECONDS: float = 5.0
const DT: float = 1.0 / 60.0
## Instantanés réseau des clients (pm_spawn_sync) : environ 10 par seconde.
const NET_PERIOD: float = 0.1
## Lampe de test (celle de la visionneuse) et balayage.
const SPOT_ANGLE: float = 21.0
const SPOT_RANGE: float = 18.0
const LAMP_POS: Vector3 = Vector3(0.0, 1.6, 6.0)
const SWEEP_DEG: float = 45.0
const SWEEP_HZ: float = 1.3
## Mesure à l'image (rendu) : headless ne rend rien, on lit le CSV de la dernière série d'audit.
const FLASH_CSV: String = "res://docs/monstres/captures/apres/flash.csv"
## Plafonds « zéro flash ».
const EYE_CAP_MAX: float = 0.3
const ROUGHNESS_FLOOR_MIN: float = 0.5


func run(tree: SceneTree) -> void:
	var t: PMLightTuning = PMLightTuning.shared()
	check(t != null, "réglages de lumière introuvables (%s)" % PMLightTuning.PATH)
	_check_cone_is_soft(t)
	_check_zero_flash_tuning(t)
	_check_rendered_audit()
	var root := Node3D.new()
	tree.root.add_child(root)
	var seen_max_exposure: float = 0.0
	for s: int in SEEDS:
		var m := ProcMonster.new()
		root.add_child(m)
		m.setup(PMGenome.from_seed(700 + s), null)
		m.audio.set_muted(true)
		check(m.body_mesh.mesh.surface_get_material(1) == m.eye_glow.material, "graine %d : matériau des yeux non branché" % (700 + s))
		seen_max_exposure = maxf(seen_max_exposure, _simulate(m, t, 700 + s, false))
		_simulate(m, t, 700 + s, true)
		m.queue_free()
	check(seen_max_exposure > 0.5, "le balayage n'éclaire jamais la tête (%.2f) : test sans effet" % seen_max_exposure)
	await tree.process_frame
	root.queue_free()


## Simule SECONDS secondes ; network = exposition échantillonnée à NET_PERIOD (marionnette).
## Renvoie l'exposition maximale vue.
func _simulate(m: ProcMonster, t: PMLightTuning, seed_id: int, network: bool) -> float:
	var tag: String = "graine %d%s" % [seed_id, " (client)" if network else ""]
	var frames: int = int(SECONDS / DT)
	var prev: float = m.eye_glow.energy
	var worst_step: float = 0.0
	var worst_energy: float = 0.0
	var max_exposure: float = 0.0
	var held: float = 0.0
	var next_net: float = 0.0
	for f: int in frames:
		var time: float = float(f) * DT
		var exposure: float = _sweep_exposure(m.head_world(), time, t)
		if network:
			if time >= next_net:
				held = exposure
				next_net += NET_PERIOD
			exposure = held
		max_exposure = maxf(max_exposure, exposure)
		m.light_exposure = exposure
		# Excitation en échelon au milieu (passage brusque en chasse).
		m.excitement = 1.0 if time > SECONDS * 0.5 else 0.0
		m.animator._process(DT)
		m._process(DT)
		var e: float = m.eye_glow.energy
		worst_step = maxf(worst_step, absf(e - prev))
		worst_energy = maxf(worst_energy, e)
		prev = e
	check(worst_step <= t.flash_max_step, "%s : saut d'émission des yeux %.3f > %.3f" % [tag, worst_step, t.flash_max_step])
	check(worst_energy <= t.eye_emission_cap + 0.0001, "%s : émission des yeux %.2f > plafond %.2f" % [tag, worst_energy, t.eye_emission_cap])
	check(is_finite(worst_energy), "%s : émission NaN" % tag)
	return max_exposure


## Lampe fixe qui balaie de part et d'autre de la tête (lacet sinusoïdal).
func _sweep_exposure(head: Vector3, time: float, t: PMLightTuning) -> float:
	var to_head: Vector3 = (head - LAMP_POS).normalized()
	var yaw: float = deg_to_rad(SWEEP_DEG) * sin(time * TAU * SWEEP_HZ)
	var axis: Vector3 = to_head.rotated(Vector3.UP, yaw).normalized()
	return PMLightExposure.cone(LAMP_POS, axis, SPOT_ANGLE, SPOT_RANGE, head, t)


## Exposition le long d'un balayage angulaire fin puis en distance : aucun saut (bord du cône doux).
func _check_cone_is_soft(t: PMLightTuning) -> void:
	var steps: int = 400
	var prev: float = PMLightExposure.cone(Vector3.ZERO, Vector3.FORWARD, SPOT_ANGLE, SPOT_RANGE, Vector3(0.0, 0.0, -5.0), t)
	check(prev > 0.9, "exposition au centre du faisceau trop faible (%.2f)" % prev)
	var worst: float = 0.0
	for i: int in range(1, steps + 1):
		var ang: float = deg_to_rad(SPOT_ANGLE * t.cone_scale * 1.2 * float(i) / float(steps))
		var p: Vector3 = Vector3(0.0, 0.0, -5.0).rotated(Vector3.UP, ang)
		var e: float = PMLightExposure.cone(Vector3.ZERO, Vector3.FORWARD, SPOT_ANGLE, SPOT_RANGE, p, t)
		worst = maxf(worst, absf(e - prev))
		prev = e
	check(worst < 0.02, "bord du cône franc : saut d'exposition %.3f" % worst)
	check(prev == 0.0, "exposition hors du cône non nulle")
	worst = 0.0
	prev = 1.0
	for i: int in range(1, steps + 1):
		var d: float = SPOT_RANGE * 1.1 * float(i) / float(steps)
		var e: float = PMLightExposure.cone(Vector3.ZERO, Vector3.FORWARD, SPOT_ANGLE, SPOT_RANGE, Vector3(0.0, 0.0, -d), t)
		worst = maxf(worst, absf(e - prev))
		prev = e
	check(worst < 0.02, "fin de portée franche : saut d'exposition %.3f" % worst)


## Réglages « zéro flash » : rien n'émet sur la peau, yeux faibles, reflets larges et doux.
func _check_zero_flash_tuning(t: PMLightTuning) -> void:
	check(t.skin_emission_cap == 0.0, "la peau émet encore (plafond %.2f)" % t.skin_emission_cap)
	check(t.skin_pulse_depth == 0.0, "la peau pulse encore (%.2f)" % t.skin_pulse_depth)
	check(t.eye_idle == 0.0, "les yeux luisent dans le noir (%.2f)" % t.eye_idle)
	check(t.eye_emission_cap <= EYE_CAP_MAX, "reflet des yeux trop fort (%.2f > %.2f)" % [t.eye_emission_cap, EYE_CAP_MAX])
	check(t.skin_roughness_min >= ROUGHNESS_FLOOR_MIN, "rugosité plancher de peau trop basse (%.2f)" % t.skin_roughness_min)
	check(t.eye_roughness >= ROUGHNESS_FLOOR_MIN, "rugosité des yeux trop basse (%.2f)" % t.eye_roughness)
	check(PMEyeTuning.shared().cornea_clearcoat == 0.0, "vernis (clearcoat) sur la cornée")
	for s: int in 8:
		var p: PMPhenotype = PMPhenotypeBuilder.build(PMGenome.from_seed(700 + s))
		var mat: ShaderMaterial = PMMaterials.make_skin(p)
		var cap: Variant = mat.get_shader_parameter(&"emission_cap")
		check(cap != null and float(cap) == 0.0, "graine %d : émission de peau non nulle" % (700 + s))


## Dernière série d'audit rendue : zéro saut attribué aux monstres, 20 graines au moins.
func _check_rendered_audit() -> void:
	var f: FileAccess = FileAccess.open(FLASH_CSV, FileAccess.READ)
	check(f != null, "mesure à l'image absente (%s) : lancer le mode audit de capture.gd" % FLASH_CSV)
	if f == null:
		return
	var rows: int = 0
	var total: int = 0
	var bad: PackedStringArray = []
	f.get_line()
	while not f.eof_reached():
		var cols: PackedStringArray = f.get_line().split(";")
		if cols.size() < 3 or not cols[0].is_valid_int():
			continue
		rows += 1
		total += cols[2].to_int()
		if cols[2].to_int() > 0:
			bad.append("%s (%s)" % [cols[0], cols[2]])
	check(rows >= 20, "mesure à l'image sur %d graines seulement (20 attendues)" % rows)
	check(total == 0, "flashs mesurés à l'image : %d saut(s), graines %s" % [total, ", ".join(bad)])
