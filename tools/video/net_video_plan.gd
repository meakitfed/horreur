extends RefCounted
## Mise en scène de la vidéo réseau (tools/video/net_video.gd), chez l'hôte : choisit un terrain dégagé
## près du point d'apparition et une porte d'entrée fermée, éclaire la scène pour la caméra, puis
## déroule la chronologie (ordres aux joueurs par video_bot.gd, objets donnés par l'hôte, caméra).
## A et B : les deux coéquipiers ; H : l'hôte (vue subjective à la fin).

const CHANNEL := &"video"
## Avance (s) de la chronologie sur le début de l'enregistrement (placements initiaux).
const LEAD := 3.0
const UP := Vector3.UP

## Sous-titres de la vidéo : [instant (s), texte].
var captions: Array = []

var _main: Node
var _game: SurvivalGame
var _tree: SceneTree
var _space: PhysicsDirectSpaceState3D
var _a: int
var _b: int
var _cam: Camera3D
var _env: Environment
var _plan: Array = []  # [instant, Callable], trié
var _next: int = 0
var _start_ms: int = 0
var _cam_pos := Vector3.ZERO
var _cam_at := Vector3.ZERO
var _follow: Array[int] = []
## Joueurs qui fixent la caméra, et prochain envoi de sa position (ms).
var _watchers: Array[int] = []
var _watch_ms: int = 0
var _cam_smooth_pos := Vector3.ZERO
var _cam_smooth_at := Vector3.ZERO
var _hud: Array[CanvasLayer] = []

# Terrain : origine au sol, axe dégagé (vers la caméra) et sa droite.
var o := Vector3.ZERO
var d := Vector3.FORWARD
var r := Vector3.RIGHT
var _door: HouseDoor
var _door_c := Vector3.ZERO  # bas du battant, au milieu
var _door_n := Vector3.ZERO  # vers l'extérieur


func build(main: Node, ids: Array[int]) -> bool:
	_main = main
	_tree = main.get_tree()
	_game = main.get_node("Survival") as SurvivalGame
	_space = main.get_viewport().find_world_3d().direct_space_state
	_a = ids[0]
	_b = ids[1]
	_pick_ground()
	_pick_door()
	_light()
	_timeline()
	_plan.sort_custom(func(x: Array, y: Array) -> bool: return float(x[0]) < float(y[0]))
	_start_ms = Time.get_ticks_msec()
	print("VIDEO : terrain %s axe %s, porte %s" % [o, d, str(_main.get_path_to(_door)) if _door != null else "aucune"])
	return true


## Joue la chronologie jusqu'à l'instant t (INF : jusqu'au bout), en tenant la caméra à jour.
func run_until(t: float) -> void:
	while true:
		var now: float = (Time.get_ticks_msec() - _start_ms) / 1000.0 - LEAD
		while _next < _plan.size() and float(_plan[_next][0]) <= now:
			(_plan[_next][1] as Callable).call()
			_next += 1
		if now >= t or (_next >= _plan.size() and t == INF):
			return
		_update_cam()
		await _tree.process_frame


# --------------------------------------------------------------------------- chronologie

