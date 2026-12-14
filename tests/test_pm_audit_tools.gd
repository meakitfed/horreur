extends TestCase
## Outils d'audit des monstres (phase 0 du plan monstres) : les scripts compilent, les réglages se
## lisent, les mesures headless de tools/pm_audit.gd tournent sur 2 graines (durées raccourcies)
## avec des valeurs finies, et la mesure de luminance des captures détecte bien un flash.

const AuditSettings := preload("res://tools/audit_settings.gd")
const Measures := preload("res://tools/pm_audit_measures.gd")
const AuditFlash := preload("res://tools/screenshots/audit_flash.gd")
const SCRIPTS: Array[String] = ["res://tools/pm_audit.gd", "res://tools/screenshots/capture.gd",
		"res://tools/screenshots/monster_audit_shots.gd", "res://tools/screenshots/audit_sheet.gd"]
const SEEDS: Array[int] = [1000, 1001]


func run(tree: SceneTree) -> void:
	for path: String in SCRIPTS:
		var sc: GDScript = load(path) as GDScript
		check(sc != null and sc.can_instantiate(), "script d'audit non compilé : " + path)
	var st: AuditSettings = AuditSettings.load_shared() as AuditSettings
	check(st != null, "réglages d'audit illisibles : " + AuditSettings.PATH)
	if st == null:
		return
	check(st.seeds_from(PackedStringArray()).size() == st.count, "liste de graines par défaut incorrecte")
	check(st.seeds_from(PackedStringArray(["a.csv", "7", "9"])) == PackedInt32Array([7, 9]),
			"graines de la ligne de commande mal lues")
	_check_flash(st)
	var s: AuditSettings = st.duplicate() as AuditSettings
	s.walk_seconds = 1.5
	s.emission_seconds = 1.0
	s.voice_seconds = 6.0
	var me := Measures.new(s)
	var root := Node3D.new()
	tree.root.add_child(root)
	for seed_id: int in SEEDS:
		var tag: String = "graine %d" % seed_id
		var m: ProcMonster = me.build(root, seed_id)
		check(m != null and m.spec != null, tag + " : monstre non construit")
		if m == null or m.spec == null:
			continue
		var d: Dictionary = me.describe(m)
		check(int(d[&"verts"]) > 0 and int(d[&"tris"]) > 0, tag + " : maillage vide")
		check(int(d[&"bones"]) > 0, tag + " : aucun os")
		var lo: Dictionary = me.locomotion(m)
		check(is_finite(float(lo[&"slip_max"])) and is_finite(float(lo[&"foot_err_max"])), tag + " : locomotion NaN")
		check(int(lo[&"reach_frames"]) <= int(lo[&"frames"]), tag + " : images hors portée > images")
		var em: Dictionary = me.emission(m, root)
		check(is_finite(float(em[&"emission_max"])), tag + " : émission NaN")
		check(float(em[&"exposure_max"]) > 0.0, tag + " : la lampe de mesure n'éclaire jamais la tête")
		var bank_ready := func() -> bool:
			m.audio._process(0.0)  # récupère la banque synthétisée sur fil de travail
			return m.audio.is_ready()
		var bank_ok: bool = await TestCase.wait_real(tree, bank_ready, s.bank_timeout_s)
		check(bank_ok, tag + " : banque de voix pas prête")
		if bank_ok:
			var v: Dictionary = me.voice(m)
			check(int(v[&"same_stream"]) <= int(v[&"vocal_count"]), tag + " : compte de répétitions incohérent")
			print("  [audit] %s : %s" % [tag, str(v)])
		m.queue_free()
	await tree.process_frame
	root.queue_free()


## Image sombre stable : aucun saut ; une case qui devient blanche : un saut.
func _check_flash(st: AuditSettings) -> void:
	var fl := AuditFlash.new(st)
	var size: Vector2i = st.flash_grid * 2
	var dark := Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	dark.fill(Color(0.1, 0.1, 0.1))
	var bright: Image = dark.duplicate() as Image
	bright.fill_rect(Rect2i(0, 0, 8, 8), Color.WHITE)
	fl.add(dark, false)
	fl.add(dark, true)
	check(fl.jumps == 0, "flash compté sur une image stable")
	fl.add(bright, true)
	check(fl.jumps == 1, "flash local non détecté (pire case %.3f)" % fl.worst_cell)
