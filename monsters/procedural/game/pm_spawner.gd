class_name PMSpawner
extends Node3D
## Apparitions de monstres procéduraux pendant la partie (après la camionnette d'intro) :
## toutes les SPAWN_INTERVAL secondes, l'hôte tire un joueur au hasard, une graine de monstre
## VRAIMENT aléatoire (exception voulue au déterminisme : c'est un événement de jeu, pas le monde)
## et un point à SPAWN_DISTANCE m de ce joueur (PMSpawnPoint).
## Réseau : l'hôte décide et diffuse (id, graine, position, cap) ; chaque machine construit le
## monstre chez elle depuis la graine (génome déterministe) ; seul l'hôte fait tourner les cerveaux,
## il envoie l'état visible de tous ses monstres NetConfig.STATE_RATE fois par seconde, et leurs
## gestes (fiable). Un client dont le monde devient prêt reçoit les monstres existants (send_all_to).
## Construction : phénotype, corps et maillage sur un fil de travail (ProcMonster.prebuild), les
## nœuds sur le fil principal ; la voix est déjà synthétisée en tâche de fond par PMAudio.
## Limite : MAX_ALIVE monstres ; au-delà, l'hôte retire celui qui est hors de vue de tous et le plus
## loin de tous les joueurs (à défaut, le plus loin), le plus ancien à égalité.
## Pilotage externe (directeur d'événements de la survie) : auto_spawn coupe la minuterie,
## spawn_interval règle son rythme, spawn_near(joueur, distance, graine) fait apparaître un monstre
## précis près d'un joueur précis.

const SPAWN_INTERVAL: float = 30.0
const SPAWN_DISTANCE: float = 40.0
const MAX_ALIVE: int = 8
## Vue d'un joueur : demi-angle (degrés) et portée (m) au-delà de laquelle on ne voit plus rien.
const VIEW_HALF_ANGLE: float = 55.0
const VIEW_RANGE: float = 70.0

signal spawned(m: ProcMonster)

var active: bool = false
## Minuterie automatique (une apparition toutes les spawn_interval s) ; faux : apparitions à la demande.
var auto_spawn: bool = true
var spawn_interval: float = SPAWN_INTERVAL:
	set(v):
		spawn_interval = maxf(v, 1.0)
		_timer = minf(_timer, spawn_interval)
var pm_world: PMGameWorld
## Monstres vivants par id réseau.
var monsters: Dictionary[int, ProcMonster] = {}
## Mesures : temps d'assemblage sur le fil principal (ms), dernier et pire.
var last_main_ms: float = 0.0
var worst_main_ms: float = 0.0

var _timer: float = SPAWN_INTERVAL
var _next_id: int = 1
var _rng := RandomNumberGenerator.new()
## Constructions en cours : [tâche, id, graine, position, cap, porte-résultat (Array)].
var _tasks: Array[Array] = []
var _born: Dictionary[int, float] = {}
var _clock: float = 0.0
var _sync: PMSpawnSync


func _ready() -> void:
	_rng.randomize()  # graines vraiment aléatoires, différentes à chaque apparition
	_sync = PMSpawnSync.new()
	_sync.name = &"Sync"
	_sync.spawner = self
	add_child(_sync)


func is_host() -> bool:
	return NetPeers.is_host(self)


## Nouveau monde généré : monde des monstres (sol, navigation), sans monstre. Pas d'apparition
## avant start().
func bind_world(ctx: GenContext) -> void:
	clear()
	pm_world = PMGameWorld.new(self, ctx)


## Début des apparitions (sortie de la camionnette).
func start() -> void:
	active = true
	_timer = spawn_interval


## Retire tous les monstres (nouveau monde) et arrête les apparitions.
func clear() -> void:
	active = false
	for id: int in monsters.keys():
		remove_local(id)
	for t: Array in _tasks:
		t[1] = -1  # résultat jeté à la fin de la tâche
	_born.clear()


func _process(delta: float) -> void:
	_clock += delta
	if pm_world != null:
		pm_world.update(delta)
	_collect_tasks()
	if not active or not auto_spawn or pm_world == null or not is_host():
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = spawn_interval
		spawn_random()


## Hôte : une apparition maintenant (joueur, graine et direction au hasard). Rend l'id ou -1.
func spawn_random() -> int:
	if pm_world == null:
		return -1
	var players: Array[Node3D] = pm_world.players()
	if players.is_empty():
		return -1
	return spawn_near(players[_rng.randi_range(0, players.size() - 1)])


## Hôte : un monstre à `distance` m de `target` (direction au hasard), tourné vers lui ; graine
## donnée (>= 0 : monstre choisi, ex. filtré sur ses gènes) ou aléatoire. Rend l'id ou -1.
func spawn_near(target: Node3D, distance: float = SPAWN_DISTANCE, seed_value: int = -1) -> int:
	if pm_world == null or target == null or not is_host():
		return -1
	var found: Array = PMSpawnPoint.find(pm_world, target.global_position, distance, _rng)
	if not found[0]:
		return -1
	while alive_count() >= MAX_ALIVE:
		var victim: int = pick_victim()
		if victim < 0:
			break
		despawn(victim)
	var pos: Vector3 = found[1]
	var to: Vector3 = target.global_position - pos
	var yaw: float = atan2(to.x, to.z)
	if seed_value < 0:
		seed_value = _rng.randi() & 0x7fffffff
	var id: int = _next_id
	_next_id += 1
	_sync.broadcast_spawn(id, seed_value, pos, yaw)
	spawn_local(id, seed_value, pos, yaw)
	return id


