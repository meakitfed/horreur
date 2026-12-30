class_name UndergroundAmbience
extends RefCounted
## Ambiance d'un réseau souterrain (appelée par l'étape underground_ambience) : décor
## narratif (UndergroundDecorPlacer), poches de poussière (FogVolume) dans les salles effondrées,
## les fronts de taille et certains culs-de-sac, émetteurs de sons (UndergroundSoundPlacer) remis
## au paysage sonore. Tout est tiré de la graine, zone par zone (ctx.rng), sous un nœud « Ambience »
## de la racine du réseau (masqué avec lui). Le côté « en jeu » (brume, poussière, sons) est dans
## UndergroundAtmosphere. Archétypes : UndergroundDecorTypes, UndergroundSoundTypes.

## Poches de poussière : chance par zone (mêmes clés que les archétypes) et densité.
const DUST_CHANCES: Dictionary[StringName, float] = {&"room:effondree": 1.0, &"room:front": 0.7, &"dead_end": 0.35, &"room:chambre": 0.2}
const DUST_DENSITY := 0.09
const DUST_ALBEDO := Color(0.34, 0.3, 0.25)

var ctx: GenContext
var net: UndergroundNetwork
var field: UndergroundField
var kit: UndergroundKit


func _init(p_ctx: GenContext, p_net: UndergroundNetwork, p_field: UndergroundField, p_kit: UndergroundKit) -> void:
	ctx = p_ctx
	net = p_net
	field = p_field
	kit = p_kit


## Habille les zones zs du réseau sous root et inscrit ses émetteurs dans soundscape (peut être
## null). reserved : emplacements pris ailleurs (x, y, z monde, rayon), que le décor évite.
func build(zs: Array[UndergroundZone], root: Node3D, soundscape: UndergroundSoundscape, reserved: Array[Vector4] = []) -> void:
	var node := Node3D.new()
	node.name = "Ambience"
	root.add_child(node)
	var spots := UndergroundSpotsMemo.new(net, field, kit)
	spots.attach(ctx.memo)
	var inv: Transform3D = net.transform().affine_inverse()
	for r: Vector4 in reserved:
		spots.take(inv * Vector3(r.x, r.y, r.z), r.w)
	var decor := UndergroundDecorPlacer.new(net, spots, kit, node)
	var sounds := UndergroundSoundPlacer.new(net, spots, node)
	for z: UndergroundZone in zs:
		decor.zones[z.id] = z
	for z: UndergroundZone in zs:
		decor.dress(z, ctx.rng("underground_decor/%d/%d" % [net.id, z.id]))
		_dust(z, node, ctx.rng("underground_dust/%d/%d" % [net.id, z.id]))
		sounds.place_zone(z, ctx.rng("underground_sound/%d/%d" % [net.id, z.id]))
		await ctx.checkpoint()
	for req: Array in decor.sound_requests:
		var t: UndergroundSoundType = UndergroundSoundTypes.by_id(req[0])
		if t != null:
			sounds.add(t, req[1], -1)
	for k: int in sounds.placed.size():
		if soundscape != null:
			soundscape.add(sounds.placed[k], sounds.placed_types[k])
	spots.save()
	await prewarm(ctx)


## Synthétise une fois les sons utilisés (évite un à-coup à la première lecture).
static func prewarm(p_ctx: GenContext) -> void:
	for t: UndergroundSoundType in UndergroundSoundTypes.list():
		for s: String in t.streams:
			UndergroundSoundSynth.stream(s)
		if p_ctx != null:
			await p_ctx.checkpoint()


func _dust(z: UndergroundZone, parent: Node3D, rng: RandomNumberGenerator) -> void:
	var key: StringName = StringName("room:%s" % z.room_type) if z.kind == &"room" else z.kind
	var chance: float = DUST_CHANCES.get(key, 0.0)
	if rng.randf() >= chance or z.floor_points.is_empty():
		return
	var inv: Transform3D = net.transform().affine_inverse()
	var half: float = net.cell * 0.5
	var lo := Vector3(INF, INF, INF)
	var hi := Vector3(-INF, -INF, -INF)
	for at: Vector2i in z.cells:
		var cc: Vector2 = net.cell_center(at)
		lo = lo.min(Vector3(cc.x - half, 0.0, cc.y - half))
		hi = hi.max(Vector3(cc.x + half, 0.0, cc.y + half))
	var floor_y: float = INF
	for p: Vector3 in z.floor_points:
		floor_y = minf(floor_y, (inv * p).y)
	var fv := FogVolume.new()
	fv.name = "Dust"
	fv.shape = RenderingServer.FOG_VOLUME_SHAPE_ELLIPSOID
	fv.size = Vector3(hi.x - lo.x, maxf(z.height, 2.0) * 1.1, hi.z - lo.z)
	fv.position = Vector3((lo.x + hi.x) * 0.5, floor_y + fv.size.y * 0.4, (lo.z + hi.z) * 0.5)
	var m := FogMaterial.new()
	m.density = DUST_DENSITY * rng.randf_range(0.7, 1.3)
	m.albedo = DUST_ALBEDO
	m.height_falloff = 0.6
	m.edge_fade = 0.6
	fv.material = m
	parent.add_child(fv)
	fv.add_to_group(&"underground_dust")
