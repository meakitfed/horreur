class_name SpeechEngine
extends Node
## Voix -> texte sur la machine du joueur (Parakeet v3) : lance moteur_voix.exe (tools/voix/moteur), lui
## envoie le son du micro (paquets Steam) et reçoit le texte. Rien ne passe par le réseau.
## Le moteur est à côté du jeu exporté (dossier « voix ») ou dans build/voix (éditeur) ; modèle : SpeechModel.

## Texte provisoire (final = false, corrigé pendant qu'on parle) ou définitif d'une phrase.
signal text_received(phrase: int, text: String, final: bool, ms: int)
signal ready_to_listen
## Moteur arrêté ou en erreur.
signal failed(message: String)

const RATE: int = 16000
const DECODE_BUFFER: int = 65536
## Silence qui termine une phrase (ms), et durée maximale d'une phrase (s).
const SILENCE_MS: int = 700
const MAX_PHRASE: float = 20.0
const EXE: String = "moteur_voix.exe"

var is_ready: bool = false

var _pipe: FileAccess
var _pid: int = -1
var _inbox := PackedByteArray()
var _last_ms: int = 0
var _phrase_bytes: int = 0


static func exe_path() -> String:
	if OS.has_feature("editor"):
		return ProjectSettings.globalize_path("res://build/voix").path_join(EXE)
	return OS.get_executable_path().get_base_dir().path_join("voix").path_join(EXE)


static func available() -> bool:
	return OS.has_feature("windows") and FileAccess.file_exists(exe_path())


## Lance le moteur ; renvoie "" ou un message d'erreur.
func start(model_dir: String = SpeechModel.DIR) -> String:
	if not available():
		return "Moteur de reconnaissance absent"
	if not SpeechModel.installed(model_dir):
		return "Modèle non téléchargé (voir les options)"
	var threads: int = clampi(OS.get_processor_count() / 4, 1, 4)
	var r: Dictionary = OS.execute_with_pipe(exe_path(), [ProjectSettings.globalize_path(model_dir), str(threads)], false)
	if r.is_empty():
		return "Le moteur de reconnaissance n'a pas démarré"
	_pipe = r["stdio"]
	_pid = int(r["pid"])
	return ""


func _process(_delta: float) -> void:
	if _pid < 0:
		return
	_read()
	if _pid >= 0 and not OS.is_process_running(_pid):
		_fail("Le moteur de reconnaissance s'est arrêté")
		return
	if _phrase_bytes > 0 and Time.get_ticks_msec() - _last_ms > SILENCE_MS:
		end_phrase()


func _exit_tree() -> void:
	stop()


func stop() -> void:
	if _pid >= 0 and OS.is_process_running(_pid):
		OS.kill(_pid)
	_pid = -1
	_pipe = null
	is_ready = false


## Paquet compressé par Steam (VoiceCapture.captured).
func push_compressed(data: PackedByteArray) -> void:
	if not is_ready:
		return
	var r: Dictionary = Steam.decompressVoice(data, RATE, DECODE_BUFFER)
	if int(r.get("result", -1)) != 0:
		return
	var pcm: PackedByteArray = r.get("uncompressed", PackedByteArray())
	push_pcm16(pcm.slice(0, int(r.get("size", 0))))


## PCM signé 16 bits, mono, à RATE.
func push_pcm16(pcm: PackedByteArray) -> void:
	if not is_ready or pcm.is_empty():
		return
	_send(0x41, pcm)
	_phrase_bytes += pcm.size()
	_last_ms = Time.get_ticks_msec()
	if _phrase_bytes >= int(MAX_PHRASE * RATE * 2.0):
		end_phrase()


func end_phrase() -> void:
	if is_ready and _phrase_bytes > 0:
		_send(0x45, PackedByteArray())
	_phrase_bytes = 0


func _send(kind: int, data: PackedByteArray) -> void:
	var packet := PackedByteArray()
	packet.resize(5)
	packet[0] = kind
	packet.encode_u32(1, data.size())
	packet.append_array(data)
	_pipe.store_buffer(packet)


func _read() -> void:
	var got: PackedByteArray = _pipe.get_buffer(4096)
	if got.is_empty():
		return
	_inbox.append_array(got)
	var cut: int = _inbox.find(10)
	while cut >= 0 and _pid >= 0:
		var line: String = _inbox.slice(0, cut).get_string_from_utf8()
		_inbox = _inbox.slice(cut + 1)
		_dispatch(line.split("\t"))
		cut = _inbox.find(10)


func _dispatch(fields: PackedStringArray) -> void:
	match fields[0]:
		"PRET":
			is_ready = true
			ready_to_listen.emit()
		"ERREUR":
			_fail(fields[1] if fields.size() > 1 else "Erreur du moteur de reconnaissance")
		"P", "F":
			if fields.size() >= 4:
				text_received.emit(int(fields[1]), fields[3], fields[0] == "F", int(fields[2]))


func _fail(message: String) -> void:
	stop()
	failed.emit(message)
