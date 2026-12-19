extends RefCounted
## Sorties annexes d'un import Fab : matériau .tres (texte, sans charger les textures pas encore
## importées), ligne de crédit dans assets/CREDITS.md, garde légale (.gitignore local si le dépôt
## GitHub n'est pas confirmé privé).

const CREDITS := "res://assets/CREDITS.md"
const CREDITS_SECTION := "## Fab (Megascans)"
const LICENSE := "Fab Standard License (Megascans)"


## Écrit le matériau. maps : {albedo, normal, orm} (chemins res://, vides si absents).
## plant : alpha scissor + double face.
static func write_material(path: String, mat_name: String, maps: Dictionary, plant: bool) -> void:
	var has_orm: bool = not String(maps.get("orm", "")).is_empty()
	var type: String = "ORMMaterial3D" if has_orm else "StandardMaterial3D"
	var ext: String = ""
	var body: String = "[resource]\nresource_name = \"%s\"\n" % mat_name
	var id: int = 1
	for key: String in ["albedo", "normal", "orm"]:
		var p: String = String(maps.get(key, ""))
		if p.is_empty():
			continue
		ext += "[ext_resource type=\"Texture2D\" path=\"%s\" id=\"%d_fab\"]\n" % [p, id]
		match key:
			"albedo":
				body += "albedo_texture = ExtResource(\"%d_fab\")\n" % id
			"normal":
				body += "normal_enabled = true\nnormal_texture = ExtResource(\"%d_fab\")\n" % id
			"orm":
				body += "orm_texture = ExtResource(\"%d_fab\")\n" % id
		id += 1
	if not has_orm:
		body += "roughness = 0.85\n"
	if plant:
		body += "transparency = 2\nalpha_scissor_threshold = 0.5\ncull_mode = 2\n"
	body += "texture_filter = 5\n"
	var t: String = "[gd_resource type=\"%s\" format=3]\n\n%s\n%s" % [type, ext, body]
	var fa := FileAccess.open(path, FileAccess.WRITE)
	fa.store_string(t)
	fa.close()


## Ajoute la ligne de crédit (une fois par id). Crée la section Fab en fin de fichier au besoin.
static func add_credit(id: String, rel_dir: String, title: String, url: String) -> bool:
	var text: String = FileAccess.get_file_as_string(CREDITS)
	if text.contains("`%s`" % id):
		return false
	if not text.contains(CREDITS_SECTION):
		text = text.rstrip("\n") + "\n\n" + CREDITS_SECTION + "\n\n"
		text += "Licence **%s** (pas CC0) : usage dans le jeu exporté autorisé, redistribution des fichiers\n" % LICENSE
		text += "sources interdite. Importés par `tools/assets/import_fab.gd` (skill `/import-asset`).\n\n"
		text += "| Asset | Dossier | Source | Licence |\n|---|---|---|---|\n"
	var src: String = "[Fab](%s)" % url if not url.is_empty() else "Fab"
	text = text.rstrip("\n") + "\n| %s `%s` | `%s` | %s | %s |\n" % [title, id, rel_dir, src, LICENSE]
	var fa := FileAccess.open(CREDITS, FileAccess.WRITE)
	fa.store_string(text)
	fa.close()
	return true


## Visibilité du dépôt GitHub (« PRIVATE », « PUBLIC », « INTERNAL » ou « ? » si gh échoue).
static func repo_visibility() -> String:
	var out: Array = []
	var code: int = OS.execute("gh", ["repo", "view", "--json", "visibility", "-q", ".visibility"], out, true)
	if code != 0 or out.is_empty():
		return "?"
	var v: String = String(out[0]).strip_edges()
	return v if v in ["PRIVATE", "PUBLIC", "INTERNAL"] else "?"


## Garde légale : sauf dépôt confirmé privé, un .gitignore dans le dossier de l'asset empêche
## de committer les fichiers Megascans. Renvoie true si le dossier est ignoré.
static func guard(dir: String, visibility: String) -> bool:
	var gi: String = dir.path_join(".gitignore")
	if visibility == "PRIVATE":
		return false
	var fa := FileAccess.open(gi, FileAccess.WRITE)
	fa.store_string("# Asset Fab (Megascans) : le dépôt n'est pas privé (%s), fichiers gardés en local.\n*\n" % visibility)
	fa.close()
	return true
