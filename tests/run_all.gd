extends SceneTree
## Lance tous les tests res://tests/test_*.gd (ou ceux dont le nom contient le filtre).
##   godot --headless --path . -s res://tests/run_all.gd [-- filtre]
## Code de sortie : 0 si tout passe, 1 sinon.


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var filter: String = args[0] if not args.is_empty() else ""
	var files: Array[String] = []
	for f: String in DirAccess.get_files_at("res://tests"):
		if f.begins_with("test_") and f.ends_with(".gd") and f != "test_case.gd" and (filter.is_empty() or f.contains(filter)):
			files.append(f)
	files.sort()
	VanIntro.mission_enabled = false  # Le message radio (≈ 1 min) retarderait chaque départ de camionnette.
	var failed: int = 0
	for f: String in files:
		var script: GDScript = load("res://tests/" + f)
		var test: TestCase = script.new()
		print("\n=== %s" % f)
		var t0: int = Time.get_ticks_msec()
		await test.run(self)
		var ms: int = Time.get_ticks_msec() - t0
		if test.failures.is_empty():
			print("--- OK  %s (%d ms)" % [f, ms])
		else:
			failed += 1
			for msg: String in test.failures:
				print("    ÉCHEC : " + msg)
			print("--- ÉCHEC  %s (%d échec(s), %d ms)" % [f, test.failures.size(), ms])
	print("\nRÉSULTAT : %d/%d fichiers de test OK" % [files.size() - failed, files.size()])
	quit(1 if failed > 0 else 0)
