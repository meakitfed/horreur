class_name MineLightPlanner
extends RefCounted
## Décide, depuis la graine, quelles zones du souterrain (ctx.underground_zones) ont un éclairage
## allumable : surtout des salles, parfois un croisement, un tronçon de galerie ou un cul-de-sac,
## avec ses voisines câblées sur le même circuit. Pose les luminaires (archétypes
## MineLightRegistry.FIXTURES) sur les points de voûte et de paroi des zones et la commande
## (MineLightRegistry.SWITCHES) à l'entrée du secteur éclairé, côté où l'on arrive.
## Pur calcul (aucun nœud) : le résultat est le même chez tous les joueurs.

## Genres de zones qu'on éclaire (jamais les tranchées à ciel ouvert ni les escaliers de cave).
const LIT_KINDS: Array[StringName] = [&"room", &"gallery", &"junction", &"dead_end"]
## Comportements exclus sous terre (circuit qui ne s'allume jamais : frustrant sans indice).
const EXCLUDED_BEHAVIOURS: Array[StringName] = [&"dead"]
## Fil et flèche d'une guirlande (m).
const STRING_BELOW := 0.22
const STRING_SAG := 0.22
const BULB_LEAD := 0.1
## Deux points de voûte plus éloignés que ceci ne sont pas reliés par un câble (cases non voisines).
const STRING_MAX_SPAN := 7.5

var zones: Array[UndergroundZone]
var tuning: MineLightTuning
var rng: RandomNumberGenerator
var _used: Dictionary[int, bool] = {}


func _init(p_zones: Array[UndergroundZone], p_tuning: MineLightTuning, p_rng: RandomNumberGenerator) -> void:
	zones = p_zones
	tuning = p_tuning
	rng = p_rng


func plan() -> Array[MineCircuit]:
	var out: Array[MineCircuit] = []
	var nets: Array[int] = []
	var by_net: Dictionary[int, Array] = {}
	for z: UndergroundZone in zones:
		if not by_net.has(z.network):
			by_net[z.network] = []
			nets.append(z.network)
		(by_net[z.network] as Array).append(z)
	for net: int in nets:
		var made: int = 0
		for z: UndergroundZone in by_net[net]:
			var roll: float = rng.randf()
			if made >= tuning.max_circuits or _used.has(z.id) or roll >= _chance(z):
				continue
			var c: MineCircuit = _circuit(z, out.size())
			if c != null:
				out.append(c)
				made += 1
		if made == 0 and tuning.at_least_one:
			for z: UndergroundZone in by_net[net]:
				if z.kind != &"room" or _used.has(z.id):
					continue
				var c: MineCircuit = _circuit(z, out.size())
				if c != null:
					out.append(c)
					break
	return out


func _chance(z: UndergroundZone) -> float:
	match z.kind:
		&"room":
			return tuning.room_chance
		&"junction":
			return tuning.junction_chance
		&"gallery":
			return tuning.gallery_chance
		&"dead_end":
			return tuning.dead_end_chance
	return 0.0


func _circuit(start: UndergroundZone, id: int) -> MineCircuit:
	var c := MineCircuit.new()
	c.id = id
	c.network = start.network
	var members: Array[UndergroundZone] = [start]
	for nb: int in start.neighbors:
		var z: UndergroundZone = zones[nb]
		var roll: float = rng.randf()
		if members.size() >= tuning.max_zones or _used.has(nb) or not LIT_KINDS.has(z.kind):
			continue
		if roll < tuning.wire_chance:
			members.append(z)
	for z: UndergroundZone in members:
		_light_zone(c, z)
	while c.light_count() > tuning.max_lights and c.fixtures.size() > 1:
		c.fixtures.pop_back()
	if c.light_count() == 0:
		return null
	var lit: Dictionary[int, bool] = {start.id: true}
	for f: MineCircuit.Fixture in c.fixtures:
		lit[f.zone] = true
	# La commande est dans une zone du circuit (une zone câblée restée sans luminaire n'en est pas).
	var wired: Array[UndergroundZone] = []
	for z: UndergroundZone in members:
		if lit.has(z.id):
			wired.append(z)
	if not _place_switch(c, wired):
		return null
	for z: UndergroundZone in members:
		if lit.has(z.id):
			c.zones.append(z.id)
			_used[z.id] = true
	c.health = rng.randf_range(tuning.health.x, tuning.health.y)
	c.state.id = id
	c.state.circuit_seed = rng.randi() & 0x7fffffff
	c.state.behaviour = _behaviour(c)
	return c


