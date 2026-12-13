extends TestCase
## Monstres procéduraux, phase 5 (matières) : chaque matière se charge et respecte ses bornes,
## le shader de peau connaît tous ses paramètres, les matériaux posés sur une scène ne produisent
## pas d'erreur, la cavité du maillage est neutre ou dans 0..1, les yeux portent leur direction
## locale et leur pupille se contracte sans saut sous la lampe.

const SEEDS: int = 200
const DT: float = 1.0 / 60.0
## Variation maximale de l'ouverture de la pupille d'une image à l'autre.
const PUPIL_MAX_STEP: float = 0.08


func run(tree: SceneTree) -> void:
	var light: PMLightTuning = PMLightTuning.shared()
	_check_presets(light)
	_check_shader_uniforms()
	_check_monster_materials(light)
	_check_buffers()
	_check_eyes()
	await _check_in_scene(tree)


func _check_presets(light: PMLightTuning) -> void:
	var seen := {}
	for s: PMSkinPreset in PMSkinRegistry.LIST:
		check(s != null, "matière nulle dans PMSkinRegistry.LIST")
		if s == null:
			continue
		check(not seen.has(s.id), "matière en double : %s" % s.id)
		seen[s.id] = true
		for problem: String in s.validate(light):
			check(false, "matière %s : %s" % [s.id, problem])
		check(s.resource_path.get_file().get_basename() == String(s.id), "matière %s : fichier %s mal nommé" % [s.id, s.resource_path])
	for id: String in PMArchetype.SKIN_IDS:
		check(PMSkinRegistry.get_by_id(StringName(id)) != null, "pas de matière pour l'id « %s »" % id)
	for k: int in PMGeneTable.SKIN_NAMES.size():
		check(PMSkinRegistry.for_kind(k).id == StringName(PMArchetype.SKIN_IDS[k]), "SkinKind %d : mauvaise matière" % k)
	check(PMEyeTuning.shared() != null, "réglages des yeux introuvables (%s)" % PMEyeTuning.PATH)


## Tous les paramètres posés par les scripts existent dans les shaders (sinon : faute de frappe,
## ou shader qui ne compile pas). Le rendu factice du mode headless peut ne pas analyser les shaders.
func _check_shader_uniforms() -> void:
	var skin: Array[StringName] = _uniforms(PMMaterials.SKIN_SHADER)
	var eyes: Array[StringName] = _uniforms(PMEyeGlow.EYE_SHADER)
	if skin.is_empty() or eyes.is_empty():
		print("  (uniformes des shaders indisponibles ici : compilation vérifiée seulement par la scène)")
		return
	var wanted: PackedStringArray = PMSkinPreset.SHADER_PARAMS.duplicate()
	wanted.append_array(["relief_depth", "rim", "material_emission_cap", "use_detail_tex", "detail_tex",
			"base_color", "dark_color", "veins", "spots", "wetness", "translucency", "blood", "inner_glow",
			"glow_color", "pattern_scale", "seed_offset", "roughness_min", "specular_aa", "emission_cap",
			"pulse_hz", "pulse_depth"])
	for n: String in wanted:
		check(skin.has(StringName(n)), "pm_skin.gdshader : uniforme « %s » absent" % n)
	for n: String in ["albedo_color", "eye_color", "idle_energy", "reflect_energy", "sharpness", "emission_cap",
			"eye_roughness", "eye_specular", "specular_aa", "sclera_color", "sclera_veins", "iris_radius",
			"iris_ring", "iris_fibers", "pupil_size", "pupil_dilate", "pupil_dilate_height", "pupil_open",
			"glow_pupil", "glow_iris", "glow_sclera", "cornea_clearcoat", "cornea_roughness", "seed_offset"]:
		check(eyes.has(StringName(n)), "pm_eyes.gdshader : uniforme « %s » absent" % n)


func _uniforms(sh: Shader) -> Array[StringName]:
	var out: Array[StringName] = []
	for u: Dictionary in sh.get_shader_uniform_list():
		out.append(StringName(str(u.get("name", ""))))
	return out


