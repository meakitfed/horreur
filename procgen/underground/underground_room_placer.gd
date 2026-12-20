class_name UndergroundRoomPlacer
extends RefCounted
## Salles d'un réseau (données seules, pendant UndergroundLayout.grow) : bloc de cases d'un
## archétype (UndergroundRoomTypes) au même niveau, cases reliées entre elles, piliers et tas
## d'éboulis tirés ici ; sorties vers de nouvelles galeries. Après la croissance : une salle au
## moins par réseau, et certains culs-de-sac deviennent des fronts de taille.

## Essais de taille (la tirée, puis la plus petite).
const TRIES := 2
## Chance qu'un cul-de-sac devienne une salle de bout de galerie.
const DEAD_END_CHANCE := 0.45
## Retrait des parois d'une salle par rapport au bord de ses cases (m) : laisse la place au
## relief des parois (UndergroundRoomType.wall_amp <= 0.55) dans les cases de la salle.
const INSET := 0.9
## Essais de position d'un tas d'éboulis.
const HEAP_TRIES := 6
## Chance de garder un pilier à chaque coin intérieur.
const PILLAR_KEEP := 0.8

var layout: UndergroundLayout
var net: UndergroundNetwork
var rng: RandomNumberGenerator


func _init(p_layout: UndergroundLayout) -> void:
	layout = p_layout
	net = p_layout.net
	rng = p_layout.rng


## Pose une salle dont la case d'arrivée est b (on y entre en allant vers side), au niveau lv.
## Vrai si posée ; exits reçoit les sorties (x, y = case, z = côté, w = rang).
func stamp(b: Vector2i, side: int, lv: int, rank: int, exits: Array[Vector4i], type: UndergroundRoomType = null) -> bool:
	var t: UndergroundRoomType = type if type != null else UndergroundRoomTypes.pick(rng, false)
	if t == null:
		return false
	var dir: Vector2i = UndergroundNetwork.DIRS[side]
	var perp: Vector2i = UndergroundNetwork.DIRS[(side + 1) % 4]
	for attempt: int in TRIES:
		var w: int = rng.randi_range(t.size_min.x, t.size_max.x) if attempt == 0 else t.size_min.x
		var d: int = rng.randi_range(t.size_min.y, t.size_max.y) if attempt == 0 else t.size_min.y
		var off: int = rng.randi_range(0, w - 1)
		var cells: Array[Vector2i] = []
		var ok: bool = true
		for i: int in d:
			for j: int in w:
				var at: Vector2i = b + dir * i + perp * (j - off)
				if (at != b and net.has(at)) or (at == b and net.has(b)) or not layout.usable(at):
					ok = false
				cells.append(at)
		if ok:
			var room: UndergroundNetwork.Room = _commit(t, cells, lv, rank)
			_exits(room, t, b, (side + 2) % 4, rank, exits)
			return true
	return false


## Au moins une vraie salle par réseau : sur le premier côté libre d'une galerie plate qui en
## accepte une.
func ensure_room() -> void:
	for r: UndergroundNetwork.Room in net.rooms:
		var t: UndergroundRoomType = UndergroundRoomTypes.by_id(r.type)
		if t != null and not t.dead_end:
			return
	for at: Vector2i in UndergroundLayout.sorted_keys(net):
		var c: UndergroundNetwork.Cell = net.get_cell(at)
		if c.room or c.is_slope() or c.role != UndergroundNetwork.Role.GALLERY:
			continue
		for s: int in 4:
			var b: Vector2i = at + UndergroundNetwork.DIRS[s]
			if c.mask & (1 << s) != 0 or net.has(b) or not layout.usable(b):
				continue
			var exits: Array[Vector4i] = []
			if stamp(b, s, c.level, c.rank, exits):
				net.connect_cells(at, s)
				# Pas de croissance après coup : les sorties restent fermées.
				return


