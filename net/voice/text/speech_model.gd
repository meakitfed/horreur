class_name SpeechModel
extends Node
## Modèle de reconnaissance vocale (Parakeet v3, 640 Mo) : trop lourd pour le jeu, il est téléchargé une
## seule fois, à la demande du joueur (options), dans user://voix. Version et empreintes fixées.
## Le téléchargement continue quand on ferme les options (nœud placé sous la racine, voir shared).

signal changed

const DIR: String = "user://voix/parakeet-v3"
const BASE_URL: String = "https://huggingface.co/csukuangfj/sherpa-onnx-nemo-parakeet-tdt-0.6b-v3-int8/resolve/1b9656b62082e659d631466eedad15e7fa75b2e0/"
## Nom -> [taille, SHA-256].
const FILES: Dictionary[String, Array] = {
	"tokens.txt": [93939, "d58544679ea4bc6ac563d1f545eb7d474bd6cfa467f0a6e2c1dc1c7d37e3c35d"],
	"joiner.int8.onnx": [6355277, "cbd02f3696e9944970111fb439d9c3fd365a80374565f13f2b9c7007d253fc98"],
	"decoder.int8.onnx": [11845274, "0222a86147299d4dee90edf95b6d13827edb42ad8b7c9cf0b2582f030937c0b5"],
	"encoder.int8.onnx": [653312901, "75746d7d8c3c386eb12e4a853f97bc821c577f2635aba078777ed3466c5dfd2f"],
}
const HASH_CHUNK: int = 8 << 20

var downloading: bool = false
var error: String = ""

var _http: HTTPRequest
var _done_bytes: int = 0
## Reçus pour le fichier en cours (gardé pendant sa vérification).
var _current_bytes: int = 0
## Change à chaque annulation : un téléchargement en cours reconnaît qu'il est périmé.
var _run: int = 0


static func shared(tree: SceneTree) -> SpeechModel:
	var found: SpeechModel = tree.root.get_node_or_null(^"SpeechModel") as SpeechModel
	if found == null:
		found = SpeechModel.new()
		found.name = &"SpeechModel"
		tree.root.add_child(found)
	return found


static func file_ok(dir: String, file: String) -> bool:
	var f: FileAccess = FileAccess.open(dir.path_join(file), FileAccess.READ)
	return f != null and f.get_length() == int(FILES[file][0])


static func installed(dir: String = DIR) -> bool:
	for file: String in FILES:
		if not file_ok(dir, file):
			return false
	return true


func progress() -> float:
	var total: int = 0
	for file: String in FILES:
		total += int(FILES[file][0])
	if _http != null:
		_current_bytes = maxi(_http.get_downloaded_bytes(), 0)
	return clampf(float(_done_bytes + _current_bytes) / total, 0.0, 1.0)


func download(dir: String = DIR) -> void:
	if downloading:
		return
	_run += 1
	var run: int = _run
	downloading = true
	error = ""
	_done_bytes = 0
	_current_bytes = 0
	DirAccess.make_dir_recursive_absolute(dir)
	changed.emit()
	for file: String in FILES:
		if not file_ok(dir, file):
			var problem: String = await _fetch(dir, file, run)
			if run != _run:
				return
			if problem != "":
				error = problem
				break
		_done_bytes += int(FILES[file][0])
		_current_bytes = 0
	downloading = false
	changed.emit()


func cancel() -> void:
	if not downloading:
		return
	_run += 1
	downloading = false
	if _http != null:
		_http.cancel_request()
		_http.queue_free()
		_http = null
	changed.emit()


## Télécharge un fichier sous un nom provisoire, vérifie son empreinte, puis le met en place.
func _fetch(dir: String, file: String, run: int) -> String:
	var part: String = dir.path_join(file + ".part")
	_http = HTTPRequest.new()
	_http.use_threads = true
	_http.download_chunk_size = 1 << 20
	_http.download_file = part
	add_child(_http)
	var http: HTTPRequest = _http
	if http.request(BASE_URL + file) != OK:
		http.queue_free()
		_http = null
		return "Téléchargement impossible"
	var r: Array = await http.request_completed
	if run != _run:
		return ""
	http.queue_free()
	_http = null
	if int(r[0]) != HTTPRequest.RESULT_SUCCESS or int(r[1]) != 200:
		DirAccess.remove_absolute(part)
		return "Téléchargement interrompu (connexion ou espace disque)"
	var sha: String = await _sha256(part)
	if run != _run:
		return ""
	if sha != str(FILES[file][1]):
		DirAccess.remove_absolute(part)
		return "Fichier abîmé pendant le téléchargement"
	return "" if DirAccess.rename_absolute(part, dir.path_join(file)) == OK else "Écriture impossible"


## Empreinte étalée sur plusieurs images (sinon le jeu se fige une à deux secondes).
func _sha256(path: String) -> String:
	var f: FileAccess = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	while f.get_position() < f.get_length():
		h.update(f.get_buffer(HASH_CHUNK))
		await get_tree().process_frame
	f.close()  # Sinon encore ouvert quand _fetch renomme le fichier.
	return h.finish().hex_encode()
