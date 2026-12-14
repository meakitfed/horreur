extends RefCounted
## Mode « audit » des captures (phase 0 de docs/monstres/PLAN.md), dans la visionneuse :
## pour chaque graine, monstre de face (lampe), de profil (lampe), gros plan de tête (lampe), de
## face sans lampe ; mesure des flashs (lampe allumée et balayée, luminance image par image) ;
## pour les premières graines, 6 images d'une marche. Planches-contacts 4×3 en fin de série.
## Robustesse : chaque graine tourne dans une coroutine surveillée (attente explicite du monstre
## construit, délai max par graine, journal de chaque étape) ; une graine bloquée ou en erreur
## est signalée « ÉCHEC graine N » et la série continue. Le cerveau des monstres est coupé (pose
## et cadrage reproductibles) ; l'exposition à la lampe est recalculée ici à chaque image.
## Sorties dans <dossier> : planche_XX.png, planche_tete_XX.png, marche_graine_N.png,
## graines/graine_N_<vue>.png (si save_singles), flash.csv.

const AuditSettings := preload("res://tools/audit_settings.gd")
const AuditFlash := preload("res://tools/screenshots/audit_flash.gd")
const AuditSheet := preload("res://tools/screenshots/audit_sheet.gd")
const Measures := preload("res://tools/pm_audit_measures.gd")
const VIEWER_SCENE := "res://monsters/procedural/viewer/monster_viewer.tscn"
const SIZE := Vector2i(1600, 900)
## Vues des planches, dans l'ordre des lignes.
const VIEWS: Array[String] = ["face lampe", "profil lampe", "face sans lampe"]
const VIEW_FILES: Array[String] = ["face", "profil", "face_sans_lampe"]

var cap: SceneTree
var out_dir: String
var saved: PackedStringArray
var s: AuditSettings
var viewer: PMMonsterViewer
var seeds := PackedInt32Array()

var _args: PackedStringArray
var _cells: Dictionary = {}       ## graine -> Array[Image] (une par vue de VIEWS)
var _heads: Dictionary = {}       ## graine -> Image
var _labels: Dictionary = {}      ## graine -> String
var _flash_rows := PackedStringArray()
var _flash_total: int = 0
var _flash_seeds: int = 0
var _flash_worst: float = 0.0
var _failed := PackedInt32Array()
var _gen: int = 0
var _done: bool = false
var _step: String = ""
var _lamp: bool = false


func _init(p_cap: SceneTree, p_out_dir: String, p_saved: PackedStringArray, p_args: PackedStringArray) -> void:
	cap = p_cap
	out_dir = p_out_dir
	saved = p_saved
	_args = p_args


func run() -> void:
	s = AuditSettings.load_shared() as AuditSettings
	if s == null:
		print("ÉCHEC audit : réglages illisibles (%s)" % AuditSettings.PATH)
		return
	seeds = s.seeds_from(_args)
	if s.save_singles:
		DirAccess.make_dir_recursive_absolute(out_dir.path_join("graines"))
	viewer = (load(VIEWER_SCENE) as PackedScene).instantiate() as PMMonsterViewer
	cap.root.add_child(viewer)
	await _sec(1.0)
	viewer.set_process(false)  # cadrage fait ici
	viewer.ui.visible = false
	AuditFlash.freeze_room(viewer)
	print("AUDIT CAPTURES : %d graine(s) %s -> %s" % [seeds.size(), str(seeds), out_dir])
	for i: int in seeds.size():
		var seed_id: int = seeds[i]
		_gen += 1
		_done = false
		_step = "début"
		viewer.camera.flashlight.rotation = Vector3.ZERO  # au cas où la graine précédente a été abandonnée
		var t0: int = Time.get_ticks_msec()
		print("AUDIT graine %d (%d/%d) : début" % [seed_id, i + 1, seeds.size()])
		_shoot_seed.call(seed_id, i < s.walk_seeds, _gen)
		while not _done:
			if float(Time.get_ticks_msec() - t0) / 1000.0 > s.seed_timeout_s:
				print("ÉCHEC graine %d : délai de %.0f s dépassé à l'étape « %s »" % [seed_id, s.seed_timeout_s, _step])
				_failed.append(seed_id)
				break
			await cap.process_frame
		_gen += 1  # une coroutine restée en attente s'arrêtera d'elle-même
		if not _cells.has(seed_id) and not _failed.has(seed_id):
			_failed.append(seed_id)  # monstre jamais construit
		print("AUDIT graine %d : fin (%d ms)" % [seed_id, Time.get_ticks_msec() - t0])
	viewer.queue_free()
	await cap.process_frame
	await _sheets()
	_write_flash_csv()
	print("FLASH RÉSUMÉ : %d graine(s) sur %d avec des sauts, %d saut(s) au total, pire saut de case %.3f"
			% [_flash_seeds, seeds.size() - _failed.size(), _flash_total, _flash_worst])
	print("AUDIT CAPTURES : %d/%d graine(s) OK%s" % [seeds.size() - _failed.size(), seeds.size(),
			"" if _failed.is_empty() else ", échecs : " + str(_failed)])


