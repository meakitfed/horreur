extends HouseFeature
## Trappe vers la mine (cave reliée) : si l'étape underground en a posé une (ctx.mine_hatch),
## perce le sol de la pièce du sous-sol et réserve le trou et son palier (ni meuble, ni dégât,
## ni décor dessus). L'escalier, ses murs et son garde-corps appartiennent au réseau souterrain.
## Données publiées : ctx.data(&"mine_hatch") (MineHatch) si la trappe est posée.


func id() -> StringName:
	return &"mine_hatch"


func plan(ctx: HouseContext) -> void:
	var h: MineHatch = ctx.mine_hatch
	if h == null or h.level >= ctx.plan.levels.size():
		return
	var fp: FloorPlan = ctx.plan.levels[h.level]
	if fp.kind != FloorPlan.Kind.BASEMENT:
		return
	for room: HousePlan.Room in fp.rooms:
		if room.uid != h.room_uid or room.uid >= ctx.floors.size() or ctx.floors[room.uid] == null:
			continue
		ctx.floors[room.uid].add_hole(h.hole)
		ctx.reservations.reserve_rect(h.level, room.id, h.landing, fp.slab_bottom(), fp.ceiling_y(), id(), &"hole")
		ctx.publish(id(), h)
		return