func _behaviour(c: MineCircuit) -> LightBehaviour:
	if c.switch_arch.behaviour != &"":
		var forced: LightBehaviour = LightingRegistry.behaviour(c.switch_arch.behaviour)
		if forced != null:
			return forced
	var kind: StringName = c.fixtures[0].arch.kind
	var cands: Array[LightBehaviour] = []
	for beh: LightBehaviour in LightingRegistry.behaviours():
		if not EXCLUDED_BEHAVIOURS.has(beh.id):
			cands.append(beh)
	var weight := func(a: Archetype) -> float: return (a as LightBehaviour).weight_for(c.health, kind)
	var b: LightBehaviour = Archetype.pick(rng, cands, weight) as LightBehaviour
	return b if b != null else LightingRegistry.behaviour(&"perfect")


# --- Luminaires ----------------------------------------------------------------------------

func _light_zone(c: MineCircuit, z: UndergroundZone) -> void:
	var cands: Array[MineLightFixture] = []
	for f: MineLightFixture in MineLightRegistry.FIXTURES:
		if f.accepts(z):
			cands.append(f)
	var a: MineLightFixture = Archetype.pick(rng, cands) as MineLightFixture
	if a == null:
		return
	match a.mount:
		MineLightFixture.Mount.HANG:
			_hang(c, z, a)
		MineLightFixture.Mount.STRING:
			_string(c, z, a)
		MineLightFixture.Mount.WALL:
			_wall(c, z, a)


## Points d'une zone, du plus proche du centre au plus loin.
static func _by_center(z: UndergroundZone, pts: PackedVector3Array) -> Array[int]:
	var idx: Array[int] = []
	for k: int in pts.size():
		idx.append(k)
	idx.sort_custom(func(i: int, j: int) -> bool:
		var di: float = pts[i].distance_squared_to(z.center)
		var dj: float = pts[j].distance_squared_to(z.center)
		return di < dj if di != dj else i < j)
	return idx


static func _spaced(p: Vector3, taken: PackedVector3Array, spacing: float) -> bool:
	for q: Vector3 in taken:
		if Vector2(p.x - q.x, p.z - q.z).length() < spacing:
			return false
	return true


func _hang(c: MineCircuit, z: UndergroundZone, a: MineLightFixture) -> void:
	var mh: float = MineLightModels.model_height(a)
	var taken := PackedVector3Array()
	for k: int in _by_center(z, z.ceiling_points):
		if taken.size() >= a.max_per_zone:
			break
		var top: Vector3 = z.ceiling_points[k]
		var floor_y: float = z.floor_points[k].y
		if not _spaced(top, taken, a.spacing):
			continue
		var drop: float = rng.randf_range(a.drop.x, a.drop.y)
		# Voûte haute : le fil s'allonge pour que la lampe pende à hauteur de salle.
		var want: float = top.y - mh - (floor_y + a.hang_height)
		if want > drop:
			drop = minf(want, 3.0)
		# Voûte basse : le fil raccourcit pour laisser passer la tête.
		var room_left: float = top.y - mh - (floor_y + a.min_clearance)
		if room_left < drop:
			drop = maxf(room_left, 0.03)
		if top.y - drop - mh < floor_y + a.min_clearance - 0.01:
			continue
		var f := MineCircuit.Fixture.new()
		f.arch = a
		f.zone = z.id
		f.drop = drop
		f.xf = Transform3D(Basis(Vector3.UP, rng.randf() * TAU), top)
		f.lights.append(top + Vector3.DOWN * (drop + MineLightModels.light_depth(a)))
		c.fixtures.append(f)
		taken.append(top)


