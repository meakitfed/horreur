extends SceneTree
## Audit chiffré des monstres procéduraux (phase 0 de docs/monstres/PLAN.md), headless, sans rendu.
## Pour chaque graine : construction (primitives, sommets, triangles, os, temps), glissement des
## pieds plantés, cheville loin de son appui, jambes hors de portée, émission des yeux (max et saut
## max par image) sous une lampe qui balaie, vocalises identiques consécutives sur 60 s simulées.
## Usage :
##   godot --headless --path . --fixed-fps 60 -s res://tools/pm_audit.gd -- [fichier.csv] [graines…]
## Sans graine : la liste de tools/audit_settings.tres (20 graines). Une ligne par graine et par
## famille de mesures (« AUDIT / PIEDS / EMISSION / VOIX graine N : … »), puis « RÉSUMÉ ».
## Robuste : délai max par graine (une graine bloquée ou en erreur est signalée « ÉCHEC graine N »
## et on passe à la suivante), journal de chaque étape.

const AuditSettings := preload("res://tools/audit_settings.gd")
const Measures := preload("res://tools/pm_audit_measures.gd")
const COLUMNS: Array[StringName] = [&"seed", &"label", &"build_ms", &"main_ms", &"prims", &"bones",
		&"verts", &"tris", &"meshes", &"legs", &"slip_max", &"slip_mean", &"stances", &"foot_err_max",
		&"reach_frames", &"stretch_max", &"emission_max", &"emission_step_max", &"exposure_max",
		&"vocal_count", &"same_stream", &"same_kind", &"distinct_streams", &"distinct_kinds",
		&"top_kind", &"top_share", &"status"]

var settings: AuditSettings
var measures: Measures
var rows: Array[Dictionary] = []
var csv_path: String = ""
## Graine en cours : génération (une coroutine abandonnée ne touche plus à rien), étape, fin.
var _gen: int = 0
var _step: String = ""
var _done: bool = false
var _row: Dictionary = {}
var _stage: Node3D


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	settings = AuditSettings.load_shared() as AuditSettings
	if settings == null:
		print("ÉCHEC : réglages d'audit illisibles (%s)" % AuditSettings.PATH)
		quit(1)
		return
	measures = Measures.new(settings)
	var args: PackedStringArray = OS.get_cmdline_user_args()
	for a: String in args:
		if a.ends_with(".csv"):
			csv_path = a
	var seeds: PackedInt32Array = settings.seeds_from(args)
	print("AUDIT : %d graine(s) %s" % [seeds.size(), str(seeds)])
	var failed: PackedInt32Array = []
	for seed_id: int in seeds:
		await process_frame
		_stage = Node3D.new()
		_stage.name = &"AuditStage"
		root.add_child(_stage)
		_gen += 1
		_done = false
		_step = "début"
		_row = {&"seed": seed_id, &"status": "ok"}
		var t0: int = Time.get_ticks_msec()
		_measure_seed.call(seed_id, _gen)
		while not _done:
			if float(Time.get_ticks_msec() - t0) / 1000.0 > settings.seed_timeout_s:
				print("ÉCHEC graine %d : délai de %.0f s dépassé à l'étape « %s »" % [seed_id, settings.seed_timeout_s, _step])
				_row[&"status"] = "délai (%s)" % _step
				break
			await process_frame
		_gen += 1  # la coroutine éventuellement restée en attente s'arrêtera d'elle-même
		if str(_row[&"status"]) != "ok":
			failed.append(seed_id)
		rows.append(_row)
		_stage.queue_free()
		_stage = null
		print("AUDIT graine %d : terminé en %d ms (%s)" % [seed_id, Time.get_ticks_msec() - t0, _row[&"status"]])
	await process_frame
	_summary(seeds.size(), failed)
	if not csv_path.is_empty():
		_write_csv()
	quit(0 if failed.is_empty() else 1)


