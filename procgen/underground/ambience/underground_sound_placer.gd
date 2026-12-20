class_name UndergroundSoundPlacer
extends RefCounted
## Pose les émetteurs de sons d'ambiance (UndergroundSoundTypes) dans une zone : sous la voûte,
## contre une paroi ou au milieu du passage, toujours dans l'air (mesuré sur le champ de terre).
## Les émetteurs vont sous le nœud d'ambiance du réseau (repère du réseau) et dans le paysage
## sonore (UndergroundSoundscape).

## Recul d'un émetteur depuis la surface (m).
const INSET := 0.3

var net: UndergroundNetwork
var spots: UndergroundDecorSpots
var parent: Node3D
var placed: Array[AudioStreamPlayer3D] = []
var placed_types: Array[UndergroundSoundType] = []
var _xf: Transform3D


func _init(p_net: UndergroundNetwork, p_spots: UndergroundDecorSpots, p_parent: Node3D) -> void:
	net = p_net
	spots = p_spots
	parent = p_parent
	_xf = net.transform()


func place_zone(z: UndergroundZone, rng: RandomNumberGenerator) -> void:
	if z.cells.is_empty() or z.kind == &"stair":
		return
	for t: UndergroundSoundType in UndergroundSoundTypes.list():
		var roll: float = rng.randf()
		var at: Vector2i = z.cells[rng.randi_range(0, z.cells.size() - 1)]
		if roll >= t.chance_in(z):
			continue
		var c: UndergroundNetwork.Cell = net.get_cell(at)
		if c == null or not UndergroundField.meshed(c):
			continue
		var p: Vector3 = _anchor(t, c, rng)
		if UndergroundDecorSpots.hit(p):
			add(t, p, z.id)


## Émetteur de l'archétype t en p (repère du réseau).
func add(t: UndergroundSoundType, p: Vector3, zone_id: int) -> void:
	if spots.field.value(p) >= 0.0:
		return
	var player: AudioStreamPlayer3D = UndergroundSoundscape.make_player(t)
	player.position = p
	player.set_meta(&"zone", zone_id)
	player.set_meta(&"world_point", _xf * p)
	parent.add_child(player)
	placed.append(player)
	placed_types.append(t)


func _anchor(t: UndergroundSoundType, c: UndergroundNetwork.Cell, rng: RandomNumberGenerator) -> Vector3:
	var w: Vector3 = spots.walk(c)
	match t.anchor:
		UndergroundSoundType.Anchor.CEILING:
			var top: Vector3 = spots.march(w + Vector3.UP * 1.0, Vector3.UP)
			return top - Vector3.UP * INSET if UndergroundDecorSpots.hit(top) else w + Vector3.UP * 1.6
		UndergroundSoundType.Anchor.WALL:
			var s: Array = spots.on_wall(c, rng, rng.randf_range(0.6, 1.6))
			if not s.is_empty():
				return (s[0] as Vector3) + (s[1] as Vector3) * INSET
			return w + Vector3.UP * 1.2
	return w + Vector3.UP * 1.3