func _string(c: MineCircuit, z: UndergroundZone, a: MineLightFixture) -> void:
	var n: int = z.ceiling_points.size()
	if n < 2:
		return
	# Axe de la zone : les deux points au sol les plus éloignés ; points rangés le long.
	var i0: int = 0
	var i1: int = 1
	var best: float = -1.0
	for i: int in n:
		for j: int in range(i + 1, n):
			var d: float = z.floor_points[i].distance_squared_to(z.floor_points[j])
			if d > best:
				best = d
				i0 = i
				i1 = j
	var axis: Vector3 = z.floor_points[i1] - z.floor_points[i0]
	var order: Array[int] = []
	for k: int in n:
		order.append(k)
	order.sort_custom(func(i: int, j: int) -> bool: return z.floor_points[i].dot(axis) < z.floor_points[j].dot(axis))
	var anchors := PackedVector3Array()
	for k: int in order:
		var top: Vector3 = z.ceiling_points[k] + Vector3.DOWN * STRING_BELOW
		if top.y - STRING_SAG - BULB_LEAD - 0.15 < z.floor_points[k].y + a.min_clearance:
			top.y = z.floor_points[k].y + a.min_clearance + STRING_SAG + BULB_LEAD + 0.15
			if top.y > z.ceiling_points[k].y - 0.03:
				continue
		if not anchors.is_empty() and Vector2(top.x - anchors[anchors.size() - 1].x, top.z - anchors[anchors.size() - 1].z).length() > STRING_MAX_SPAN:
			break
		anchors.append(top)
	if anchors.size() < 2:
		return
	var f := MineCircuit.Fixture.new()
	f.arch = a
	f.zone = z.id
	f.xf = Transform3D(Basis.IDENTITY, anchors[0])
	for s: int in anchors.size() - 1:
		var p: Vector3 = anchors[s]
		var q: Vector3 = anchors[s + 1]
		for t: int in (7 if s == anchors.size() - 2 else 6):
			var u: float = t / 6.0
			f.cable.append(p.lerp(q, u) + Vector3.DOWN * STRING_SAG * 4.0 * u * (1.0 - u))
	# Ampoules espacées le long du câble.
	var along: float = a.spacing * 0.5
	var walked: float = 0.0
	var count: int = 0
	for s: int in f.cable.size() - 1:
		var p: Vector3 = f.cable[s]
		var q: Vector3 = f.cable[s + 1]
		var l: float = p.distance_to(q)
		while along <= walked + l:
			var b: Vector3 = p.lerp(q, (along - walked) / maxf(l, 0.0001))
			f.bulbs.append(b)
			if count % maxi(a.lights_every, 1) == 0:
				f.lights.append(b + Vector3.DOWN * (BULB_LEAD + MineLightModels.light_depth(a)))
			count += 1
			along += a.spacing
		walked += l
	if f.bulbs.is_empty():
		return
	c.fixtures.append(f)


func _wall(c: MineCircuit, z: UndergroundZone, a: MineLightFixture) -> void:
	var idx: Array[int] = []
	for k: int in z.wall_points.size():
		idx.append(k)
	for k: int in range(idx.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, k)
		var t: int = idx[k]
		idx[k] = idx[j]
		idx[j] = t
	var taken := PackedVector3Array()
	var h: float = MineLightModels.model_height(a)
	for k: int in idx:
		if taken.size() >= a.max_per_zone:
			break
		var p: Vector3 = z.wall_points[k]
		var nh: Vector3 = _flat(z.wall_normals[k])
		if nh == Vector3.ZERO or not _spaced(p, taken, a.spacing):
			continue
		var f := MineCircuit.Fixture.new()
		f.arch = a
		f.zone = z.id
		f.xf = Transform3D(_wall_basis(nh), p)
		f.lights.append(p + nh * MineLightModels.HOOK + Vector3.DOWN * (h * 0.55 + 0.04))
		c.fixtures.append(f)
		taken.append(p)


