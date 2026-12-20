class_name UndergroundDecorPlacer
extends RefCounted
## Pose le décor narratif d'une zone (archétypes UndergroundDecorTypes) sous le nœud d'ambiance
## d'un réseau (repère du réseau) : objets du catalogue au sol contre les parois, inscriptions et
## coulures sur les parois, toiles dans les angles, flaques au sol, wagonnet couché. Emplacements
## mesurés par UndergroundDecorSpots (rien ne flotte, rien n'entre dans la terre, rien sur les
## chemins). Chaque nœud posé est dans le groupe GROUP avec ses métadonnées (monde) pour les tests.
## Renvoie les sons accrochés au décor (gouttes au-dessus des flaques).

const GROUP := &"underground_decor"
## Essais d'emplacement par exemplaire.
const TRIES := 6
## Portée d'affichage du décor (m).
const VISIBLE := 35.0
## Enfoncement des objets dans le sol (m) : jamais d'interstice sous une base.
const EMBED := 0.02

var net: UndergroundNetwork
var spots: UndergroundDecorSpots
var kit: UndergroundKit
var parent: Node3D
## Zones du réseau par id (flèches vers la sortie).
var zones: Dictionary[int, UndergroundZone] = {}
## Sons demandés par le décor : [id de son, position (repère du réseau)].
var sound_requests: Array[Array] = []
var _xf: Transform3D
var _catalog: AssetCatalog


func _init(p_net: UndergroundNetwork, p_spots: UndergroundDecorSpots, p_kit: UndergroundKit, p_parent: Node3D) -> void:
	net = p_net
	spots = p_spots
	kit = p_kit
	parent = p_parent
	_xf = net.transform()
	_catalog = AssetCatalog.load_default()


func dress(z: UndergroundZone, rng: RandomNumberGenerator) -> void:
	if z.kind == &"stair" or z.cells.is_empty():
		return
	for t: UndergroundDecorType in UndergroundDecorTypes.list():
		# Un tirage par archétype et par zone, toujours consommé (déterminisme).
		var roll: float = rng.randf()
		var n: int = rng.randi_range(t.count.x, t.count.y)
		if roll >= t.chance_in(z):
			continue
		for i: int in n:
			for _try: int in TRIES:
				var c: UndergroundNetwork.Cell = net.get_cell(z.cells[rng.randi_range(0, z.cells.size() - 1)])
				if c == null or not UndergroundField.meshed(c) or c.role == UndergroundNetwork.Role.TRENCH:
					continue
				if _place(t, z, c, rng):
					break


func _place(t: UndergroundDecorType, z: UndergroundZone, c: UndergroundNetwork.Cell, rng: RandomNumberGenerator) -> bool:
	match t.kind:
		UndergroundDecorType.Kind.PROP:
			return _prop(t, c, rng)
		UndergroundDecorType.Kind.CART:
			return _cart(c, rng)
		UndergroundDecorType.Kind.MARK, UndergroundDecorType.Kind.STAIN:
			return _decal_wall(t, z, c, rng)
		UndergroundDecorType.Kind.PUDDLE:
			return _puddle(t, c, rng)
		UndergroundDecorType.Kind.WEB:
			return _web(t, c, rng)
	return false


## Base, haut (monde) et encombrement d'un objet posé, pour les tests.
func _tag(n: Node3D, t: StringName, base: Vector3, up: Vector3, r: float, h: float) -> void:
	n.add_to_group(GROUP)
	n.set_meta(&"decor_type", t)
	n.set_meta(&"decor_base", _xf * base)
	n.set_meta(&"decor_up", (_xf.basis * up).normalized())
	n.set_meta(&"decor_radius", r)
	n.set_meta(&"decor_height", h)


static func _basis(up: Vector3, fwd: Vector3) -> Basis:
	var x: Vector3 = fwd.cross(up)
	if x.length_squared() < 1e-6:
		x = Vector3.RIGHT
	x = x.normalized()
	var zz: Vector3 = x.cross(up).normalized()
	return Basis(x, up, zz)