func _timeline() -> void:
	# Placements (avant l'enregistrement) : A à gauche, B à droite, face à la caméra ; H derrière elle.
	_at(-2.5, func() -> void:
		_tp(_a, o - r * 1.2, d)
		_tp(_b, o + r * 1.2, d)
		_tp(1, o + d * 7.0 - r * 3.0, -d)
		_shot(d * 4.6 + UP * 1.7, UP * 1.0, [_a, _b] as Array[int]))
	_say(0.0, "Partie en réseau, 3 joueurs : le regard des coéquipiers")
	_at(0.5, func() -> void: _cmd(_a, &"look", [o - r * 5.0 + UP * 1.2]))
	_at(1.0, func() -> void: _cmd(_b, &"spin", [1.25]))
	_at(2.0, func() -> void: _cmd(_a, &"look", [o + r * 4.0 + d * 1.0 + UP * 3.5]))
	_at(3.4, func() -> void: _cmd(_a, &"look", [o + d * 1.4 - r * 1.0]))
	_at(4.8, func() -> void: _watch(_a))
	_say(4.8, "A fixe la caméra ; B tourne sur place")
	_at(6.0, func() -> void: _watch(_b))
	# Locomotion.
	_at(7.6, func() -> void:
		_tp(_a, o - d * 6.0, d)
		_tp(_b, o + r * 4.5 + d * 1.5, d))
	_at(8.0, func() -> void: _shot(d * 6.5 + r * 2.0 + UP * 1.9, UP * 0.9, [_a, _b] as Array[int]))
	_say(8.0, "Marche vers la caméra (A), pas chassés (B)")
	_at(8.3, func() -> void:
		_watch(_a)
		_cmd(_a, &"move", [Vector2(0, -1), false, false])
		_watch(_b)
		_cmd(_b, &"move", [Vector2(-1, 0), false, false]))
	_at(10.8, func() -> void:
		_cmd(_a, &"move", [Vector2.ZERO, false, false])
		_cmd(_b, &"move", [Vector2.ZERO, false, false]))
	_say(11.4, "Marche arrière (A), course (B)")
	_at(11.0, func() -> void: _cmd(_b, &"look", [o + r * 30.0 + d * 1.5 + UP * 1.6]))
	_at(11.4, func() -> void: _cmd(_a, &"move", [Vector2(0, 1), false, false]))
	_at(11.8, func() -> void: _cmd(_b, &"move", [Vector2(0, -1), true, false]))
	_at(13.2, func() -> void: _cmd(_b, &"move", [Vector2.ZERO, false, false]))
	_at(14.0, func() -> void:
		_cmd(_a, &"move", [Vector2.ZERO, false, true])
		_cmd(_b, &"look", [o - r * 10.0 + UP * 1.6]))
	_say(14.4, "Accroupis : marche en diagonale (A), retour (B)")
	_at(14.6, func() -> void:
		_cmd(_a, &"move", [Vector2(-0.7, -0.7), false, true])
		_cmd(_b, &"move", [Vector2(0, -1), false, false]))
	_at(17.0, func() -> void: _cmd(_b, &"move", [Vector2.ZERO, false, true]))
	_at(18.2, func() -> void: _cmd(_a, &"move", [Vector2.ZERO, false, false]))
	_at(19.0, func() -> void: _cmd(_b, &"move", [Vector2.ZERO, false, false]))
	# Objets.
	var knife: Vector3 = _ground(o + r * 0.7 + d * 0.8)
	_at(19.5, func() -> void:
		_tp(_a, o - r * 0.9, d)
		_tp(_b, o + r * 0.9, d)
		_watch(_a)
		_watch(_b))
	_at(20.0, func() -> void:
		_shot(d * 3.4 + r * 0.5 + UP * 1.6, UP * 1.0, [_a, _b] as Array[int])
		_give(_b, &"planches")
		_give(_a, &"conserve"))
	_say(20.0, "Objets en main : planches à deux mains (B), conserve (A)")
	_at(21.3, func() -> void: _cmd(_b, &"look", [o + r * 20.0 + UP * 1.5]))
	_at(21.8, func() -> void: _cmd(_b, &"move", [Vector2(0, -1), false, false]))
	_at(22.0, func() -> void: _cmd(_a, &"use", []))
	_say(22.0, "A mange")
	_at(23.0, func() -> void:
		_cmd(_b, &"move", [Vector2.ZERO, false, false])
		_cmd(_b, &"look", [o - r * 20.0 + UP * 1.5]))
	_at(23.8, func() -> void: _cmd(_b, &"move", [Vector2(0, -1), false, false]))
	_at(24.6, func() -> void: _give(_a, &"pilule_rouge"))
	_at(25.0, func() -> void:
		_cmd(_b, &"move", [Vector2.ZERO, false, false])
		_watch(_b))
	_at(25.4, func() -> void: _cmd(_a, &"use", []))
	_say(25.4, "A prend une pilule")
	_at(26.0, func() -> void:
		_give(_b, &"")
		_game.sync.broadcast(&"dropped", ["d:video", ItemStack.new(&"couteau").to_array(), knife]))
	_at(26.6, func() -> void: _cmd(_b, &"look", [knife]))
	_at(27.6, func() -> void: _cmd(_b, &"pickup", ["d:video", knife]))
	_say(27.6, "B ramasse un couteau")
	_at(29.2, func() -> void:
		_watch(_b)
		_cmd(_a, &"look", [_b]))
	_at(29.8, func() -> void: _cmd(_b, &"gesture", [&"wave", Vector3.INF]))
	# Porte.
	if _door != null:
		var side: Vector3 = _door_n.cross(UP).normalized()
		var cam4: Vector3 = _door_c + _door_n * 3.6 + side * 1.8 + UP * 1.6
		var stand: Vector3 = _ground(_door_c + _door_n * 0.8)
		_at(31.6, func() -> void:
			_tp(_a, stand, -_door_n)
			_cmd(_a, &"look", [_door_c + UP * 1.1]))
		_at(32.0, func() -> void: _shot(cam4, _door_c + _door_n * 0.4 + UP * 1.0))
		_say(32.0, "A ouvre une porte")
		_at(33.0, func() -> void: _cmd(_a, &"door", [str(_main.get_path_to(_door))]))
		_at(35.5, func() -> void:
			_cmd(_a, &"look", [_door_c - _door_n * 6.0 + UP * 1.5])
			_cmd(_a, &"move", [Vector2(0, -1), false, false]))
		_at(37.0, func() -> void: _cmd(_a, &"move", [Vector2.ZERO, false, false]))
	# Vue subjective de l'hôte, barre de fer en main.
	_at(38.4, func() -> void:
		_tp(1, o + d * 3.2, -d)
		_tp(_a, o - r * 0.9, d)
		_tp(_b, o + r * 0.9, d)
		_give(1, &"barre_de_fer")
		_cmd(1, &"look", [o + UP * 1.4]))
	_at(39.0, func() -> void: _first_person())
	_say(39.0, "Vue de l'hôte, barre de fer en main")
	_at(39.6, func() -> void: _cmd(_a, &"look", [1]))
	_at(40.4, func() -> void: _cmd(_b, &"look", [1]))
	_at(41.0, func() -> void: _cmd(1, &"look", [_a]))
	_at(42.0, func() -> void: _cmd(_b, &"gesture", [&"wave", Vector3.INF]))
	_at(42.4, func() -> void: _cmd(1, &"look", [_b]))
	_at(43.6, func() -> void:
		_cmd(1, &"look", [_a])
		_cmd(1, &"move", [Vector2(0, -0.5), false, false]))
	_at(44.8, func() -> void: _cmd(1, &"move", [Vector2.ZERO, false, false]))
	_at(45.4, func() -> void: _cmd(1, &"gesture", [&"strike", Vector3.INF]))
	_at(47.0, func() -> void: _cmd(1, &"look", [_ground(o + d * 1.6) + UP * 0.3]))
	_at(48.4, func() -> void:
		_cmd(1, &"look", [_a])
		_cmd(_a, &"move", [Vector2.ZERO, false, true]))
	_at(50.2, func() -> void: _cmd(_a, &"move", [Vector2.ZERO, false, false]))
	_at(52.0, func() -> void: pass)