## Les matériaux des monstres reprennent leur matière, et les plafonds anti-flash tiennent.
func _check_monster_materials(light: PMLightTuning) -> void:
	var counts := {}
	for s: int in SEEDS:
		var p: PMPhenotype = PMPhenotypeBuilder.build(PMGenome.from_seed(s))
		var preset: PMSkinPreset = PMMaterials.skin_preset(p)
		counts[preset.id] = int(counts.get(preset.id, 0)) + 1
		var mat: ShaderMaterial = PMMaterials.make_skin(p)
		var tag: String = "graine %d (%s)" % [s, preset.id]
		check(is_equal_approx(_f(mat, &"roughness"), preset.roughness), "%s : rugosité non recopiée" % tag)
		check(is_equal_approx(_f(mat, &"relief_depth"), preset.relief_depth * maxf(p.scale, 0.1)), "%s : relief non mis à l'échelle" % tag)
		check(_f(mat, &"emission_cap") <= light.skin_emission_cap + 0.0001, "%s : plafond d'émission dépassé" % tag)
		check(_f(mat, &"material_emission_cap") <= light.skin_emission_cap + 0.0001, "%s : émission de matière trop forte" % tag)
		check(_f(mat, &"roughness_min") >= light.skin_roughness_min - 0.0001, "%s : rugosité plancher perdue" % tag)
	print("  matières sur %d graines : %s" % [SEEDS, str(counts)])
	check(counts.size() >= 4, "trop peu de matières différentes (%d)" % counts.size())


func _f(mat: ShaderMaterial, name: StringName) -> float:
	var v: Variant = mat.get_shader_parameter(name)
	return float(v) if v is float or v is int else NAN


## Peau : cavité (COLOR.a) dans 0..1 ; yeux : COLOR.rgb = direction unitaire, avec un avant (z ≈ 1).
func _check_buffers() -> void:
	for s: int in 30:
		var p: PMPhenotype = PMPhenotypeBuilder.build(PMGenome.from_seed(s))
		var bufs: Array[PMMeshBuilder.Buf] = PMMeshBuilder.build_buffers(PMBodyPlanner.build(p))
		var bad_cav: int = 0
		for c: Color in bufs[0].colors:
			if c.a < 0.0 or c.a > 1.0 or is_nan(c.a):
				bad_cav += 1
		check(bad_cav == 0, "graine %d : %d sommets avec une cavité hors 0..1" % [s, bad_cav])
		if bufs[1].colors.is_empty():
			continue
		var bad_dir: int = 0
		var front: int = 0
		for c: Color in bufs[1].colors:
			var d := Vector3(c.r * 2.0 - 1.0, c.g * 2.0 - 1.0, c.b * 2.0 - 1.0)
			if absf(d.length() - 1.0) > 0.06:
				bad_dir += 1
			if d.z > 0.9:
				front += 1
		check(bad_dir == 0, "graine %d : %d sommets d'œil sans direction unitaire" % [s, bad_dir])
		check(front > 0, "graine %d : aucun sommet d'œil face au regard (pupille invisible)" % s)


## Pupille : fentes et rondes existent ; sous la lampe elle se contracte, sans saut.
func _check_eyes() -> void:
	var slits: int = 0
	for s: int in SEEDS:
		var p: PMPhenotype = PMPhenotypeBuilder.build(PMGenome.from_seed(s))
		var eg := PMEyeGlow.new(p)
		if eg.slit:
			slits += 1
		check(eg.slit == PMEyeGlow.new(p).slit, "graine %d : forme de pupille non déterministe" % s)
		if s >= 20:
			continue
		var prev: float = eg.pupil_open
		var worst: float = 0.0
		for f: int in 180:
			eg.update(DT, 1.0 if f < 120 else 0.0, 0.0)
			worst = maxf(worst, absf(eg.pupil_open - prev))
			prev = eg.pupil_open
			if f == 119:
				check(eg.pupil_open < 0.6, "graine %d : la pupille ne se contracte pas sous la lampe (%.2f)" % [s, eg.pupil_open])
		check(worst <= PUPIL_MAX_STEP, "graine %d : saut de pupille %.3f par image" % [s, worst])
	print("  pupilles fendues : %d / %d" % [slits, SEEDS])
	check(slits > 0 and slits < SEEDS, "toutes les pupilles ont la même forme (%d fentes)" % slits)


## Chaque matière (et les yeux) appliquée sur un maillage dans la scène : aucune erreur attendue
## dans la sortie (filtrer « ERROR »).
func _check_in_scene(tree: SceneTree) -> void:
	var root := Node3D.new()
	tree.root.add_child(root)
	var p: PMPhenotype = PMPhenotypeBuilder.build(PMGenome.from_seed(1))
	for k: int in PMArchetype.SKIN_IDS.size():
		p.skin_type = k
		var mi := MeshInstance3D.new()
		var sphere := SphereMesh.new()
		sphere.material = PMMaterials.make_skin(p)
		mi.mesh = sphere
		mi.position = Vector3(float(k) * 1.5, 0.0, 0.0)
		root.add_child(mi)
	var eye := MeshInstance3D.new()
	var ball := SphereMesh.new()
	ball.material = PMMaterials.make_eyes(p).material
	eye.mesh = ball
	root.add_child(eye)
	await tree.process_frame
	await tree.process_frame
	root.queue_free()
	await tree.process_frame
