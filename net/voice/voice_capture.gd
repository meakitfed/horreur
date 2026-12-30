class_name VoiceCapture
extends Node
## Micro local : enregistre par Steam et envoie les paquets compressés aux autres joueurs (Net).
## Mode micro ouvert : Steam ne rend des données que quand on parle (détection de voix).
## Mode push-to-talk : n'envoie que tant que l'action « push_to_talk » est tenue.
## Voix vers texte (listening) : le micro reste ouvert, mais l'envoi suit toujours le mode choisi.

## Émis quand l'état « je parle » change (indicateur du HUD).
signal speaking_changed(speaking: bool)
## Paquet compressé capté (transcription : net/voice/text).
signal captured(data: PackedByteArray)

## Comme Steam, qui enregistre encore une demi-seconde après l'arrêt.
const TAIL_MS: int = 500

var speaking: bool = false
## Micro ouvert en permanence pour la transcription locale (net/voice/text).
var listening: bool = false
## Solo : pas d'envoi, le micro ne sert qu'à la transcription.
var only_when_listening: bool = false
## Fonction d'envoi (data: PackedByteArray) ; par défaut Net.send_voice.
var sender: Callable

var _recording: bool = false
var _last_data_ms: int = -100000
## Dernier instant où le joueur voulait être entendu.
var _last_want_ms: int = -100000


func _ready() -> void:
	Settings.ensure_loaded()


func _process(_delta: float) -> void:
	if not ClassDB.class_exists(&"Steam") or not _steam_ready():
		return
	var want: bool = Settings.mic_mode == Settings.MicMode.OPEN or Input.is_action_pressed(&"push_to_talk")
	if want:
		_last_want_ms = Time.get_ticks_msec()
	var record: bool = listening or (want and not only_when_listening)
	if record != _recording:
		_recording = record
		if record:
			Steam.startVoiceRecording()
		else:
			Steam.stopVoiceRecording()
	# Après l'arrêt, Steam rend encore la fin de la phrase : on vide toujours.
	var r: Dictionary = Steam.getVoice(8192)
	if not r.is_empty() and int(r.get("result", -1)) == 0 and int(r.get("size", 0)) > 0:
		var data: PackedByteArray = r.get("buffer", PackedByteArray())
		captured.emit(data)
		# Touche relâchée : on n'envoie plus que la fin de la phrase.
		if Time.get_ticks_msec() - _last_want_ms < TAIL_MS:
			if sender.is_valid():
				sender.call(data)
			_last_data_ms = Time.get_ticks_msec()
	var now_speaking: bool = Time.get_ticks_msec() - _last_data_ms < 300
	if now_speaking != speaking:
		speaking = now_speaking
		speaking_changed.emit(speaking)


func _exit_tree() -> void:
	if _recording and ClassDB.class_exists(&"Steam") and _steam_ready():
		Steam.stopVoiceRecording()
	_recording = false


## Steam est connecté : le micro peut être capté.
func ready_to_record() -> bool:
	return ClassDB.class_exists(&"Steam") and _steam_ready()


func _steam_ready() -> bool:
	var net: Node = get_node_or_null(^"/root/Net")
	return net != null and bool(net.get(&"steam_ok"))
