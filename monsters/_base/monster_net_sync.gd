class_name MonsterNetSync
extends Node
## Réplication d'un Monster en réseau (composant « NetSync », créé automatiquement).
## Chez l'hôte : envoie NetConfig.STATE_RATE fois par seconde l'état visible de la créature aux pairs
## dont le monde est prêt (NetPeers.world_ready) : position, vitesse, état, cibles de la Locomotion,
## respiration, cliquetis, regard fixe, lueur des yeux, cris. Et quand elle saisit un joueur distant,
## demande à la machine de ce joueur de jouer la séquence de capture (caméra, écran noir), puis de la finir
## quand elle le lâche (à terme, ou plus tôt si quelqu'un l'interrompt : MonsterAttack.release()).
## Chez un client : applique ces états à la marionnette (Monster.is_puppet()).
## En solo, il n'y a personne à qui envoyer : rien ne se passe.

var _monster: Monster
var _timer: float = 0.0
## Nombre de cris reçus (-1 : rien reçu encore).
var _seen_screams: int = -1
## Hôte : pair distant dont la machine joue la capture (0 : aucun).
var _held_peer: int = 0

# Dernier état reçu (marionnette).
var _has_state: bool = false
var _pos: Vector3 = Vector3.ZERO
var _yaw: float = 0.0
var _vel: Vector3 = Vector3.ZERO


func _ready() -> void:
	_monster = get_parent() as Monster
	_monster.ready.connect(_on_monster_ready, CONNECT_ONE_SHOT)


func _on_monster_ready() -> void:
	_monster.attack.started.connect(_on_attack_started)
	_monster.attack.released.connect(_on_attack_released)


func _physics_process(delta: float) -> void:
	if _monster == null:
		return
	if _monster.is_puppet():
		_apply(delta)
		return
	if NetPeers.world_ready.is_empty():
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 1.0 / NetConfig.STATE_RATE
	NetPeers.send(self, NetPeers.world_ready, &"_rpc_state", [_snapshot()])


func _snapshot() -> Array:
	var loco: MonsterLocomotion = _monster.locomotion
	var audio: MonsterAudio = _monster.audio
	return [
		_monster.global_position, _monster.rotation.y, _monster.velocity, _monster.state,
		PackedFloat32Array([loco.crouch_target, loco.rear_target, loco.alert_target, loco.gallop_target,
			loco.jaw_target, loco.tremble, loco.lunge_amount, loco.grab_amount, audio.click_rate, _monster.eye_glow]),
		int(loco.look_mode), loco.has_look_target, loco.look_target, loco.lunge_target, loco.grab_target,
		int(audio.get_breath()), audio.is_staring(), audio.scream_count,
	]


@rpc("authority", "unreliable_ordered")
func _rpc_state(s: Array) -> void:
	if _monster == null or s.size() < 13:
		return
	var pos: Vector3 = s[0]
	if not _has_state or pos.distance_to(_monster.global_position) > 8.0:
		_monster.global_position = pos
		_monster.rotation.y = float(s[1])
		_monster.locomotion.snap_feet()
	_has_state = true
	_pos = pos
	_yaw = float(s[1])
	_vel = s[2]
	_monster.state = StringName(s[3])
	var f: PackedFloat32Array = s[4]
	var loco: MonsterLocomotion = _monster.locomotion
	loco.crouch_target = f[0]
	loco.rear_target = f[1]
	loco.alert_target = f[2]
	loco.gallop_target = f[3]
	loco.tremble = f[5]
	_monster.audio.click_rate = f[8]
	if not is_equal_approx(_monster.eye_glow, f[9]):
		_monster.set_eye_glow(f[9])
	# Pendant une capture jouée sur cette machine, MonsterAttack anime lui-même la tête et les mains.
	if not _monster.attack.active:
		loco.jaw_target = f[4]
		loco.lunge_amount = f[6]
		loco.grab_amount = f[7]
		loco.look_mode = int(s[5]) as MonsterLocomotion.Look
		loco.has_look_target = bool(s[6])
		loco.look_target = s[7]
		loco.lunge_target = s[8]
		loco.grab_target = s[9]
	var breath: MonsterAudio.Breath = int(s[10]) as MonsterAudio.Breath
	if breath != _monster.audio.get_breath():
		_monster.audio.set_breath(breath)
	var staring: bool = bool(s[11])
	if staring != _monster.audio.is_staring():
		_monster.audio.set_staring(staring)
	var screams: int = int(s[12])
	if _seen_screams >= 0 and screams > _seen_screams and not _monster.attack.active:
		_monster.audio.play_scream()
	_seen_screams = screams


## Marionnette : rejoint en douceur la position reçue ; la vitesse sert à l'animation des pas.
func _apply(delta: float) -> void:
	if not _has_state:
		return
	var w: float = 1.0 - exp(-12.0 * delta)
	_monster.global_position = _monster.global_position.lerp(_pos + _vel * 0.05, w)
	_monster.rotation.y = lerp_angle(_monster.rotation.y, _yaw, w)
	_monster.velocity = _vel


## Hôte : la créature saisit un joueur. S'il appartient à une autre machine, c'est là-bas que la
## séquence (caméra, écran noir, gel) doit se jouer.
func _on_attack_started(victim: Node3D) -> void:
	if _monster.is_puppet() or victim == null or not victim.is_inside_tree():
		return
	var owner_id: int = victim.get_multiplayer_authority()
	if owner_id == multiplayer.get_unique_id() or not NetPeers.world_ready.has(owner_id):
		return
	_held_peer = owner_id
	_rpc_attack_me.rpc_id(owner_id)


## Hôte : elle lâche sa victime ; sans ce message, une saisie interrompue irait à son terme chez elle.
func _on_attack_released() -> void:
	var peer: int = _held_peer
	_held_peer = 0
	if peer != 0 and not _monster.is_puppet() and NetPeers.world_ready.has(peer) and multiplayer.get_peers().has(peer):
		_rpc_release_me.rpc_id(peer)


## Chez la victime : la marionnette joue la séquence de capture sur le joueur local.
@rpc("authority", "reliable")
func _rpc_attack_me() -> void:
	var me: Node3D = _monster.local_player()
	if me == null or _monster.attack.active:
		return
	var eye: Vector3 = me.global_position + Vector3.UP * 1.5
	var cam: Node3D = me.get_node_or_null(^"Head/Camera3D") as Node3D
	if cam != null:
		eye = cam.global_position
	_monster.face_now(me.global_position)
	_monster.attack.start(me, eye, _monster.locomotion, _monster.audio)


## Chez la victime : la vue et le contrôle lui sont rendus (sans effet si la séquence est déjà finie).
@rpc("authority", "reliable")
func _rpc_release_me() -> void:
	_monster.attack.release()
