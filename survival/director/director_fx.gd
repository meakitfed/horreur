class_name DirectorFx
extends Node3D
## Ce que le directeur fait apparaître chez tous (nœud « Fx » du Director, chemin identique sur
## chaque machine) : sons positionnés (« dir_sound ») et monstres de base (« dir_monster », renvoyés
## aux arrivées tardives). L'hôte décide (Director) et diffuse via SurvivalSync ; sans sync (tests),
## tout s'applique localement.

const SOUND := &"dir_sound"
const MONSTER := &"dir_monster"

var sync: SurvivalSync
var _monsters := Node3D.new()
var _next: int = 1


func _init() -> void:
	name = &"Fx"
	_monsters.name = &"Monsters"
	add_child(_monsters)


func bind(s: SurvivalSync) -> void:
	sync = s
	s.on_public(SOUND, _apply_sound)
	s.on_public(MONSTER, _apply_monster)
	s.on_late_join(_send_monsters)


func _send(kind: StringName, args: Array) -> void:
	if sync != null and sync.is_inside_tree():
		sync.broadcast(kind, args)
	elif kind == SOUND:
		_apply_sound(args)
	else:
		_apply_monster(args)


# --------------------------------------------------------------------------- sons

func play_sound(stream: AudioStream, pos: Vector3, repeats: int, interval: float, volume_db: float, pitch: float) -> void:
	if stream == null or stream.resource_path == "":
		return
	_send(SOUND, [stream.resource_path, pos, repeats, interval, volume_db, pitch])


func _apply_sound(args: Array) -> void:
	if args.size() < 6 or not ResourceLoader.exists(str(args[0])):
		return
	var player := AudioStreamPlayer3D.new()
	player.stream = load(str(args[0])) as AudioStream
	player.volume_db = float(args[4])
	player.pitch_scale = maxf(float(args[5]), 0.05)
	player.max_distance = 60.0
	add_child(player)
	player.global_position = args[1]
	var left: Array[int] = [maxi(int(args[2]), 1)]
	var interval: float = maxf(float(args[3]), 0.05)
	var timer := Timer.new()
	timer.wait_time = interval
	player.add_child(timer)
	timer.timeout.connect(func() -> void:
		left[0] -= 1
		if left[0] <= 0:
			player.queue_free()
		else:
			player.play())
	player.play()
	timer.start()


# --------------------------------------------------------------------------- monstres de base

## Hôte : crée un monstre de base chez tous ; rend son nom.
func spawn_def(def: MonsterDef, pos: Vector3, yaw: float) -> String:
	var n: int = _next
	_send(MONSTER, [String(def.id), n, pos, yaw])
	return "DM%d" % n


func _apply_monster(args: Array) -> void:
	if args.size() < 4:
		return
	var n: int = int(args[1])
	_next = maxi(_next, n + 1)
	var node_name: String = "DM%d" % n
	if _monsters.has_node(NodePath(node_name)):
		return
	var def: MonsterDef = _def(StringName(str(args[0])))
	if def == null:
		return
	var m: Monster = def.spawn_under(_monsters, node_name, Transform3D(Basis(Vector3.UP, float(args[3])), args[2]))
	m.set_meta(&"director_def", def.id)


static func _def(id: StringName) -> MonsterDef:
	for d: MonsterDef in MonsterRegistry.DEFS:
		if d.id == id:
			return d
	return null


func _send_monsters(peer: int) -> void:
	for m: Node in _monsters.get_children():
		if m is Node3D and m.has_meta(&"director_def") and not m.is_queued_for_deletion():
			var n: int = int(String(m.name).trim_prefix("DM"))
			sync.send_public_to(peer, MONSTER, [String(m.get_meta(&"director_def")), n, (m as Node3D).global_position, (m as Node3D).rotation.y])


func monster_count() -> int:
	var c: int = 0
	for m: Node in _monsters.get_children():
		if not m.is_queued_for_deletion():
			c += 1
	return c


## Nouveau monde : tous les monstres du directeur retirés (chaque machine le fait de son côté).
func clear_monsters() -> void:
	for m: Node in _monsters.get_children():
		m.queue_free()