func _prop(t: UndergroundDecorType, c: UndergroundNetwork.Cell, rng: RandomNumberGenerator) -> bool:
	var id: String = t.variants[rng.randi_range(0, t.variants.size() - 1)]
	var e: AssetEntry = _catalog.get_entry(StringName(id)) if _catalog != null else null
	var yaw: float = rng.randf() * TAU
	if e == null or e.kind != AssetEntry.Kind.MODEL or not ResourceLoader.exists(e.path):
		return false
	var size: Vector3 = e.size if e.size.length() > 0.01 else Vector3(0.4, 0.4, 0.4)
	var lying: bool = t.pose == UndergroundDecorType.Pose.LYING
	var r: float = t.radius if t.radius > 0.0 else (maxf(size.x, size.y) if lying else maxf(size.x, size.z)) * 0.5
	var h: float = size.z if lying else size.y
	var s: Array = spots.floor_by_wall(c, rng, r, h)
	if s.is_empty():
		return false
	var base: Vector3 = s[0]
	var up: Vector3 = s[1]
	var to_wall: Vector3 = s[2]
	var fwd: Vector3 = to_wall.rotated(Vector3.UP, yaw * 0.25 - TAU * 0.03)
	var xf: Transform3D
	if lying:
		var b: Basis = _basis(up, Vector3(cos(yaw), 0.0, sin(yaw)))
		var roll := Basis(Vector3.RIGHT, PI * 0.5 + rng.randf_range(-0.12, 0.12))
		xf = Transform3D(b, base) * Transform3D(Basis.IDENTITY, Vector3(0.0, size.z * 0.5 - EMBED, 0.0)) \
			* Transform3D(roll, Vector3.ZERO) * Transform3D(Basis.IDENTITY, Vector3(0.0, -size.y * 0.5, 0.0))
	elif t.pose == UndergroundDecorType.Pose.LEAN:
		var gap: float = s[3]
		var tilt: float = clampf(asin(clampf(gap / maxf(size.y, 0.1), 0.0, 0.42)), 0.06, 0.42)
		var lean_up: Vector3 = (up * cos(tilt) + to_wall * sin(tilt)).normalized()
		# Le haut doit rester dans l'air : on redresse si la paroi est plus près en haut.
		while tilt > 0.05 and spots.field.value(base + lean_up * size.y * 0.97) >= 0.0:
			tilt -= 0.04
			lean_up = (up * cos(tilt) + to_wall * sin(tilt)).normalized()
		if spots.field.value(base + lean_up * size.y * 0.97) >= 0.0:
			return false
		xf = Transform3D(_basis(lean_up, to_wall), base - up * EMBED)
		up = lean_up
	else:
		xf = Transform3D(_basis(up, fwd), base - up * EMBED)
	var node: Node3D = e.instantiate()
	node.transform = xf
	parent.add_child(node)
	_quiet(node, true)
	_tag(node, t.id, base, up, r, h)
	spots.take(base, r)
	return true


## Portée d'affichage, ombres légères.
func _quiet(n: Node, shadows: bool) -> void:
	for g: Node in n.find_children("*", "GeometryInstance3D", true, false):
		var gi: GeometryInstance3D = g as GeometryInstance3D
		gi.visibility_range_end = VISIBLE
		gi.visibility_range_end_margin = 4.0
		if not shadows:
			gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## Wagonnet du kit (ou provisoire) couché sur le flanc contre une paroi, avec sa boîte de collision.