# --------------------------------------------------------------------------- une graine

## Une graine (coroutine surveillée par run) : en cas d'échec d'une étape, le dit et rend la main.
func _shoot_seed(seed_id: int, walk: bool, my_gen: int) -> void:
	var ok: bool = await _shoot_body(seed_id, walk, my_gen)
	if my_gen != _gen:
		return  # abandonnée (délai dépassé) : run a déjà signalé l'échec
	if not ok:
		print("ÉCHEC graine %d : étape « %s » interrompue" % [seed_id, _step])
		if not _failed.has(seed_id):
			_failed.append(seed_id)
	_done = true


func _shoot_body(seed_id: int, walk: bool, my_gen: int) -> bool:
	_step = "construction"
	var m: ProcMonster = await _spawn(seed_id, my_gen)
	if m == null:
		return false
	_labels[seed_id] = "%d · %s" % [seed_id, Measures.label_of(m)]
	print("AUDIT graine %d [%s] : construit en %.1f ms" % [seed_id, Measures.label_of(m), m.build_ms])
	if not await _hold(s.spawn_settle_s, my_gen, m):
		return false
	var cells: Array[Image] = []
	var cell: Vector2i = AuditSheet.cell_size(SIZE, s.sheet_grid)
	var plan: Array[Array] = [[0.0, true], [PI * 0.5, true], [0.0, false]]
	for v: int in plan.size():
		_step = VIEWS[v]
		_aim(m, float(plan[v][0]), false)
		_lamp = bool(plan[v][1])
		if not await _hold(s.settle_s, my_gen, m):
			return false
		var img: Image = await _grab()
		if not _alive(my_gen, m):
			return false
		cells.append(AuditSheet.fit(img, cell))
		_save_single(img, "graine_%d_%s" % [seed_id, VIEW_FILES[v]])
	_cells[seed_id] = cells
	_step = "gros plan tête"
	_aim(m, 0.0, true)
	_lamp = true
	if not await _hold(s.settle_s, my_gen, m):
		return false
	var head: Image = await _grab()
	if not _alive(my_gen, m):
		return false
	_heads[seed_id] = AuditSheet.fit(head, cell)
	_save_single(head, "graine_%d_tete" % seed_id)
	_step = "flashs"
	if not await _measure_flash(seed_id, m, my_gen):
		return false
	if walk:
		_step = "marche"
		if not await _walk(seed_id, my_gen):
			return false
	return true


func _alive(my_gen: int, m: ProcMonster) -> bool:
	return my_gen == _gen and is_instance_valid(m) and m.is_inside_tree()


## Affiche la graine et attend explicitement le nouveau monstre construit (maillage posé).
func _spawn(seed_id: int, my_gen: int) -> ProcMonster:
	var before: int = 0
	if not viewer.monsters.is_empty() and is_instance_valid(viewer.monsters[0]):
		before = viewer.monsters[0].get_instance_id()
	viewer.show_genome(PMGenome.from_seed(seed_id), true)
	var t0: int = Time.get_ticks_msec()
	while true:
		if my_gen != _gen:
			return null
		if not viewer.monsters.is_empty() and is_instance_valid(viewer.monsters[0]):
			var m: ProcMonster = viewer.monsters[0]
			if m.get_instance_id() != before and m.is_inside_tree() \
					and m.spec != null and m.body_mesh != null and m.body_mesh.mesh != null:
				_calm()
				return m
		if float(Time.get_ticks_msec() - t0) / 1000.0 > s.build_timeout_s:
			print("ÉCHEC graine %d : monstre non construit après %.0f s" % [seed_id, s.build_timeout_s])
			return null
		await cap.process_frame
	return null


## Cerveaux coupés, immobiles, calmes : pose et cadrage reproductibles.
func _calm() -> void:
	for x: ProcMonster in viewer.monsters:
		if not is_instance_valid(x):
			continue
		if x.brain != null:
			x.brain.process_mode = Node.PROCESS_MODE_DISABLED
		x.desired_velocity = Vector3.ZERO
		x.velocity = Vector3.ZERO
		x.has_face_point = false
		x.frozen = false
		x.excitement = 0.0
		x.light_exposure = 0.0


## Fige (ou relance) l'animation de tous les monstres : seule la lumière varie pendant la mesure.
func _freeze_pose(on: bool) -> void:
	for x: ProcMonster in viewer.monsters:
		if not is_instance_valid(x):
			continue
		var anim: Node = x.get_node_or_null(^"Animator")
		if anim != null:
			anim.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
		x.desired_velocity = Vector3.ZERO
		x.velocity = Vector3.ZERO


