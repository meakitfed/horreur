extends RefCounted
## Mesures headless d'un monstre procédural (phase 0 du plan monstres) : construction (primitives,
## sommets, triangles, os, temps), locomotion (glissement des appuis plantés, cheville loin de son
## appui, jambes hors de portée), émission des yeux sous une lampe qui balaie la tête, répétitions
## de la voix sur 60 s simulées.
## N'utilise que l'API commune au code d'origine (`main`) et à la refonte : les nouveautés (PMEyeGlow…)
## sont lues par nom (get / has_method) pour que les mêmes chiffres sortent « avant » et « après ».

const AuditSettings := preload("res://tools/audit_settings.gd")

var s: AuditSettings


func _init(settings: AuditSettings) -> void:
	s = settings


## Construit le monstre de la graine sous parent, sans traitement automatique (les mesures
## avancent le temps elles-mêmes, image par image).
func build(parent: Node, seed_id: int) -> ProcMonster:
	var m := ProcMonster.new()
	parent.add_child(m)
	m.process_mode = Node.PROCESS_MODE_DISABLED
	m.setup(PMGenome.from_seed(seed_id), null)
	return m


## Nom lisible : archétype s'il existe (refonte), sinon plan du corps.
static func label_of(m: ProcMonster) -> String:
	var ph: PMPhenotype = m.phen
	var arch: String = ""
	if ph.has_method(&"archetype_name"):
		arch = str(ph.call(&"archetype_name"))
	if arch.is_empty():
		arch = "-"
	return "%s / %s / %s" % [arch, ph.plan_name(), ph.name]


## Taille du monstre : primitives du plan de corps, sommets et triangles de tous ses maillages.
func describe(m: ProcMonster) -> Dictionary:
	var verts: int = 0
	var tris: int = 0
	var meshes: int = 0
	for n: Node in m.find_children("*", "MeshInstance3D", true, false):
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi.mesh == null:
			continue
		meshes += 1
		for si: int in mi.mesh.get_surface_count():
			var arr: Array = mi.mesh.surface_get_arrays(si)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			verts += v.size()
			if arr[Mesh.ARRAY_INDEX] is PackedInt32Array:
				var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
				tris += idx.size() / 3
			else:
				tris += v.size() / 3
	return {&"label": label_of(m), &"build_ms": m.build_ms, &"main_ms": m.main_thread_ms,
			&"prims": m.spec.prims.size(), &"bones": m.spec.bone_count(), &"verts": verts,
			&"tris": tris, &"meshes": meshes}


# --------------------------------------------------------------------------- locomotion

## Parcours de test (même scénario que tests/test_pm_locomotion.gd) : marche, arrêt brusque, virage
## sur place, sprint, arrêt.
func _drive(m: ProcMonster, t: float) -> void:
	var total: float = s.walk_seconds
	m.has_face_point = false
	var fwd: Vector3 = m.forward()
	if t < total * 0.25:
		m.desired_velocity = fwd * m.phen.speed
	elif t < total * 0.42:
		m.desired_velocity = Vector3.ZERO
	elif t < total * 0.58:
		m.desired_velocity = Vector3.ZERO
		m.has_face_point = true
		m.face_point = m.global_position + Vector3(sin(s.turn_yaw), 0.0, cos(s.turn_yaw)) * 5.0
	elif t < total * 0.87:
		m.desired_velocity = fwd * m.phen.speed * s.sprint_mult
	else:
		m.desired_velocity = Vector3.ZERO