func _cart(c: UndergroundNetwork.Cell, rng: RandomNumberGenerator) -> bool:
	var p: UndergroundKit.Piece = UndergroundKit.load_piece(kit.cart)
	if p == null:
		p = UndergroundPlaceholders.piece(&"cart", c.hw, c.ceil)
	if p == null:
		return false
	var length: float = p.length
	var width: float = p.half_z * 2.0
	var height: float = p.height
	var r: float = length * 0.5
	var s: Array = spots.floor_by_wall(c, rng, r, width)
	if s.is_empty():
		return false
	var base: Vector3 = s[0]
	var up: Vector3 = s[1]
	var b: Basis = _basis(up, s[2])
	var side: float = 1.0 if rng.randf() < 0.5 else -1.0
	var lay := Transform3D(Basis(Vector3.RIGHT, side * PI * 0.5), Vector3.ZERO)
	var xf: Transform3D = Transform3D(b, base) * Transform3D(Basis.IDENTITY, Vector3(0.0, width * 0.5 - EMBED, 0.0)) \
		* lay * Transform3D(Basis.IDENTITY, Vector3(-p.x0 - length * 0.5, -height * 0.5, 0.0))
	var node := Node3D.new()
	node.name = "CartTipped"
	parent.add_child(node)
	for i: int in p.meshes.size():
		var mi := MeshInstance3D.new()
		mi.mesh = p.meshes[i]
		mi.transform = xf * p.xforms[i]
		node.add_child(mi)
	_quiet(node, true)
	var body := StaticBody3D.new()
	body.set_meta(&"surface", &"wood")
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(length, width, height)
	cs.shape = box
	cs.transform = Transform3D(b, base + up * width * 0.5)
	body.add_child(cs)
	node.add_child(body)
	_tag(node, &"wagonnet_renverse", base, up, r, width)
	spots.take(base, r)
	return true


func _decal_wall(t: UndergroundDecorType, z: UndergroundZone, c: UndergroundNetwork.Cell, rng: RandomNumberGenerator) -> bool:
	var v: String = t.variants[rng.randi_range(0, t.variants.size() - 1)]
	var hy: float = rng.randf_range(t.height.x, t.height.y)
	var s: Array = spots.on_wall(c, rng, hy)
	if s.is_empty() or spots.near_taken(s[0], t.size * 0.6):
		return false
	var tex: Texture2D = null
	if t.kind == UndergroundDecorType.Kind.MARK:
		tex = UndergroundDecorArt.mark_texture(StringName(v))
	elif ResourceLoader.exists(v):
		tex = load(v) as Texture2D
	if tex == null:
		return false
	var p: Vector3 = s[0]
	var n: Vector3 = s[1]
	var along: Vector3 = Vector3.UP.cross(n).normalized()
	if v == "arrow":
		var exit: Vector3 = _exit_dir(z, p)
		if exit != Vector3.ZERO and along.dot(exit) < 0.0:
			along = -along
	var d := Decal.new()
	d.name = "Mark_%s" % t.id
	d.texture_albedo = tex
	d.modulate = t.tint
	var w: float = t.size * (1.6 if t.kind == UndergroundDecorType.Kind.MARK else 1.0) * rng.randf_range(0.85, 1.15)
	d.size = Vector3(w, 0.5, t.size)
	d.upper_fade = 0.2
	d.lower_fade = 0.2
	d.distance_fade_enabled = true
	d.distance_fade_begin = 20.0
	d.distance_fade_length = 6.0
	var tilt: float = 0.0 if v == "arrow" else rng.randf_range(-0.15, 0.15)
	var x: Vector3 = along.rotated(n, tilt)
	d.transform = Transform3D(Basis(x, n, x.cross(n)), p + n * 0.03)
	parent.add_child(d)
	d.add_to_group(GROUP)
	d.set_meta(&"decor_type", t.id)
	d.set_meta(&"mark_point", _xf * p)
	d.set_meta(&"mark_normal", (_xf.basis * n).normalized())
	spots.take(p, w * 0.5)
	return true