## Cadre la caméra sur le corps entier (sphère englobante de spec.bounds) ou sur la tête.
## yaw_offset : 0 = de face, PI/2 = de profil.
func _aim(m: ProcMonster, yaw_offset: float, head: bool) -> void:
	var c: PMViewerCamera = viewer.camera
	var b: AABB = m.spec.bounds
	var center: Vector3 = m.pivot.global_transform * b.get_center()
	var r: float = maxf(b.size.length() * 0.5, 0.1)
	var d: float = r * s.frame_margin / sin(deg_to_rad(c.fov) * 0.5)
	if head:
		center = m.head_world()
		var hr: float = r * 0.25
		if not m.spec.heads.is_empty():
			var hb: int = m.spec.heads[0].head
			hr = maxf(maxf(m.spec.radius_a[hb], m.spec.radius_b[hb]), m.spec.bone_len(hb) * 0.5)
		d = maxf(hr * s.head_distance_factor, s.head_min_distance)
	c.target = center
	c.set(&"_focus", center)
	c.yaw = m.rotation.y + yaw_offset
	c.pitch = s.camera_pitch
	c.distance = d


## Attend seconds en gardant la lampe voulue et l'exposition des monstres à jour (cerveau coupé).
## walker : monstre poussé droit devant et suivi par la caméra. Faux si la graine est abandonnée.
func _hold(seconds: float, my_gen: int, m: ProcMonster, walker: bool = false) -> bool:
	var t0: int = Time.get_ticks_msec()
	var elapsed: float = 0.0
	while true:
		if not _alive(my_gen, m):
			return false
		_apply_lamp()
		if walker:
			m.desired_velocity = m.forward() * m.phen.speed
			var c: PMViewerCamera = viewer.camera
			var center: Vector3 = m.pivot.global_transform * m.spec.bounds.get_center()
			c.target = center
			c.set(&"_focus", center)
		# Temps du jeu (pas fixe avec --fixed-fps) ; secours en temps réel si le jeu rame.
		if elapsed >= seconds or float(Time.get_ticks_msec() - t0) / 1000.0 >= seconds * 4.0 + 2.0:
			return true
		await cap.process_frame
		elapsed += viewer.get_process_delta_time()
	return false


func _apply_lamp() -> void:
	viewer.camera.flashlight.visible = _lamp
	for x: ProcMonster in viewer.monsters:
		if is_instance_valid(x) and x.is_inside_tree():
			x.light_exposure = viewer.world.light_exposure(x.head_world()) if _lamp else 0.0


## Lampe allumée (mise en route ignorée) puis balayée ; excitation en échelon en cours de mesure.
func _measure_flash(seed_id: int, m: ProcMonster, my_gen: int) -> bool:
	var flash := AuditFlash.new(s)
	if OS.get_environment("PM_FLASH_DUMP") == "1":
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir.path_join("flash_dbg")))
		flash.dump_prefix = ProjectSettings.globalize_path(out_dir.path_join("flash_dbg/graine_%d" % seed_id))
	_aim(m, 0.0, false)
	_lamp = false
	if not await _hold(s.settle_s, my_gen, m):
		return false
	_lamp = true
	# Pose figée pendant la mesure : un membre qui bouge devant un fond clair n'est pas un flash
	# (les saccades d'animation sont mesurées à part : test_pm_locomotion, vitesse des os).
	_freeze_pose(true)
	var warm: int = int(s.flash_warmup_s * s.flash_fps)
	var count: int = int(s.flash_seconds * s.flash_fps)
	var excite_from: int = warm + int(float(count) * s.flash_excite_at)
	var lamp: SpotLight3D = viewer.camera.flashlight
	for f: int in warm + count:
		var t: float = float(f) / s.flash_fps
		lamp.rotation = Vector3(0.0, deg_to_rad(s.flash_sweep_deg) * sin(t * TAU * s.flash_sweep_hz), 0.0)
		if f == excite_from:
			for x: ProcMonster in viewer.monsters:
				if is_instance_valid(x):
					x.excitement = 1.0
		_apply_lamp()
		await cap.process_frame
		await RenderingServer.frame_post_draw
		if not _alive(my_gen, m):
			return false
		var img: Image = cap.root.get_texture().get_image()
		# Même image, monstres mats : référence « lumière seule » (voir AuditFlash.add).
		AuditFlash.set_matte(viewer, viewer.monsters, true)
		await cap.process_frame
		await RenderingServer.frame_post_draw
		AuditFlash.set_matte(viewer, viewer.monsters, false)
		if not _alive(my_gen, m):
			return false
		flash.add(img, f >= warm, cap.root.get_texture().get_image())
	lamp.rotation = Vector3.ZERO
	_freeze_pose(false)
	_calm()
	print("FLASH graine %d : sauts=%d pire=%.3f (moyenne pire=%.3f, %d images ; bruts %d)"
			% [seed_id, flash.jumps, flash.worst_cell, flash.worst_mean, flash.frames, flash.raw_jumps])
	if flash.jumps > 0:
		print("FLASH graine %d cases : %s" % [seed_id, " ".join(flash.jump_cells.slice(0, 12))])
	_flash_rows.append("%d;%s;%d;%.4f;%.4f;%d" % [seed_id, str(_labels.get(seed_id, "")).replace(";", ","),
			flash.jumps, flash.worst_cell, flash.worst_mean, flash.frames])
	_flash_total += flash.jumps
	if flash.jumps > 0:
		_flash_seeds += 1
	_flash_worst = maxf(_flash_worst, flash.worst_cell)
	return true