## Glissement d'un appui planté (distance monde parcourue par le bout du pied pendant l'appui :
## max et moyenne des max par appui), cheville voulue / atteinte (max), images où au moins une
## jambe porteuse est hors de portée (demande d'appui plus loin que cuisse + tibia).
func locomotion(m: ProcMonster) -> Dictionary:
	var an: PMAnimator = m.animator
	var g: PMGait = an.gait
	var spec: PMBodySpec = m.spec
	var dt: float = 1.0 / s.sim_fps
	var frames: int = int(s.walk_seconds * s.sim_fps)
	var n: int = g.walking.size()
	var stance_tip := PackedVector3Array()
	stance_tip.resize(n)
	var stance_max := PackedFloat32Array()
	stance_max.resize(n)
	var in_stance: Array[bool] = []
	for k: int in n:
		in_stance.append(false)
	var slip_max: float = 0.0
	var slip_sum: float = 0.0
	var stances: int = 0
	var foot_err_max: float = 0.0
	var reach_frames: int = 0
	var stretch_max: float = 0.0
	for f: int in frames:
		_drive(m, float(f) * dt)
		m._process(dt)
		an._process(dt)
		if f < s.walk_skip_frames or n == 0:
			continue
		var xf: Transform3D = m.pivot.global_transform
		var inv: Transform3D = xf.affine_inverse()
		var out_of_reach: bool = false
		for k: int in n:
			if k >= g.stepping.size() or k >= g.planted.size():
				continue
			var limb: PMBodySpec.Limb = spec.limbs[g.walking[k]]
			if limb.bones.size() < 3 or limb.lengths.size() < 2:
				continue
			var b2: int = limb.bones[2]
			if g.stepping[k]:
				if in_stance[k]:
					slip_sum += stance_max[k]
					stances += 1
				in_stance[k] = false
				continue
			var tip: Vector3 = xf * (an.deltas[b2] * spec.tails_pos[b2])
			if not in_stance[k]:
				in_stance[k] = true
				stance_tip[k] = tip
				stance_max[k] = 0.0
			else:
				var slip: float = tip.distance_to(stance_tip[k])
				stance_max[k] = maxf(stance_max[k], slip)
				slip_max = maxf(slip_max, slip)
			# Cheville voulue par l'appui (même décalage qu'au repos) et cheville atteinte, repère du squelette.
			var foot_l: Vector3 = inv * g.planted[k]
			foot_l.y = 0.0
			var want: Vector3 = foot_l + (spec.heads_pos[b2] - limb.home)
			var got: Vector3 = an.deltas[b2] * spec.heads_pos[b2]
			foot_err_max = maxf(foot_err_max, want.distance_to(got))
			var hip: Vector3 = an.deltas[limb.anchor] * spec.heads_pos[limb.bones[0]]
			var reach: float = limb.lengths[0] + limb.lengths[1]
			var stretch: float = hip.distance_to(want) / maxf(reach, 1e-4)
			stretch_max = maxf(stretch_max, stretch)
			if stretch > 1.0 + s.reach_tolerance:
				out_of_reach = true
		if out_of_reach:
			reach_frames += 1
	for k: int in n:
		if in_stance[k]:
			slip_sum += stance_max[k]
			stances += 1
	return {&"legs": n, &"slip_max": slip_max, &"slip_mean": slip_sum / float(maxi(stances, 1)),
			&"stances": stances, &"foot_err_max": foot_err_max, &"reach_frames": reach_frames,
			&"stretch_max": stretch_max, &"frames": frames}


# --------------------------------------------------------------------------- émission

## Énergie d'émission courante des yeux : PMEyeGlow.energy (refonte) ou le multiplicateur du
## matériau des yeux (code d'origine).
static func eye_emission(m: ProcMonster) -> float:
	var eg: Variant = m.get(&"eye_glow")
	if eg is Object:
		var v: Variant = (eg as Object).get(&"energy")
		if v is float:
			return float(v)
	var mat: Variant = m.get(&"_eye_material")
	if mat is BaseMaterial3D:
		return (mat as BaseMaterial3D).emission_energy_multiplier
	if m.body_mesh != null and m.body_mesh.mesh != null and m.body_mesh.mesh.get_surface_count() > 1:
		var sm: Material = m.body_mesh.mesh.surface_get_material(1)
		if sm is BaseMaterial3D:
			return (sm as BaseMaterial3D).emission_energy_multiplier
	return 0.0


