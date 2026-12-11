extends TestCase
## Taille des scripts : aucun .gd au-delà de max_lines (tools/code_limits.json), sauf les fichiers
## de la baseline, qui ne doivent pas dépasser leur plafond (on les découpe, on ne les fait pas grossir).

const LIMITS := "res://tools/code_limits.json"
const SKIP: Array[String] = ["res://addons", "res://.godot", "res://build"]


func run(_tree: SceneTree) -> void:
	var limits: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(LIMITS))
	check(limits != null, "tools/code_limits.json illisible")
	if limits == null:
		return
	var max_lines: int = int(limits.get("max_lines", 400))
	var baseline: Dictionary = limits.get("baseline", {})
	var files: Array[String] = []
	_collect("res://", files)
	for path: String in files:
		var rel: String = path.trim_prefix("res://")
		var cap: int = int(baseline.get(rel, max_lines))
		var n: int = FileAccess.get_file_as_string(path).split("\n").size()
		check(n <= cap, "%s : %d lignes (plafond %d), à découper" % [rel, n, cap])


func _collect(dir: String, out: Array[String]) -> void:
	for d: String in DirAccess.get_directories_at(dir):
		var sub: String = dir.path_join(d)
		if not SKIP.has(sub) and not d.begins_with("."):
			_collect(sub, out)
	for f: String in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