## Marche de profil : le monstre (reconstruit) part de walk_start_x vers +X, caméra qui suit.
func _walk(seed_id: int, my_gen: int) -> bool:
	var m: ProcMonster = await _spawn(seed_id, my_gen)
	if m == null:
		return false
	m.global_position = Vector3(s.walk_start_x, 0.0, 0.0)
	m.rotation.y = PI * 0.5  # avant (+Z local) tourné vers +X
	_aim(m, 0.0, false)
	viewer.camera.yaw = 0.0  # caméra côté +Z : le monstre passe de profil
	_lamp = true
	if not await _hold(s.walk_warmup_s, my_gen, m, true):
		return false
	var frames: Array[Image] = []
	var labels := PackedStringArray()
	var grid := Vector2i(3, maxi((s.walk_frames + 2) / 3, 1))
	var cell: Vector2i = AuditSheet.cell_size(SIZE, grid)
	for i: int in s.walk_frames:
		if not await _hold(s.walk_interval_s, my_gen, m, true):
			return false
		var img: Image = await _grab()
		if not _alive(my_gen, m):
			return false
		frames.append(AuditSheet.fit(img, cell))
		labels.append("graine %d · marche %d/%d (+%.2f s)" % [seed_id, i + 1, s.walk_frames, float(i + 1) * s.walk_interval_s])
	var sheet: Image = await AuditSheet.render(cap, SIZE, grid, frames, labels)
	_save(sheet, "marche_graine_%d" % seed_id)
	_calm()
	return true


# --------------------------------------------------------------------------- images

func _sec(t: float) -> void:
	await cap.create_timer(t, true, false, true).timeout


func _grab() -> Image:
	await cap.process_frame
	await RenderingServer.frame_post_draw
	var img: Image = cap.root.get_texture().get_image()
	if img.get_width() == SIZE.x and img.get_height() > SIZE.y:
		img.crop(SIZE.x, SIZE.y)  # La fenêtre gagne parfois 1 px de haut.
	return img


func _save(img: Image, file_name: String) -> void:
	var path: String = out_dir.path_join(file_name + ".png")
	if img.save_png(path) == OK:
		saved.append(path)
		print("capture : ", path)
	else:
		print("ÉCHEC capture impossible : ", path)


func _save_single(img: Image, file_name: String) -> void:
	if not s.save_singles:
		return
	var small: Image = img.get_region(Rect2i(Vector2i.ZERO, img.get_size()))
	var w: int = mini(s.single_width, small.get_width())
	small.resize(w, w * small.get_height() / maxi(small.get_width(), 1), Image.INTERPOLATE_LANCZOS)
	_save(small, "graines".path_join(file_name))


## Planches : une colonne par graine (vues en lignes), puis les gros plans de tête.
func _sheets() -> void:
	var g: Vector2i = s.sheet_grid
	var pages: Array[Array] = AuditSheet.view_pages(seeds, _cells, _labels, VIEWS, g)
	for i: int in pages.size():
		_save(await AuditSheet.render(cap, SIZE, g, pages[i][0], pages[i][1]), "planche_%02d" % (i + 1))
	pages = AuditSheet.single_pages(seeds, _heads, _labels, "tête", g)
	for i: int in pages.size():
		_save(await AuditSheet.render(cap, SIZE, g, pages[i][0], pages[i][1]), "planche_tete_%02d" % (i + 1))


func _write_flash_csv() -> void:
	var path: String = out_dir.path_join("flash.csv")
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		print("ÉCHEC : flash.csv impossible à écrire (%s)" % path)
		return
	f.store_line("graine;monstre;sauts;pire_case;pire_moyenne;images")
	for line: String in _flash_rows:
		f.store_line(line)
	f.close()
	print("CSV : ", path)