func _at(t: float, f: Callable) -> void:
	_plan.append([t, f])


func _say(t: float, text: String) -> void:
	captions.append([t, text])


func _cmd(peer: int, verb: StringName, args: Array) -> void:
	if verb in [&"look", &"spin", &"tp"]:
		_watchers.erase(peer)
	_game.sync.broadcast(CHANNEL, [peer, verb] + args)


## Le joueur regarde la caméra (suivie : sa position est renvoyée régulièrement).
func _watch(peer: int) -> void:
	_cmd(peer, &"look", [_cam_smooth_pos])
	_watchers.append(peer)


## Place un joueur, tourné vers facing (horizontal).
func _tp(peer: int, pos: Vector3, facing: Vector3) -> void:
	_cmd(peer, &"tp", [_ground(pos) + UP * 0.05, atan2(-facing.x, -facing.z)])
	_cmd(peer, &"look", [null])
	_cmd(peer, &"move", [Vector2.ZERO, false, false])


## Hôte : met l'objet id dans l'emplacement en main du pair (vide : main vide).
func _give(peer: int, id: StringName) -> void:
	var inv: Inventory = _game.items.inventory_of(peer)
	_game.items.set_slot(peer, inv.selected, ItemStack.new(id) if id != &"" else null)


# --------------------------------------------------------------------------- caméra et lumière

## Plan fixe (pos -> at), ou, si follow donne des pairs, plan qui les suit : pos et at sont alors
## des décalages depuis leur centre (au sol).
func _shot(pos: Vector3, at: Vector3, follow: Array[int] = []) -> void:
	_cam_pos = pos
	_cam_at = at
	_follow = follow
	_cam.current = true
	_cam_smooth_at = _frame_at()
	_cam_smooth_pos = _frame_pos()
	_cam.look_at_from_position(_cam_smooth_pos, _cam_smooth_at)
	for c: CanvasLayer in _hud:
		c.visible = false


func _center() -> Vector3:
	if _follow.is_empty():
		return Vector3.ZERO
	var sum := Vector3.ZERO
	for peer: int in _follow:
		sum += (_main.get_node("Players").get_node(str(peer)) as Node3D).global_position
	return sum / float(_follow.size())


func _frame_at() -> Vector3:
	return _center() + _cam_at if not _follow.is_empty() else _cam_at


func _frame_pos() -> Vector3:
	return _center() + _cam_pos if not _follow.is_empty() else _cam_pos


func _first_person() -> void:
	var me: Node = _main.get_node("Players/1")
	var cam: Camera3D = me.get_node(^"Head/Camera3D") as Camera3D
	cam.environment = _env
	cam.current = true
	for c: CanvasLayer in _hud:
		c.visible = true


