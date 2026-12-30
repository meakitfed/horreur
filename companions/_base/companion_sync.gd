class_name CompanionSync
extends Node
## Réplication d'un compagnon (nœud « Sync » sous le Companion, chez tous). Hôte = autorité.
## - Non fiable, tuning.snapshot_rate fois par seconde : position, lacet, vitesse, puis CompanionBody.snapshot().
## - Fiable : gestes, voix, silence ; et l'état [nom, maître, gueule, à terre, mort, pair -> rang du palier] quand
##   il change.
## Un client se présente (_rpc_hello) une fois sa marionnette construite : rien ne lui est envoyé avant, et il
## reçoit alors l'état complet. La marionnette n'a ni cerveau ni besoins : seulement ce qui est posé ici.
## Créer : CompanionSync.attach(companion), une fois le compagnon dans l'arbre.

const NODE_NAME := &"Sync"
const STATE_CHECK := 0.2
## Au-delà (m), il a été déplacé d'un coup : pas de glissade.
const JUMP := 4.0
## Rattrapage de la position reçue (1/s), et temps (s) pendant lequel sa vitesse la prolonge.
const FOLLOW := 12.0
const EXTRAPOLATE := 0.25

var companion: Companion

## Hôte : pairs dont la marionnette est prête ; dernier état envoyé.
var _listeners := PackedInt32Array()
var _sent: Array = []
var _snapshot_in: float = 0.0
var _check_in: float = 0.0

# Marionnette : dernier instantané reçu, et son âge.
var _has_state: bool = false
var _pos := Vector3.ZERO
var _yaw: float = 0.0
var _vel := Vector3.ZERO
var _turn: float = 0.0
var _age: float = 0.0


static func attach(p_companion: Companion) -> CompanionSync:
	var s := CompanionSync.new()
	s.name = NODE_NAME
	s.companion = p_companion
	p_companion.add_child(s)
	return s


func _ready() -> void:
	if not NetPeers.is_host(self):
		_rpc_hello.rpc_id(1)
		return
	var body: CompanionBody = companion.body
	body.gestured.connect(func(id: StringName) -> void: _send(&"_rpc_play", [id]))
	body.spoke.connect(func(sound: StringName, _noise: float) -> void: _send(&"_rpc_speak", [sound]))
	body.hushed.connect(func() -> void: _send(&"_rpc_hush"))


func _physics_process(delta: float) -> void:
	if companion.body.remote:
		_follow(delta)
		return
	_snapshot_in -= delta
	_check_in -= delta
	if _listeners.is_empty():
		return
	if _check_in <= 0.0:
		_check_in = STATE_CHECK
		var now: Array = _state()
		if now != _sent:
			_sent = now
			_send(&"_rpc_state", [now])
	if _snapshot_in <= 0.0:
		_snapshot_in = 1.0 / companion.def.tuning.snapshot_rate
		_send(&"_rpc_snapshot", [_snapshot()])


# --------------------------------------------------------------------------- hôte

func _send(method: StringName, args: Array = []) -> void:
	for i: int in range(_listeners.size() - 1, -1, -1):
		if not NetPeers.world_ready.has(_listeners[i]):  # Parti, ou en train de changer de monde.
			_listeners.remove_at(i)
	NetPeers.send(self, _listeners, method, args)


@rpc("any_peer", "reliable")
func _rpc_hello() -> void:
	if not NetPeers.is_host(self):
		return
	var peer: int = multiplayer.get_remote_sender_id()
	if not NetPeers.world_ready.has(peer):
		return
	if not _listeners.has(peer):
		_listeners.append(peer)
	_rpc_state.rpc_id(peer, _state())
	_rpc_snapshot.rpc_id(peer, _snapshot())


func _snapshot() -> Array:
	var body: CompanionBody = companion.body
	var velocity: Vector3 = companion.get_real_velocity() if body.speed() > 0.01 else Vector3.ZERO
	return [companion.global_position, companion.rotation.y, velocity, body.mover.turn_rate, body.snapshot()]


func _state() -> Array:
	var mind: CompanionMind = companion.mind
	var ranks: Dictionary = {}
	for peer: int in mind.bonds.peers():
		ranks[peer] = mind.bonds.level_index(peer)
	return [companion.dog_name, mind.masters.master, mind.carrying, companion.is_downed(), companion.is_dead(), ranks]


# --------------------------------------------------------------------------- marionnette

@rpc("authority", "unreliable_ordered")
func _rpc_snapshot(s: Array) -> void:
	if s.size() < 5 or not companion.body.remote:
		return
	_pos = s[0]
	_yaw = float(s[1])
	_vel = s[2]
	_turn = float(s[3])
	_age = 0.0
	if not _has_state or _pos.distance_to(companion.global_position) > JUMP:
		companion.body.teleport(_pos, _yaw)
	_has_state = true
	companion.body.apply_snapshot(s[4] as Array)


@rpc("authority", "reliable")
func _rpc_state(s: Array) -> void:
	if s.size() < 6 or not companion.body.remote:
		return
	if companion.dog_name != str(s[0]):
		companion.rename(str(s[0]))
	var mind: CompanionMind = companion.mind
	mind.masters.master = int(s[1])
	mind.carrying = StringName(s[2])
	mind.downed = 1.0 if bool(s[3]) else 0.0
	mind.dead = bool(s[4])
	var ranks: Dictionary = s[5]
	for peer: int in ranks:
		mind.bonds.state(peer).level = clampi(int(ranks[peer]), 0, companion.def.levels.size() - 1)


@rpc("authority", "reliable")
func _rpc_play(id: StringName) -> void:
	companion.body.play(id)


@rpc("authority", "reliable")
func _rpc_speak(sound: StringName) -> void:
	companion.body.speak(sound)


@rpc("authority", "reliable")
func _rpc_hush() -> void:
	companion.body.hush()


## Rejoint la position reçue, prolongée par sa vitesse : l'allure reste régulière entre deux instantanés.
func _follow(delta: float) -> void:
	if not _has_state:
		return
	_age += delta
	var ahead: float = minf(_age, EXTRAPOLATE)
	var w: float = 1.0 - exp(-FOLLOW * delta)
	companion.global_position = companion.global_position.lerp(_pos + _vel * ahead, w)
	companion.rotation.y = lerp_angle(companion.rotation.y, _yaw + _turn * ahead, w)
