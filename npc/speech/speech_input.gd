class_name SpeechInput
extends Node
## Les trois façons de parler du joueur local, une seule chaîne (SpeechBus.say) :
## - la voix : phrases de VoiceText, si l'option est active ;
## - Entrée (action « speak ») : ligne de saisie, qui fige le joueur tant qu'elle est ouverte ;
## - B (action « whistle ») : sifflet.

var bus: SpeechBus
var line: SpeechLine

## Joueur figé par la saisie, à libérer ensuite.
var _held: Node3D


func _init() -> void:
	name = &"Input"


func _ready() -> void:
	line = SpeechLine.new(bus.tuning)
	line.submitted.connect(_on_submitted)
	line.cancelled.connect(close)
	add_child(line)
	var voice: VoiceText = _voice_text()
	if voice != null:
		voice.phrase_said.connect(_on_phrase_said)


func _exit_tree() -> void:
	close()


func local_player() -> Node3D:
	return bus.speaker_of(multiplayer.get_unique_id())


## Joueur local vivant et aux commandes, aucun menu ouvert (souris capturée).
func can_act() -> bool:
	var p: Node3D = local_player()
	return p != null and p.get(&"input_enabled") == true and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or _headless())


func open() -> void:
	if line.is_open() or not can_act():
		return
	_held = local_player()
	_held.set(&"input_enabled", false)
	line.open()


func close() -> void:
	if line == null or not line.is_open():
		return
	line.close()
	# Mort ou menu ouvert pendant la saisie : les commandes ne sont plus à nous.
	if is_instance_valid(_held) and _held.is_in_group(&"player") and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or _headless()):
		_held.set(&"input_enabled", true)
	_held = null


func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo() or line.is_open() or not can_act():
		return
	if event.is_action_pressed(&"speak"):
		get_viewport().set_input_as_handled()
		open()
	elif event.is_action_pressed(&"whistle"):
		get_viewport().set_input_as_handled()
		bus.say("", Utterance.WHISTLE)


func _process(_delta: float) -> void:
	# Mort ou écran de fin pendant la saisie.
	if line.is_open() and (local_player() == null or (Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not _headless())):
		close()


func _on_submitted(text: String) -> void:
	close()
	if bus.say(text, Utterance.TEXT):
		line.show_echo(text.strip_edges())


func _on_phrase_said(text: String) -> void:
	bus.say(text, Utterance.VOICE)


## Écoute partagée ; en headless ou sans moteur de voix, seulement si elle existe déjà.
func _voice_text() -> VoiceText:
	var existing: VoiceText = get_tree().root.get_node_or_null(^"VoiceTextListener") as VoiceText
	if existing != null or _headless() or not SpeechEngine.available():
		return existing
	return VoiceText.shared(get_tree())


## Sans affichage, la souris n'est jamais capturée.
static func _headless() -> bool:
	return DisplayServer.get_name() == "headless"