## Mesures d'une graine (coroutine surveillée par _run) ; my_gen périmé = abandon silencieux.
func _measure_seed(seed_id: int, my_gen: int) -> void:
	_step = "construction"
	var m: ProcMonster = measures.build(_stage, seed_id)
	if m == null or m.spec == null or m.body_mesh == null or m.body_mesh.mesh == null:
		print("ÉCHEC graine %d : monstre non construit" % seed_id)
		_row[&"status"] = "construction"
		_done = true
		return
	_row.merge(measures.describe(m), true)
	print("AUDIT graine %d [%s] : construction %.1f ms (fil principal %.1f), primitives %d, os %d, sommets %d, triangles %d, maillages %d"
			% [seed_id, _row[&"label"], _row[&"build_ms"], _row[&"main_ms"], _row[&"prims"], _row[&"bones"],
			_row[&"verts"], _row[&"tris"], _row[&"meshes"]])
	_step = "banque de voix"
	var t0: int = Time.get_ticks_msec()
	while not m.audio.is_ready():
		m.audio._process(0.0)  # récupère la banque quand le fil de travail a fini
		if float(Time.get_ticks_msec() - t0) / 1000.0 > settings.bank_timeout_s:
			print("ÉCHEC graine %d : banque de voix pas prête après %.0f s" % [seed_id, settings.bank_timeout_s])
			_row[&"status"] = "banque de voix"
			break
		await process_frame
		if my_gen != _gen:
			return
	_step = "locomotion"
	_row.merge(measures.locomotion(m), true)
	print("PIEDS graine %d : jambes %d, glissement max %.4f m, moyen %.4f m (%d appuis), cheville/appui max %.4f m, hors portée %d/%d images (extension max %.3f)"
			% [seed_id, _row[&"legs"], _row[&"slip_max"], _row[&"slip_mean"], _row[&"stances"],
			_row[&"foot_err_max"], _row[&"reach_frames"], _row[&"frames"], _row[&"stretch_max"]])
	_step = "émission"
	_row.merge(measures.emission(m, _stage), true)
	print("EMISSION graine %d : max %.3f, saut max %.4f /image (exposition max %.2f)"
			% [seed_id, _row[&"emission_max"], _row[&"emission_step_max"], _row[&"exposure_max"]])
	if m.audio.is_ready():
		_step = "voix"
		_row.merge(measures.voice(m), true)
		print("VOIX graine %d : vocalises %d, identiques consécutives %d, même catégorie consécutive %d, flux distincts %d, catégories %d, dominante %s (%.0f %%)"
				% [seed_id, _row[&"vocal_count"], _row[&"same_stream"], _row[&"same_kind"],
				_row[&"distinct_streams"], _row[&"distinct_kinds"], _row[&"top_kind"], float(_row[&"top_share"]) * 100.0])
	_step = "fin"
	if my_gen == _gen:
		_done = true


func _num(r: Dictionary, key: StringName) -> float:
	var v: Variant = r.get(key, 0.0)
	return float(v) if (v is float or v is int) else 0.0


func _summary(total: int, failed: PackedInt32Array) -> void:
	var keys: Array[StringName] = [&"build_ms", &"main_ms", &"prims", &"bones", &"verts", &"tris",
			&"slip_max", &"slip_mean", &"foot_err_max", &"reach_frames", &"stretch_max",
			&"emission_max", &"emission_step_max", &"vocal_count", &"same_stream", &"same_kind",
			&"distinct_streams", &"top_share"]
	print("RÉSUMÉ : %d/%d graine(s) mesurée(s)%s" % [total - failed.size(), total,
			"" if failed.is_empty() else ", échecs : " + str(failed)])
	for key: StringName in keys:
		var vals := PackedFloat32Array()
		for r: Dictionary in rows:
			if r.has(key):
				vals.append(_num(r, key))
		if vals.is_empty():
			continue
		vals.sort()
		var sum: float = 0.0
		for v: float in vals:
			sum += v
		print("RÉSUMÉ %s : moyenne %.4f, médiane %.4f, max %.4f (n=%d)"
				% [key, sum / float(vals.size()), vals[vals.size() / 2], vals[vals.size() - 1], vals.size()])


func _write_csv() -> void:
	var path: String = csv_path
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		print("ÉCHEC : CSV impossible à écrire (%s, %d)" % [path, FileAccess.get_open_error()])
		return
	var head := PackedStringArray()
	for c: StringName in COLUMNS:
		head.append(String(c))
	f.store_line(";".join(head))
	for r: Dictionary in rows:
		var cells := PackedStringArray()
		for c: StringName in COLUMNS:
			cells.append(str(r.get(c, "")).replace(";", ","))
		f.store_line(";".join(cells))
	f.close()
	print("CSV : ", ProjectSettings.globalize_path(path))
