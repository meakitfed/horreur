class_name CompanionGame
extends Node3D
## Compagnons de la partie (nœud « Companions » sous la scène de partie, même chemin chez tous). Hôte = autorité.
## main.gd appelle : start(ctx) quand le joueur local descend de la camionnette (l'hôte place alors un chien ; rien
## avant, il n'aboie pas pendant l'intro), clear() avant un nouveau monde, send_all_to(pair) quand le monde d'un
## client est prêt. Partie finie : les compagnons s'arrêtent.
## Chaque machine construit le compagnon (_build) : Companion, CompanionCare, CompanionSync ; l'hôte a en plus
## les messages (CompanionNews).

signal spawned(companion: Companion)

const NODE_NAME := &"Companions"
## Nouvel essai (s) tant qu'aucun point ne convient (carte de navigation pas encore prête…).
const RETRY := 0.5

var players: Node
var survival: SurvivalGame
var def: CompanionDef = CompanionRegistry.DEFS[0]
## Compagnons présents, par numéro ; un numéro ne sert qu'une fois, même d'un monde à l'autre.
var companions: Dictionary[int, Companion] = {}
## Hôte : hasard du placement et des caractères ; graine fixable par un test avant start().
var rng := RandomNumberGenerator.new()

var _news: Dictionary[int, CompanionNews] = {}
var _next_id: int = 1
## Monde où placer un compagnon (null : rien à faire).
var _pending: GenContext
var _retry_in: float = 0.0


static func create(p_players: Node, p_survival: SurvivalGame) -> CompanionGame:
	var g := CompanionGame.new()
	g.name = NODE_NAME
	g.players = p_players
	g.survival = p_survival
	g.rng.randomize()
	return g


func _ready() -> void:
	survival.run.ended.connect(func(_won: bool, _day: int) -> void: _stop())
	if NetPeers.is_host(self):
		survival.weapons.impact.connect(_on_impact)
		OrderParser.warm_up(def.order_set)  # Pendant l'intro : la première phrase ne coûte plus rien.


## Le compagnon de la partie (null : pas encore là).
func first() -> Companion:
	for c: Companion in companions.values():
		return c
	return null


## Les joueurs sont sur place.
func start(ctx: GenContext) -> void:
	if NetPeers.is_host(self) and companions.is_empty() and not survival.run.is_over:
		_pending = ctx
		_retry_in = 0.0


## Retire tout (nouveau monde), sur chaque machine.
func clear() -> void:
	_pending = null
	for c: Companion in companions.values():
		remove_child(c)
		c.queue_free()
	companions.clear()
	_news.clear()


## Hôte : un pair dont le monde vient d'être prêt ; l'état suit quand sa marionnette se présente (CompanionSync).
func send_all_to(peer: int) -> void:
	for id: int in companions:
		_rpc_spawn.rpc_id(peer, _spawn_args(id))


## Hôte : fait apparaître un compagnon ici, chez tous.
func spawn_at(point: Vector3, yaw: float) -> Companion:
	var id: int = _next_id
	var dog_name: String = def.names[rng.randi() % def.names.size()] if not def.names.is_empty() else def.name
	var c: Companion = _build(id, def, dog_name, point, yaw)
	NetPeers.send(self, NetPeers.world_ready, &"_rpc_spawn", [_spawn_args(id)])
	return c


func _physics_process(delta: float) -> void:
	if _pending == null:
		return
	_retry_in -= delta
	if _retry_in > 0.0:
		return
	_retry_in = RETRY
	var center: Vector3 = _pending.spawn.origin
	var here: Array[Node3D] = []
	for p: Node in players.get_children():
		if p is Node3D and p.is_in_group(&"player"):
			here.append(p as Node3D)
	var at: Vector3 = CompanionSpawnPoint.find(get_world_3d(), _pending, center, def.tuning.spawn_distance, here, rng)
	if at.is_finite():
		_pending = null
		spawn_at(at, rng.randf_range(-PI, PI))


func _spawn_args(id: int) -> Array:
	var c: Companion = companions[id]
	return [id, c.def.id, c.dog_name, c.global_position, c.rotation.y]


@rpc("authority", "reliable")
func _rpc_spawn(args: Array) -> void:
	var kind: CompanionDef = CompanionRegistry.find(StringName(args[1]))
	if kind != null and not companions.has(int(args[0])):
		_build(int(args[0]), kind, str(args[2]), args[3] as Vector3, float(args[4]))


func _build(id: int, kind: CompanionDef, dog_name: String, at: Vector3, yaw: float) -> Companion:
	_next_id = maxi(_next_id, id + 1)
	var c: Companion = Companion.create(kind, players, survival)
	c.name = "%s_%d" % [kind.id, id]
	c.dog_name = dog_name
	c.rng.seed = rng.randi()
	c.position = at
	c.rotation.y = yaw
	companions[id] = c
	add_child(c)
	CompanionCare.attach(c)
	CompanionSync.attach(c)
	if NetPeers.is_host(self):
		_news[id] = CompanionNews.new(c)
		if WeatherController.active != null:
			c.bind_weather(WeatherController.active)
	if survival.run.is_over:
		_stop()
	spawned.emit(c)
	return c


## Un coup ou un objet lancé près d'eux les fait sursauter (CMP-9) ; celui qui l'a reçu réagit autrement.
func _on_impact(at: Vector3, target: Node3D) -> void:
	for c: Companion in companions.values():
		if target == null or not c.is_ancestor_of(target):
			c.hear_blow(at)


## Partie finie : plus de cerveau, de voix ni d'envois.
func _stop() -> void:
	_pending = null
	for c: Companion in companions.values():
		c.process_mode = Node.PROCESS_MODE_DISABLED
