class_name SpeechInput
extends Node
## Les trois façons de parler du joueur local, une seule chaîne (SpeechBus.say) :
## - la voix : phrases de VoiceText, si l'option est active. L'écoute est permanente, pas l'envoi : chez un client, une
##   phrase ne part que si son micro était ouvert aux autres pendant qu'il parlait, ou s'il nomme un PNJ à portée ;
## - Entrée (action « speak ») : ligne de saisie, qui fige le joueur tant qu'elle est ouverte ;
## - B (action « whistle ») : sifflet.

var bus: SpeechBus
var line: SpeechLine

## Joueur figé par la saisie, à libérer ensuite.
var _held: Node3D
## Dernier instant (ms) où les autres pouvaient l'entendre, et début de la phrase en cours (-1 : aucune).
var _open_ms: int = -100000
var _phrase_ms: int = -1


func _init() -> void:
	name = &"Input"


func _ready() -> void:
	line = SpeechLine.new(bus.tuning)
	line.submitted.connect(_on_submitted)
	line.cancelled.connect(close)
	add_child(line)
	var voice: VoiceText = _voice_text()
	if voice != null:
		voice.text_received.connect(_on_text)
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
	if Settings.mic_mode == Settings.MicMode.OPEN or Input.is_action_pressed(&"push_to_talk"):
		_open_ms = Time.get_ticks_msec()
	# Mort ou écran de fin pendant la saisie.
	if line.is_open() and (local_player() == null or (Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not _headless())):
		close()


func _on_submitted(text: String) -> void:
	close()
	if bus.say(text, Utterance.TEXT):
		line.show_echo(text.strip_edges())


func _on_phrase_said(text: String) -> void:
	var from: int = _phrase_ms if _phrase_ms >= 0 else Time.get_ticks_msec()
	_phrase_ms = -1
	if NetPeers.is_host(self) or _open_ms >= from - bus.tuning.phrase_lead_ms or _names_listener(text):
		bus.say(text, Utterance.VOICE)


## Premier texte provisoire : la phrase vient de commencer. Relié avant phrase_said, qui suit le texte définitif.
func _on_text(_phrase: int, text: String, final: bool, _ms: int) -> void:
	if final and text.is_empty():
		_phrase_ms = -1  # Un bruit, pas une phrase.
	elif not final and _phrase_ms < 0:
		_phrase_ms = Time.get_ticks_msec()


## Il s'adresse par son nom à un PNJ qui peut l'entendre.
func _names_listener(text: String) -> bool:
	var player: Node3D = local_player()
	if player == null:
		return false
	var clean: String = TextNormalizer.clean(text)
	for n: Node in get_tree().get_nodes_in_group(NpcListener.GROUP):
		var l: NpcListener = n as NpcListener
		if l != null and l.position_of().distance_to(player.global_position) <= bus.tuning.voice_radius * l.hearing \
				and FuzzyName.find(clean, l.names).x >= 0:
			return true
	return false


## Écoute partagée ; en headless ou sans moteur de voix, seulement si elle existe déjà.
func _voice_text() -> VoiceText:
	var existing: VoiceText = get_tree().root.get_node_or_null(^"VoiceTextListener") as VoiceText
	if existing != null or _headless() or not SpeechEngine.available():
		return existing
	return VoiceText.shared(get_tree())


## Sans affichage, la souris n'est jamais capturée.
static func _headless() -> bool:
	return DisplayServer.get_name() == "headless"