## Lampe de la visionneuse (caméra fixe, lacet sinusoïdal) qui balaie la tête ; l'exposition vient
## du vrai calcul du monde de la visionneuse (bord du cône d'origine ou adouci selon la version).
## Excitation en échelon au milieu. Renvoie l'émission max, le saut max par image, l'exposition max.
func emission(m: ProcMonster, parent: Node) -> Dictionary:
	var cam := PMViewerCamera.new()
	parent.add_child(cam)
	cam.process_mode = Node.PROCESS_MODE_DISABLED
	cam.flashlight.visible = true
	var w := PMViewerWorld.new()
	w.camera = cam
	cam.global_position = m.global_position + s.lamp_position
	var dt: float = 1.0 / s.sim_fps
	var frames: int = int(s.emission_seconds * s.sim_fps)
	var prev: float = eye_emission(m)
	var e_max: float = prev
	var step_max: float = 0.0
	var exp_max: float = 0.0
	for f: int in frames:
		var t: float = float(f) * dt
		var head: Vector3 = m.head_world()
		if head.distance_to(cam.global_position) > 0.05:
			cam.look_at(head, Vector3.UP)
		cam.rotate_object_local(Vector3.UP, deg_to_rad(s.emission_sweep_deg) * sin(t * TAU * s.emission_sweep_hz))
		var ex: float = w.light_exposure(head)
		exp_max = maxf(exp_max, ex)
		m.light_exposure = ex
		m.excitement = 1.0 if t > s.emission_seconds * 0.5 else 0.0
		m.desired_velocity = Vector3.ZERO
		m._process(dt)
		m.animator._process(dt)
		var e: float = eye_emission(m)
		step_max = maxf(step_max, absf(e - prev))
		e_max = maxf(e_max, e)
		prev = e
	cam.queue_free()
	m.excitement = 0.0
	m.light_exposure = 0.0
	return {&"emission_max": e_max, &"emission_step_max": step_max, &"exposure_max": exp_max}


# --------------------------------------------------------------------------- voix

## Voix sur voice_seconds simulées (banque prête) : humeurs et excitation par segments égaux.
## Compte les vocalises, celles identiques à la précédente (même flux audio), celles de même
## catégorie que la précédente, les flux distincts et la catégorie dominante.
func voice(m: ProcMonster) -> Dictionary:
	var a: PMAudio = m.audio
	var heard: Array[Array] = []
	var rec := func(kind: StringName, stream: AudioStream) -> void:
		heard.append([kind, stream])
	a.vocalized.connect(rec)
	var dt: float = 1.0 / s.sim_fps
	var frames: int = int(s.voice_seconds * s.sim_fps)
	var segs: int = maxi(mini(s.voice_moods.size(), s.voice_excitement.size()), 1)
	var seg_frames: int = maxi(frames / segs, 1)
	var has_mood: bool = a.has_method(&"set_mood")
	for f: int in frames:
		var seg: int = mini(f / seg_frames, segs - 1)
		if f % seg_frames == 0:
			if has_mood and seg < s.voice_moods.size():
				a.call(&"set_mood", StringName(s.voice_moods[seg]))
			if seg < s.voice_excitement.size():
				m.excitement = s.voice_excitement[seg]
				a.set_excitement(m.excitement)
		a._process(dt)
	a.vocalized.disconnect(rec)
	a.set_muted(true)  # libère aussi la place de voix comptée (refonte : limite globale)
	m.excitement = 0.0
	var same_stream: int = 0
	var same_kind: int = 0
	var streams: Dictionary = {}
	var kinds: Dictionary = {}
	for i: int in heard.size():
		var kind: StringName = heard[i][0]
		var st: AudioStream = heard[i][1]
		kinds[kind] = int(kinds.get(kind, 0)) + 1
		if st != null:
			streams[st.get_instance_id()] = true
		if i > 0:
			var pk: StringName = heard[i - 1][0]
			var ps: AudioStream = heard[i - 1][1]
			if pk == kind:
				same_kind += 1
			if ps != null and ps == st:
				same_stream += 1
	var top: StringName = &"-"
	var top_n: int = 0
	for k: StringName in kinds:
		if int(kinds[k]) > top_n:
			top_n = int(kinds[k])
			top = k
	return {&"vocal_count": heard.size(), &"same_stream": same_stream, &"same_kind": same_kind,
			&"distinct_streams": streams.size(), &"distinct_kinds": kinds.size(), &"top_kind": top,
			&"top_share": float(top_n) / float(maxi(heard.size(), 1))}