# --- Commande ------------------------------------------------------------------------------

static func _flat(n: Vector3) -> Vector3:
	var v := Vector3(n.x, 0.0, n.z)
	return v.normalized() if v.length() > 0.2 else Vector3.ZERO


## Repère d'un objet contre une paroi : Z = normale horizontale (vers l'air), Y vers le haut.
static func _wall_basis(nh: Vector3) -> Basis:
	var x: Vector3 = Vector3.UP.cross(nh).normalized()
	return Basis(x, Vector3.UP, nh)


func _place_switch(c: MineCircuit, members: Array[UndergroundZone]) -> bool:
	# On arrive par une zone voisine non câblée : la commande est près de ce passage.
	var inside: Dictionary[int, bool] = {}
	for z: UndergroundZone in members:
		inside[z.id] = true
	var target: Vector3 = members[0].center
	for z: UndergroundZone in members:
		var found: bool = false
		for nb: int in z.neighbors:
			if not inside.has(nb):
				target = zones[nb].center
				found = true
				break
		if found:
			break
	var cands: Array[MineLightSwitch] = []
	for s: MineLightSwitch in MineLightRegistry.SWITCHES:
		for z: UndergroundZone in members:
			if s.accepts(z):
				cands.append(s)
				break
	var arch: MineLightSwitch = Archetype.pick(rng, cands) as MineLightSwitch
	for attempt: MineLightSwitch in [arch, MineLightRegistry.switch_style(&"lever_box")]:
		if attempt != null and _try_switch(c, members, attempt, target):
			return true
	return false


func _try_switch(c: MineCircuit, members: Array[UndergroundZone], arch: MineLightSwitch, target: Vector3) -> bool:
	var best: float = INF
	var bz: UndergroundZone = null
	var bk: int = -1
	for z: UndergroundZone in members:
		if not arch.accepts(z):
			continue
		for k: int in z.wall_points.size():
			var p: Vector3 = z.wall_points[k]
			if _flat(z.wall_normals[k]) == Vector3.ZERO or _near_fixture(c, p):
				continue
			var d: float = p.distance_to(target)
			if d < best:
				best = d
				bz = z
				bk = k
	if bz == null:
		return false
	var p: Vector3 = bz.wall_points[bk]
	var nh: Vector3 = _flat(bz.wall_normals[bk])
	c.switch_arch = arch
	c.switch_zone = bz.id
	if arch.mount == MineLightSwitch.Mount.WALL:
		c.switch_xf = Transform3D(_wall_basis(nh), p - Vector3.UP * 0.15)
		return true
	# Au sol : devant la paroi, vers le point de marche le plus proche, au niveau du sol.
	var fp: Vector3 = bz.floor_points[0]
	for q: Vector3 in bz.floor_points:
		if q.distance_squared_to(p) < fp.distance_squared_to(p):
			fp = q
	var gap: float = Vector2(fp.x - p.x, fp.z - p.z).length()
	var at: Vector3 = p + nh * clampf(gap * 0.55, 0.5, 1.2)
	at.y = fp.y
	c.switch_xf = Transform3D(_wall_basis(nh), at)
	return true


static func _near_fixture(c: MineCircuit, p: Vector3) -> bool:
	for f: MineCircuit.Fixture in c.fixtures:
		if f.arch.mount == MineLightFixture.Mount.WALL and f.xf.origin.distance_to(p) < 0.8:
			return true
	return false
