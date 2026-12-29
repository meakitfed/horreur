class_name VoiceTextService
extends Node
## Transcription locale de la voix (outil de développement) : lance tools/voix/serveur_voix.py et lui
## envoie le son du micro (paquets Steam). Deux moteurs à comparer : Parakeet et Whisper.
## Python et les modèles sont hors du dépôt (HOME), donc absents des versions publiées.

## Texte provisoire (final = false) ou définitif d'une phrase, pour un moteur.
signal text_received(engine: StringName, phrase: int, text: String, final: bool, ms: int)
## État d'un moteur : « prêt » ou « erreur », avec une précision.
signal engine_state(engine: StringName, state: String, info: String)
signal stopped

const RATE: int = 16000
const DECODE_BUFFER: int = 65536
## Silence qui termine une phrase (ms), et durée maximale d'une phrase (s).
const SILENCE_MS: int = 700
const MAX_PHRASE: float = 20.0
const HOME: String = "res://../../voix-bench"

var _server := TCPServer.new()
var _peer: StreamPeerTCP
var _pid: int = -1
var _inbox := PackedByteArray()
var _last_ms: int = 0
var _phrase_bytes: int = 0


static func home() -> String:
	return ProjectSettings.globalize_path("res://").path_join(HOME.trim_prefix("res://")).simplify_path()


static func python() -> String:
	return home().path_join("venv/Scripts/python.exe")


static func available() -> bool:
	return OS.has_feature("editor") and FileAccess.file_exists(python())


## Lance le service ; renvoie "" ou un message d'erreur.
func start() -> String:
	if not available():
		return "Moteurs absents (%s)" % home()
	if _server.listen(0, "127.0.0.1") != OK:
		return "Port local indisponible"
	var script: String = ProjectSettings.globalize_path("res://tools/voix/serveur_voix.py")
	_pid = OS.create_process(python(), [script, str(_server.get_local_port()), home()])
	return "" if _pid > 0 else "Python n'a pas démarré"


func _process(_delta: float) -> void:
	if _peer == null:
		if _server.is_connection_available():
			_peer = _server.take_connection()
			_peer.set_no_delay(true)
			_server.stop()
		elif _pid > 0 and not OS.is_process_running(_pid):
			_pid = -1
			stopped.emit()
		return
	_peer.poll()
	if _peer.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		_peer = null
		_pid = -1
		stopped.emit()
		return
	if _phrase_bytes > 0 and Time.get_ticks_msec() - _last_ms > SILENCE_MS:
		end_phrase()
	_read()


func _exit_tree() -> void:
	_server.stop()
	if _peer != null:
		_peer.disconnect_from_host()  # Le service s'arrête tout seul.
	elif _pid > 0 and OS.is_process_running(_pid):
		OS.kill(_pid)  # Pas encore connecté.


## Paquet compressé par Steam (VoiceCapture.captured).
func push_compressed(data: PackedByteArray) -> void:
	var r: Dictionary = Steam.decompressVoice(data, RATE, DECODE_BUFFER)
	if int(r.get("result", -1)) != 0:
		return
	var pcm: PackedByteArray = r.get("uncompressed", PackedByteArray())
	push_pcm16(pcm.slice(0, int(r.get("size", 0))))


## PCM signé 16 bits, mono, à RATE.
func push_pcm16(pcm: PackedByteArray) -> void:
	if _peer == null or pcm.is_empty():
		return
	_send(0x41, pcm)
	_phrase_bytes += pcm.size()
	_last_ms = Time.get_ticks_msec()
	if _phrase_bytes >= int(MAX_PHRASE * RATE * 2.0):
		end_phrase()


func end_phrase() -> void:
	if _peer != null and _phrase_bytes > 0:
		_send(0x45, PackedByteArray())
	_phrase_bytes = 0


func _send(kind: int, data: PackedByteArray) -> void:
	var head := PackedByteArray()
	head.resize(5)
	head[0] = kind
	head.encode_u32(1, data.size())
	head.append_array(data)
	_peer.put_data(head)


func _read() -> void:
	var n: int = _peer.get_available_bytes()
	if n <= 0:
		return
	var got: Array = _peer.get_data(n)
	_inbox.append_array(got[1] as PackedByteArray)
	var cut: int = _inbox.find(10)
	while cut >= 0:
		var line: String = _inbox.slice(0, cut).get_string_from_utf8()
		_inbox = _inbox.slice(cut + 1)
		var msg: Variant = JSON.parse_string(line)
		if msg is Dictionary:
			_dispatch(msg as Dictionary)
		cut = _inbox.find(10)


func _dispatch(msg: Dictionary) -> void:
	var engine := StringName(str(msg.get("moteur", "")))
	if msg.has("etat"):
		engine_state.emit(engine, str(msg["etat"]), str(msg.get("info", "")))
	else:
		text_received.emit(engine, int(msg.get("phrase", 0)), str(msg.get("texte", "")),
				bool(msg.get("final", false)), int(msg.get("ms", 0)))
