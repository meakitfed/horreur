class_name SpeechBus
extends Node
## Parole entre joueurs et PNJ (nœud « Speech », même chemin chez tous). Hôte = autorité.
## Branchement, chez chaque joueur : `add_child(SpeechBus.create(nœud des joueurs))` sous la scène de
## partie, et rien d'autre. Il crée lui-même SpeechInput (voix, Entrée, B) et le son du sifflet.
## - Joueur local : say(texte, genre) envoie la demande à l'hôte avec le point visé par sa caméra.
## - Hôte : vérifie l'auteur (joueur vivant), la taille, le débit, la visée ; construit l'Utterance ;
##   bruit pour les monstres ; émet spoken et la distribue aux NpcListener à portée.
## - Sifflet : son 3D à la bouche du joueur, chez tous.

## Hôte : une parole acceptée (qu'un PNJ l'entende ou non).
signal spoken(u: Utterance)
## Chez tous : un joueur siffle.
signal whistled(peer: int, position: Vector3)

const NODE_NAME: StringName = &"Speech"
const TUNING: SpeechTuning = preload("res://npc/speech/speech_tuning.tres")
const MOUTH_HEIGHT: float = 1.6

var tuning: SpeechTuning = TUNING
## Parent des joueurs (Players/<pair>) ; à défaut, le frère « Players » du nœud.
var players: Node
var input: SpeechInput

var _limiter: SpeechLimiter
var _local_limiter: SpeechLimiter


static func create(players_node: Node = null, p_tuning: SpeechTuning = null) -> SpeechBus:
	var bus := SpeechBus.new()
	bus.players = players_node
	if p_tuning != null:
		bus.tuning = p_tuning
	return bus


func _init() -> void:
	name = NODE_NAME


func _ready() -> void:
	_limiter = SpeechLimiter.new(tuning, true)
	_local_limiter = SpeechLimiter.new(tuning)
	if players == null and get_parent() != null:
		players = get_parent().get_node_or_null(^"Players")
	multiplayer.peer_disconnected.connect(_limiter.forget)
	input = SpeechInput.new()
	input.bus = self
	add_child(input)


## Joueur local : dit une phrase, ou siffle (texte vide). Faux si rien n'est parti.
func say(text: String, kind: StringName = Utterance.TEXT) -> bool:
	var me: int = multiplayer.get_unique_id()
	var player: Node3D = speaker_of(me)
	var phrase: String = "" if kind == Utterance.WHISTLE else text.strip_edges().left(tuning.max_chars)
	if player == null or (phrase.is_empty() and kind != Utterance.WHISTLE):
		return false
	if not _local_limiter.accept(me, kind, _now()):
		return false
	if kind == Utterance.WHISTLE:
		_play_whistle(me)
	var aim: Dictionary = SpeechAim.from_camera(player, tuning.aim_range, get_parent())
	if NetPeers.is_host(self):
		_receive(me, phrase, kind, aim.point as Vector3, aim.path as String)
	else:
		_rpc_say.rpc_id(1, phrase, kind, aim.point, aim.path)
	return true


## Joueur vivant d'un pair (un mort quitte le groupe « player »), sinon null.
func speaker_of(peer: int) -> Node3D:
	if players == null:
		return null
	var p: Node3D = players.get_node_or_null(NodePath(str(peer))) as Node3D
	return p if p != null and p.is_in_group(&"player") and not p.is_queued_for_deletion() else null


## Bouche du joueur.
static func mouth_of(player: Node3D) -> Vector3:
	var head: Node3D = player.get_node_or_null(^"Head") as Node3D
	return head.global_position if head != null else player.global_position + Vector3.UP * MOUTH_HEIGHT


## Portée d'une parole selon son genre et sa force (m).
func radius_of(kind: StringName, loud: bool) -> float:
	if kind == Utterance.WHISTLE:
		return tuning.whistle_radius
	var r: float = tuning.voice_radius if kind == Utterance.VOICE else tuning.text_radius
	return r * (tuning.loud_multiplier if loud else 1.0)


# --------------------------------------------------------------------------- hôte

@rpc("any_peer", "reliable")
func _rpc_say(text: String, kind: StringName, aim_point: Vector3, aim_path: String) -> void:
	if NetPeers.is_host(self):
		_receive(multiplayer.get_remote_sender_id(), text, kind, aim_point, aim_path)


## Hôte : contrôle une demande et la fait entendre. Rend l'Utterance, null si refusée.
func _receive(peer: int, text: String, kind: StringName, aim_point: Vector3, aim_path: String) -> Utterance:
	var player: Node3D = speaker_of(peer)
	if player == null or not Utterance.KINDS.has(kind) or not _limiter.accept(peer, kind, _now()):
		return null
	var u: Utterance = Utterance.create("" if kind == Utterance.WHISTLE else text.left(tuning.max_chars).strip_edges(), kind)
	if u.clean.is_empty() and kind != Utterance.WHISTLE:
		return null
	u.peer = peer
	u.speaker = player
	u.position = mouth_of(player)
	u.radius = radius_of(kind, u.loud)
	if aim_point.is_finite() and aim_point.distance_to(u.position) <= tuning.aim_range + tuning.aim_margin:
		u.aim_point = aim_point
		u.aim_node_path = SpeechAim.checked_path(get_parent(), aim_path)
	var noise: float = tuning.loud_noise if u.loud else tuning.talk_noise
	if kind == Utterance.WHISTLE:
		noise = tuning.whistle_noise
		NetPeers.send(self, NetPeers.loaded, &"_rpc_whistle", [peer])
		if peer != multiplayer.get_unique_id():
			_play_whistle(peer)
	MonsterTargets.noise(get_tree(), u.position, noise)
	spoken.emit(u)
	for n: Node in get_tree().get_nodes_in_group(NpcListener.GROUP):
		var listener: NpcListener = n as NpcListener
		if listener != null and listener.can_hear(u):
			listener.hear(u)
	return u


# --------------------------------------------------------------------------- sifflet, chez tous

@rpc("authority", "reliable")
func _rpc_whistle(peer: int) -> void:
	if peer != multiplayer.get_unique_id():  # Le siffleur s'est déjà entendu.
		_play_whistle(peer)


func _play_whistle(peer: int) -> void:
	var player: Node3D = speaker_of(peer)
	if player == null:
		return
	WhistleSound.play_on(player, mouth_of(player), tuning)
	whistled.emit(peer, mouth_of(player))


func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
