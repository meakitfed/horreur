class_name VoiceText
extends Node
## Écoute permanente du joueur local quand l'option « Voix vers texte » est active : garde le moteur
## (SpeechEngine) chargé du menu jusqu'à la fin du jeu (nœud sous la racine, voir shared), et le relance
## s'il s'arrête. Le micro n'est écouté qu'en partie (VoiceTextOverlay branche VoiceCapture sur push).
## Pour réagir à ce qui est dit : VoiceText.shared(get_tree()).phrase_said.

## Phrase terminée du joueur local.
signal phrase_said(text: String)
## Texte provisoire (final = false, corrigé pendant qu'on parle) ou définitif.
signal text_received(phrase: int, text: String, final: bool, ms: int)

const RETRY_MS: int = 5000
const MAX_RETRIES: int = 3

static var _instance: VoiceText

## État affiché avec le texte.
var state: String = ""

var _engine: SpeechEngine
var _retries: int = 0
var _retry_at: int = 0


static func shared(tree: SceneTree) -> VoiceText:
	if not is_instance_valid(_instance):
		_instance = VoiceText.new()
		_instance.name = &"VoiceTextListener"
		_instance.process_mode = Node.PROCESS_MODE_ALWAYS
		tree.root.add_child.call_deferred(_instance)  # La racine est occupée pendant un changement de scène.
	return _instance


func _process(_delta: float) -> void:
	if not Settings.voice_text:
		if _engine != null:
			_stop()
		_retries = 0
		_retry_at = 0
		state = "désactivé"
	elif _engine == null and _retries <= MAX_RETRIES and Time.get_ticks_msec() >= _retry_at:
		_start()


func listening() -> bool:
	return _engine != null and _engine.is_ready


## Paquet du micro, compressé par Steam.
func push(data: PackedByteArray) -> void:
	if _engine != null:
		_engine.push_compressed(data)


func _start() -> void:
	if not SpeechModel.installed():
		state = "modèle à télécharger dans les options"
		_retry_at = Time.get_ticks_msec() + 1000
		return
	state = "chargement…"
	_engine = SpeechEngine.new()
	_engine.ready_to_listen.connect(func() -> void: state = "à l'écoute")
	_engine.text_received.connect(_on_text)
	_engine.failed.connect(_on_failed)
	add_child(_engine)
	var error: String = _engine.start()
	if error != "":
		_on_failed(error)


func _stop() -> void:
	_engine.queue_free()
	_engine = null


func _on_failed(message: String) -> void:
	push_warning("Voix vers texte : " + message)
	state = message
	_retries += 1
	_retry_at = Time.get_ticks_msec() + RETRY_MS
	_stop()


func _on_text(phrase: int, text: String, final: bool, ms: int) -> void:
	_retries = 0
	text_received.emit(phrase, text, final, ms)
	if final and text != "":
		phrase_said.emit(text)