## Direction (repère du réseau) vers la zone voisine la plus proche d'une sortie (entrée ou escalier).
func _exit_dir(z: UndergroundZone, from: Vector3) -> Vector3:
	var dist: Dictionary[int, int] = {}
	var queue: Array[int] = []
	for id: int in zones:
		if zones[id].kind == &"entrance" or zones[id].kind == &"stair":
			dist[id] = 0
			queue.append(id)
	var i: int = 0
	while i < queue.size():
		var cur: UndergroundZone = zones[queue[i]]
		i += 1
		for nb: int in cur.neighbors:
			if zones.has(nb) and not dist.has(nb):
				dist[nb] = dist[cur.id] + 1
				queue.append(nb)
	var best: int = -1
	for nb: int in z.neighbors:
		if dist.has(nb) and (best < 0 or dist[nb] < dist[best]):
			best = nb
	if best < 0:
		return Vector3.ZERO
	var target: Vector3 = _xf.affine_inverse() * zones[best].center
	var d: Vector3 = target - from
	d.y = 0.0
	return d.normalized() if d.length() > 0.01 else Vector3.ZERO


func _puddle(t: UndergroundDecorType, c: UndergroundNetwork.Cell, rng: RandomNumberGenerator) -> bool:
	var w: Vector3 = spots.walk(c)
	var o := Vector2.RIGHT.rotated(rng.randf() * TAU) * rng.randf_range(0.0, 1.4)
	var y: float = spots.floor_below(w.x + o.x, w.z + o.y, w.y + 0.8)
	if is_inf(y):
		return false
	y = spots.mesh_floor(w.x + o.x, w.z + o.y, y)
	if is_inf(y):
		return false
	var p := Vector3(w.x + o.x, y, w.z + o.y)
	if spots.near_taken(p, t.size * 0.5):
		return false
	var d := Decal.new()
	d.name = "Puddle"
	d.texture_albedo = UndergroundDecorArt.puddle_texture()
	d.texture_orm = UndergroundDecorArt.puddle_orm()
	d.modulate = Color(0.07, 0.065, 0.06, 0.92)
	var sz: float = t.size * rng.randf_range(0.7, 1.3)
	d.size = Vector3(sz, 0.6, sz * rng.randf_range(0.6, 1.0))
	d.distance_fade_enabled = true
	d.distance_fade_begin = 18.0
	d.distance_fade_length = 6.0
	d.transform = Transform3D(Basis(Vector3.UP, rng.randf() * TAU), p + Vector3.UP * 0.1)
	parent.add_child(d)
	d.add_to_group(GROUP)
	d.set_meta(&"decor_type", t.id)
	d.set_meta(&"puddle_point", _xf * p)
	spots.take(p, sz * 0.4)
	if t.sound != &"":
		var top: Vector3 = spots.march(p + Vector3.UP * 1.0, Vector3.UP)
		if UndergroundDecorSpots.hit(top):
			sound_requests.append([t.sound, top - Vector3.UP * 0.25])
	return true


func _web(t: UndergroundDecorType, c: UndergroundNetwork.Cell, rng: RandomNumberGenerator) -> bool:
	var size: float = t.size * rng.randf_range(0.6, 1.2)
	var q: PackedVector3Array = spots.corner(c, rng, size)
	if q.size() != 4 or spots.near_taken((q[0] + q[2]) * 0.5, size * 0.5):
		return false
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var uv: Array[Vector2] = [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
	var nrm: Vector3 = (q[1] - q[0]).cross(q[3] - q[0]).normalized()
	for k: int in [0, 1, 2, 0, 2, 3]:
		st.set_normal(nrm)
		st.set_uv(uv[k])
		st.add_vertex(q[k])
	var mi := MeshInstance3D.new()
	mi.name = "Web"
	mi.mesh = st.commit()
	mi.material_override = UndergroundDecorArt.web_material(rng.randi())
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = VISIBLE * 0.6
	parent.add_child(mi)
	mi.add_to_group(GROUP)
	mi.set_meta(&"decor_type", t.id)
	var world := PackedVector3Array()
	for p: Vector3 in q:
		world.append(_xf * p)
	mi.set_meta(&"web_corners", world)
	spots.take((q[0] + q[2]) * 0.5, size * 0.5)
	return true