## Monstres vivants ou en construction.
func alive_count() -> int:
	var n: int = monsters.size()
	for t: Array in _tasks:
		if int(t[1]) >= 0:
			n += 1
	return n


## Toutes machines : lance la construction du monstre id depuis sa graine.
func spawn_local(id: int, seed_value: int, pos: Vector3, yaw: float) -> void:
	if monsters.has(id):
		return
	for t: Array in _tasks:
		if int(t[1]) == id:
			return
	_next_id = maxi(_next_id, id + 1)
	var holder: Array = []
	var task: int = WorkerThreadPool.add_task(func() -> void:
		holder.append(ProcMonster.prebuild(PMGenome.from_seed(seed_value))), false, "Monstre procédural")
	_tasks.append([task, id, seed_value, pos, yaw, holder])


## Fin des constructions : assemblage des nœuds sur le fil principal (mesuré).
func _collect_tasks() -> void:
	for i: int in range(_tasks.size() - 1, -1, -1):
		var t: Array = _tasks[i]
		if not WorkerThreadPool.is_task_completed(int(t[0])):
			continue
		WorkerThreadPool.wait_for_task_completion(int(t[0]))
		_tasks.remove_at(i)
		var holder: Array = t[5]
		if int(t[1]) < 0 or pm_world == null or holder.is_empty():
			continue
		_assemble(int(t[1]), holder[0], t[3], float(t[4]))


func _assemble(id: int, data: Dictionary, pos: Vector3, yaw: float) -> void:
	var t0: int = Time.get_ticks_usec()
	var m := ProcMonster.new()
	m.puppet = not is_host()
	add_child(m)
	m.global_position = pos
	m.rotation.y = yaw
	pm_world.monsters.append(m)
	m.setup_prebuilt(data, pm_world, {}, not m.puppet)
	m.name = StringName("PM%d_%d" % [id, m.genome.seed_id])
	monsters[id] = m
	_born[id] = _clock
	if not m.puppet:
		m.action_started.connect(_sync.on_action.bind(id))
	last_main_ms = float(Time.get_ticks_usec() - t0) / 1000.0
	worst_main_ms = maxf(worst_main_ms, last_main_ms)
	spawned.emit(m)


## Hôte : retire un monstre chez tous.
func despawn(id: int) -> void:
	_sync.broadcast_despawn(id)
	remove_local(id)


func remove_local(id: int) -> void:
	for t: Array in _tasks:
		if int(t[1]) == id:
			t[1] = -1
	var m: ProcMonster = monsters.get(id)
	monsters.erase(id)
	_born.erase(id)
	if m != null and is_instance_valid(m):
		if pm_world != null:
			pm_world.forget(m)
		m.queue_free()


## Monstre à retirer quand la limite est atteinte : hors de vue de tous, le plus loin de tous les
## joueurs ; à égalité, le plus ancien. À défaut (tous en vue), le plus loin. -1 : aucun.
func pick_victim() -> int:
	var best: int = -1
	var best_score: float = -INF
	var players: Array[Node3D] = pm_world.players()
	for id: int in monsters:
		var m: ProcMonster = monsters[id]
		var d: float = INF
		var seen: bool = false
		for p: Node3D in players:
			d = minf(d, m.global_position.distance_to(p.global_position))
			seen = seen or _in_view(p, m.global_position + Vector3.UP)
		var age: float = _clock - float(_born.get(id, _clock))
		var score: float = d + age * 0.05 - (1000.0 if seen else 0.0)
		if score > best_score:
			best_score = score
			best = id
	return best


static func _in_view(p: Node3D, point: Vector3) -> bool:
	var cam: Node3D = p.get_node_or_null(^"Head/Camera3D") as Node3D
	var eye: Vector3 = PMGameWorld.eye_of(p)
	var to: Vector3 = point - eye
	if to.length() > VIEW_RANGE:
		return false
	var fwd: Vector3 = -(cam.global_transform.basis.z if cam != null else p.global_transform.basis.z)
	return rad_to_deg(fwd.angle_to(to)) < VIEW_HALF_ANGLE


## Hôte : un client vient d'avoir son monde prêt, il reçoit les monstres existants.
func send_all_to(peer: int) -> void:
	if not is_host():
		return
	for id: int in monsters:
		var m: ProcMonster = monsters[id]
		_sync.send_spawn_to(peer, id, m.genome.seed_id, m.global_position, m.rotation.y)
	for t: Array in _tasks:
		if int(t[1]) >= 0:
			_sync.send_spawn_to(peer, int(t[1]), int(t[2]), t[3], float(t[4]))


func _exit_tree() -> void:
	for t: Array in _tasks:
		WorkerThreadPool.wait_for_task_completion(int(t[0]))
	_tasks.clear()