## Culs-de-sac (galerie plate, une seule ouverture) changés en salle de bout de galerie.
func dead_end_rooms(start: Vector2i) -> void:
	for at: Vector2i in UndergroundLayout.sorted_keys(net):
		var c: UndergroundNetwork.Cell = net.get_cell(at)
		if at == start or c.room or c.is_slope() or c.open_count() != 1 or c.role != UndergroundNetwork.Role.GALLERY:
			continue
		if rng.randf() >= DEAD_END_CHANCE:
			continue
		var t: UndergroundRoomType = UndergroundRoomTypes.pick(rng, true)
		if t == null:
			return
		var mask: int = c.mask
		net.cells.erase(at)
		var room: UndergroundNetwork.Room = _commit(t, [at], c.level, c.rank)
		net.get_cell(at).mask = mask
		room.level = c.level


func _commit(t: UndergroundRoomType, cells: Array[Vector2i], lv: int, rank: int) -> UndergroundNetwork.Room:
	var room := UndergroundNetwork.Room.new()
	room.id = net.rooms.size()
	room.type = t.id
	room.level = lv
	room.cells = cells.duplicate()
	room.lo = cells[0]
	room.hi = cells[0]
	for at: Vector2i in cells:
		room.lo = Vector2i(mini(room.lo.x, at.x), mini(room.lo.y, at.y))
		room.hi = Vector2i(maxi(room.hi.x, at.x), maxi(room.hi.y, at.y))
		var c: UndergroundNetwork.Cell = net.add(at)
		c.level = lv
		c.room = true
		c.room_id = room.id
		c.rank = rank
		c.hw = net.cell * 0.5 - INSET
		c.ceil = t.ceiling
		c.arch = t.arch
		c.timbered = t.timbered
	for at: Vector2i in cells:
		for s: int in [0, 1]:
			if cells.has(at + UndergroundNetwork.DIRS[s]):
				net.connect_cells(at, s)
	if t.pillars:
		room.pillar_r = t.pillar_radius
		for x: int in range(room.lo.x, room.hi.x):
			for z: int in range(room.lo.y, room.hi.y):
				if rng.randf() < PILLAR_KEEP:
					room.pillars.append((Vector2(x, z) + Vector2(0.5, 0.5)) * net.cell)
	_heaps(room, t)
	net.rooms.append(room)
	return room


## Tas d'éboulis : dans la salle, loin des piliers et du centre des cases (passages, ancrages).
func _heaps(room: UndergroundNetwork.Room, t: UndergroundRoomType) -> void:
	if t.heap_height <= 0.0:
		return
	var count: int = int(round(t.heaps_per_cell * room.cells.size() * rng.randf_range(0.6, 1.4)))
	var r: Rect2 = room.rect(net.cell).grow(-INSET - 0.3)
	for _k: int in count:
		for _try: int in HEAP_TRIES:
			var p := Vector2(rng.randf_range(r.position.x, r.end.x), rng.randf_range(r.position.y, r.end.y))
			var free: bool = true
			for q: Vector2 in room.pillars:
				if q.distance_to(p) < room.heap_r + room.pillar_r:
					free = false
			for at: Vector2i in room.cells:
				if net.cell_center(at).distance_to(p) < room.heap_r * 0.85:
					free = false
			if free:
				room.heaps.append(Vector3(p.x, p.y, t.heap_height * rng.randf_range(0.55, 1.0)))
				break


## Sorties de la salle : côtés du pourtour vers des cases libres (sauf l'arrivée).
func _exits(room: UndergroundNetwork.Room, t: UndergroundRoomType, entry: Vector2i, entry_side: int, rank: int, exits: Array[Vector4i]) -> void:
	var cands: Array[Vector3i] = []
	for at: Vector2i in room.cells:
		for s: int in 4:
			if at == entry and s == entry_side:
				continue
			var b: Vector2i = at + UndergroundNetwork.DIRS[s]
			if not room.cells.has(b) and not net.has(b):
				cands.append(Vector3i(at.x, at.y, s))
	for i: int in range(cands.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Vector3i = cands[i]
		cands[i] = cands[j]
		cands[j] = tmp
	var n: int = mini(rng.randi_range(t.exits.x, t.exits.y), cands.size())
	for k: int in n:
		exits.append(Vector4i(cands[k].x, cands[k].y, cands[k].z, rank if k == 0 else mini(rank + 1, 2)))