func _update_cam() -> void:
	if not _cam.current:
		return
	var w: float = 1.0 - exp(-2.5 * _tree.root.get_process_delta_time())
	_cam_smooth_at = _cam_smooth_at.lerp(_frame_at(), w)
	_cam_smooth_pos = _cam_smooth_pos.lerp(_frame_pos(), w)
	_cam.look_at_from_position(_cam_smooth_pos, _cam_smooth_at)
	if Time.get_ticks_msec() > _watch_ms:
		_watch_ms = Time.get_ticks_msec() + 200
		for peer: int in _watchers:
			_game.sync.broadcast(CHANNEL, [peer, &"look", _cam_smooth_pos])


## Environnement de la caméra : la nuit du jeu, mais assez de lumière pour lire les corps.
func _light() -> void:
	_cam = Camera3D.new()
	_cam.fov = 55.0
	_cam.cull_mask &= ~PlayerAvatar.LOCAL_LAYER
	_main.add_child(_cam)
	for n: Node in _tree.root.find_children("*", "WorldEnvironment", true, false):
		var we: WorldEnvironment = n as WorldEnvironment
		if we.environment != null:
			_env = we.environment.duplicate() as Environment
	if _env == null:
		_env = Environment.new()
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_color = Color(0.42, 0.46, 0.55)
	_env.ambient_light_energy = 1.0
	_env.fog_density *= 0.25
	_env.volumetric_fog_density *= 0.25
	_cam.environment = _env
	var key := DirectionalLight3D.new()
	key.light_energy = 0.9
	key.light_color = Color(0.85, 0.9, 1.0)
	key.shadow_enabled = true
	_main.add_child(key)
	key.look_at_from_position(o + d * 6.0 + r * 3.0 + UP * 8.0, o)
	var fill := OmniLight3D.new()
	fill.omni_range = 9.0
	fill.light_energy = 0.8
	_cam.add_child(fill)
	for c: Node in _main.find_children("*", "CanvasLayer", true, false):
		if (c as CanvasLayer).visible:
			_hud.append(c as CanvasLayer)


# --------------------------------------------------------------------------- terrain

func _ground(p: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(p + UP * 3.0, p - UP * 8.0, 1)
	var hit: Dictionary = _space.intersect_ray(q)
	return hit["position"] if not hit.is_empty() else p


func _clear(from: Vector3, dir: Vector3, dist: float) -> float:
	var a: Vector3 = from + UP * 1.0
	var hit: Dictionary = _space.intersect_ray(PhysicsRayQueryParameters3D.create(a, a + dir * dist, 1))
	return dist if hit.is_empty() else a.distance_to(hit["position"])


## Axe le plus dégagé autour du point d'apparition (devant, derrière et sur les côtés).
func _pick_ground() -> void:
	var world: World = _main.get_node("World")
	o = _ground(world.ctx.spawn.origin)
	var best: float = -1.0
	for k: int in 16:
		var dir := Vector3(sin(k * TAU / 16.0), 0.0, cos(k * TAU / 16.0))
		var side: Vector3 = dir.cross(UP)
		var score: float = minf(minf(_clear(o, dir, 9.0), _clear(o, -dir, 8.0)), minf(_clear(o, side, 7.0), _clear(o, -side, 7.0)))
		if score > best:
			best = score
			d = dir
	r = d.cross(UP).normalized()
	print("VIDEO : dégagement %.1f m" % best)


## Porte fermée la plus proche dont un côté est à ciel ouvert (porte d'entrée), vue de dehors.
func _pick_door() -> void:
	var world: World = _main.get_node("World")
	var best: float = INF
	for n: Node in world.find_children("*", "", true, false):
		var door: HouseDoor = n as HouseDoor
		if door == null or door.fixed or not door.is_inside_tree() or door.target > 0.01 or door.is_open():
			continue
		var c: Vector3 = door.global_transform * Vector3(door.hand * door.size.x * 0.5, 0.0, -door.size.z * 0.5)
		var nrm: Vector3 = door.global_basis.z
		nrm.y = 0.0
		nrm = nrm.normalized()
		var open_plus: bool = _sky(c + nrm * 1.5)
		var open_minus: bool = _sky(c - nrm * 1.5)
		if open_plus == open_minus or c.distance_to(o) >= best:
			continue
		var out: Vector3 = nrm if open_plus else -nrm
		if _clear(c + out * 0.5, out, 4.0) < 3.0:
			continue
		best = c.distance_to(o)
		_door = door
		_door_c = c
		_door_n = out


func _sky(p: Vector3) -> bool:
	var a: Vector3 = p + UP * 1.2
	return _space.intersect_ray(PhysicsRayQueryParameters3D.create(a, a + UP * 30.0, 1)).is_empty()
