class_name PMSpawnSync
extends Node
## Réseau des monstres procéduraux (enfant « Sync » du PMSpawner, même chemin chez tous).
## Hôte -> clients dont le monde est prêt (NetPeers.world_ready) :
## - apparition (id, graine, position, cap) et disparition, fiables ;
## - état visible de tous les monstres, NetConfig.STATE_RATE fois par seconde, non fiable :
##   position, cap, vitesse, excitation, figé, regard, exposition à la lampe, visage caché ;
## - gestes (attaque, cri, flinch...), fiables.
## Client : marionnettes (ProcMonster.puppet) qui rejoignent en douceur l'état reçu.
## En solo, personne à qui envoyer : rien ne part.

var spawner: PMSpawner
var _timer: float = 0.0
## Dernier état reçu par id : [position, cap, vitesse].
var _targets: Dictionary[int, Array] = {}


func broadcast_spawn(id: int, seed_value: int, pos: Vector3, yaw: float) -> void:
	NetPeers.send(self, NetPeers.world_ready, &"_rpc_spawn", [id, seed_value, pos, yaw])


func send_spawn_to(peer: int, id: int, seed_value: int, pos: Vector3, yaw: float) -> void:
	NetPeers.send(self, PackedInt32Array([peer]), &"_rpc_spawn", [id, seed_value, pos, yaw])


func broadcast_despawn(id: int) -> void:
	NetPeers.send(self, NetPeers.world_ready, &"_rpc_despawn", [id])


## Hôte : un monstre fait un geste.
func on_action(action: StringName, id: int) -> void:
	NetPeers.send(self, NetPeers.world_ready, &"_rpc_action", [id, String(action)])


@rpc("authority", "reliable")
func _rpc_spawn(id: int, seed_value: int, pos: Vector3, yaw: float) -> void:
	if spawner.pm_world != null:
		spawner.spawn_local(id, seed_value, pos, yaw)


@rpc("authority", "reliable")
func _rpc_despawn(id: int) -> void:
	_targets.erase(id)
	spawner.remove_local(id)


@rpc("authority", "reliable")
func _rpc_action(id: int, action: String) -> void:
	var m: ProcMonster = spawner.monsters.get(id)
	if m != null and is_instance_valid(m):
		m.play_action(StringName(action))


## Instantané de tous les monstres (hôte).
func snapshot() -> Array:
	var out: Array = []
	for id: int in spawner.monsters:
		var m: ProcMonster = spawner.monsters[id]
		var an: PMAnimator = m.animator
		out.append([id, m.global_position, m.rotation.y, m.velocity,
				PackedFloat32Array([m.excitement, m.light_exposure, an.look_weight, an.hide_face, an.curious]),
				m.frozen, an.look_target])
	return out


@rpc("authority", "unreliable_ordered")
func _rpc_states(states: Array) -> void:
	apply_states(states)


## Client : applique un instantané reçu aux marionnettes.
func apply_states(states: Array) -> void:
	for s: Array in states:
		if s.size() < 7:
			continue
		var id: int = int(s[0])
		var m: ProcMonster = spawner.monsters.get(id)
		if m == null or not is_instance_valid(m):
			continue
		var pos: Vector3 = s[1]
		if not _targets.has(id) or pos.distance_to(m.global_position) > 8.0:
			m.global_position = pos
			m.rotation.y = float(s[2])
		_targets[id] = [pos, float(s[2]), s[3]]
		var f: PackedFloat32Array = s[4]
		m.excitement = f[0]
		m.light_exposure = f[1]
		m.frozen = bool(s[5])
		m.look_at_point(s[6], f[2])
		m.animator.hide_face = f[3]
		m.animator.curious = f[4]


func _physics_process(delta: float) -> void:
	if spawner == null:
		return
	if not spawner.is_host():
		_follow(delta)
		return
	if NetPeers.world_ready.is_empty() or spawner.monsters.is_empty():
		return
	_timer -= delta
	if _timer > 0.0:
		return
	_timer = 1.0 / NetConfig.STATE_RATE
	NetPeers.send(self, NetPeers.world_ready, &"_rpc_states", [snapshot()])


## Marionnettes : rejoignent en douceur la position reçue ; la vitesse anime les pas.
func _follow(delta: float) -> void:
	var w: float = 1.0 - exp(-12.0 * delta)
	for id: int in _targets.keys():
		var m: ProcMonster = spawner.monsters.get(id)
		if m == null or not is_instance_valid(m):
			_targets.erase(id)
			continue
		var t: Array = _targets[id]
		var vel: Vector3 = t[2]
		m.global_position = m.global_position.lerp((t[0] as Vector3) + vel * 0.05, w)
		m.rotation.y = lerp_angle(m.rotation.y, float(t[1]), w)
		m.velocity = vel
