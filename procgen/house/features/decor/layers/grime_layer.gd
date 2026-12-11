extends DecorLayer
## Salissures (reprises de l'ancien générateur) : taches au sol, coulures depuis le plafond,
## moisissure (coin de plafond, bas des murs), plus fréquentes dans les pièces humides
## (archétype, sous-sol, zones mouillées) et selon l'histoire (« grime »).

const DECALS: Dictionary = {
	&"leak": ["res://assets/decals/leak_0.png", "res://assets/decals/leak_1.png"],
	&"stain": ["res://assets/decals/stain_0.png", "res://assets/decals/stain_1.png", "res://assets/decals/stain_2.png"],
	&"mold": ["res://assets/decals/mold_0.png", "res://assets/decals/mold_1.png"],
}


func id() -> StringName:
	return &"grime"


func always() -> bool:
	return true


func plan_room(job: DecorJob) -> void:
	var rng: RandomNumberGenerator = job.rng_for(id())
	var ctx: HouseContext = job.ctx
	var fp: FloorPlan = job.fp
	var area: PlacementArea = job.area
	var damp: bool = (job.arch != null and job.arch.wet > 0.0) or ctx.wetness_at(fp.index, job.room.rect.get_center()) > 0.0
	var grime: float = ctx.history.mod(&"grime")
	var floor_y: float = fp.floor_y
	var h: float = fp.ceiling_y()
	var r: Rect2 = area.inner
	# Taches au sol.
	for i: int in rng.randi_range(0, 2):
		var s: float = rng.randf_range(0.8, 2.0)
		var p := Vector2(rng.randf_range(r.position.x + 0.3, r.end.x - 0.3), rng.randf_range(r.position.y + 0.3, r.end.y - 0.3))
		var basis := Basis(Vector3.UP, rng.randf_range(-PI, PI))
		_add(job, rng, &"stain", Transform3D(basis, Vector3(p.x, floor_y, p.y)), Vector3(s, 0.4, s), rng.randf_range(0.6, 0.95))
	# Coulures depuis le plafond.
	var leaks: int = rng.randi_range(0, 2 if damp else 1)
	for i: int in leaks:
		var side: int = rng.randi_range(0, 3)
		var rr: Vector2 = area.side_range(side)
		var w: float = rng.randf_range(0.7, 1.5)
		if rr.y - rr.x < w + 0.2:
			continue
		var leak_len: float = rng.randf_range(1.2, minf(2.3, fp.wall_height - 0.2))
		var u: float = rng.randf_range(rr.x + w * 0.5 + 0.05, rr.y - w * 0.5 - 0.05)
		var p: Vector2 = area.wall_point(side, u, 0.0)
		_add(job, rng, &"leak", wall_xf(side, Vector3(p.x, h - leak_len * 0.5, p.y)), Vector3(w, 0.2, leak_len), rng.randf_range(0.7, 1.0))
	# Moisissure : coin de plafond, ou bas de mur (remontées d'humidité).
	if rng.randf() < minf((0.75 if damp else 0.3) * grime, 1.0):
		var corner := Vector2(r.position.x if rng.randf() < 0.5 else r.end.x, r.position.y if rng.randf() < 0.5 else r.end.y)
		var s: float = rng.randf_range(1.0, 2.2)
		var toward: Vector2 = (r.get_center() - corner).normalized() * s * 0.25
		var basis := Basis(Vector3(1, 0, 0), Vector3(0, -1, 0), Vector3(0, 0, -1)) * Basis(Vector3.UP, rng.randf_range(-PI, PI))
		_add(job, rng, &"mold", Transform3D(basis, Vector3(corner.x + toward.x, h, corner.y + toward.y)), Vector3(s, 0.3, s), rng.randf_range(0.7, 1.0))
	if rng.randf() < minf((0.6 if damp else 0.25) * grime, 1.0):
		var side: int = rng.randi_range(0, 3)
		var rr: Vector2 = area.side_range(side)
		var w: float = rng.randf_range(0.8, 1.8)
		if rr.y - rr.x > w + 0.2:
			var u: float = rng.randf_range(rr.x + w * 0.5, rr.y - w * 0.5)
			var p: Vector2 = area.wall_point(side, u, 0.0)
			_add(job, rng, &"mold", wall_xf(side, Vector3(p.x, floor_y + w * 0.3, p.y)), Vector3(w, 0.2, w * 0.8), rng.randf_range(0.6, 0.9))


func _add(job: DecorJob, rng: RandomNumberGenerator, kind: StringName, xf: Transform3D, size: Vector3, alpha: float) -> void:
	var paths: Array = DECALS[kind]
	var d := DecorPlan.DecalSpec.new()
	d.texture = paths[rng.randi_range(0, paths.size() - 1)]
	d.xf = xf
	d.size = size
	d.color = Color(1.0, 1.0, 1.0, alpha)
	d.level = job.fp.index
	d.room = job.room.id
	job.out.decals.append(d)


## Decal plaqué sur une face de mur : Y local vers la pièce (projection dans le mur),
## Z local vers le bas pour que le haut de la texture soit en haut.
static func wall_xf(side: int, pos: Vector3) -> Transform3D:
	var n2: Vector2 = PlacementArea.side_normal(side)
	var y := Vector3(n2.x, 0.0, n2.y)
	var z := Vector3.DOWN
	var x: Vector3 = y.cross(z)
	return Transform3D(Basis(x, y, z), pos)
