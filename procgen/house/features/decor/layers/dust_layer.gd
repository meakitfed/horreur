extends DecorLayer
## Poussière et toiles d'araignée : un voile de poussière au sol (plus dense le long des murs),
## des toiles dans les coins du plafond ; selon le délabrement, le décor de la pièce et son
## histoire (une pièce condamnée en est couverte).


func id() -> StringName:
	return &"dust"


func always() -> bool:
	return true


func plan_room(job: DecorJob) -> void:
	var rng: RandomNumberGenerator = job.rng_for(id())
	var decay: float = job.ctx.history.decay
	var fp: FloorPlan = job.fp
	var r: Rect2 = job.area.inner
	# Voile de poussière au sol.
	var dust: float = (job.decor.dust if job.decor != null else 1.0) * job.mult(&"dust")
	var a: float = clampf((0.15 + 0.6 * decay) * dust * rng.randf_range(0.8, 1.1), 0.0, 0.95)
	if a > 0.1:
		var d := DecorPlan.DecalSpec.new()
		d.texture = "gen:dust"
		d.xf = Transform3D(Basis.IDENTITY, Vector3(r.get_center().x, fp.floor_y, r.get_center().y))
		d.size = Vector3(r.size.x, 0.3, r.size.y)
		d.color = Color(1.0, 1.0, 1.0, a)
		d.level = fp.index
		d.room = job.room.id
		d.visible = 25.0
		job.out.decals.append(d)
	# Toiles d'araignée dans les coins du plafond.
	var chance: float = clampf((job.decor.cobweb_chance if job.decor != null else 0.25) * job.mult(&"cobweb") * (0.4 + decay), 0.0, 0.95)
	var top: float = fp.ceiling_y() - 0.018
	for c: int in 4:
		if rng.randf() >= chance:
			continue
		var right: bool = c % 2 == 1
		var far: bool = c >= 2
		var corner := Vector3(r.end.x - 0.01 if right else r.position.x + 0.01, top, r.end.y - 0.01 if far else r.position.y + 0.01)
		var dx := Vector3(-1.0 if right else 1.0, 0.0, 0.0)
		var dz := Vector3(0.0, 0.0, -1.0 if far else 1.0)
		var sa: float = rng.randf_range(0.25, 0.6)
		var sb: float = rng.randf_range(0.25, 0.6)
		var sh: float = rng.randf_range(0.2, 0.5)
		for attempt: int in 2:
			var xf := Transform3D(Basis(dx * sa, Vector3.UP * sh, dz * sb), corner)
			var box: AABB = xf * AABB(Vector3(0.0, -1.0, 0.0), Vector3(1.0, 1.0, 1.0))
			if job.fits(box, null):
				var it := DecorItem.new()
				it.key = StringName("@cobweb|%d" % rng.randi_range(0, 3))
				it.xf = xf
				it.box = box
				it.level = fp.index
				it.room = job.room.id
				it.layer = &"dust"
				it.visible = 18.0
				job.add(it)
				break
			sa *= 0.5
			sb *= 0.5
			sh *= 0.5
