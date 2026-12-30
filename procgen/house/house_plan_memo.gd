class_name HousePlanMemo
extends RefCounted
## Plan du mobilier ou du décor d'une maison, noté et relu (WorldMemo) : ce que la feature ajoute à
## ctx.props, ctx.surfaces et ctx.reservations depuis la création de cet objet, et le DecorPlan.
## L'anti-répétition (ctx.usage) n'est pas gardée : seuls ces deux plans s'en servent, et ils
## sont toujours relus ensemble.

var ctx: HouseContext
var _key: String
var _props: int = 0
var _surfaces: int = 0
var _entries: int = 0


func _init(p_ctx: HouseContext, feature: StringName) -> void:
	ctx = p_ctx
	_key = ctx.memo_prefix + feature
	_props = ctx.props.size()
	_surfaces = ctx.surfaces.size()
	_entries = ctx.reservations.entries.size()


func save(decor: DecorPlan = null) -> void:
	if not ctx.memo.recording:
		return
	var d: Dictionary = {
		"props": WorldMemo.pack(ctx.props.slice(_props)),
		"surfaces": WorldMemo.pack(ctx.surfaces.slice(_surfaces)),
		"entries": WorldMemo.pack(ctx.reservations.entries.slice(_entries)),
	}
	if decor != null:
		d["items"] = WorldMemo.pack(decor.items)
		d["decals"] = WorldMemo.pack(decor.decals)
		d["stories"] = decor.stories
		d["decors"] = decor.decors
	ctx.memo.put(_key, d)


## Remet le plan noté. Faux s'il n'y en a pas.
func restore(decor: DecorPlan = null) -> bool:
	if not ctx.memo.has(_key):
		return false
	var d: Dictionary = ctx.memo.fetch(_key)
	for o: Object in WorldMemo.unpack(d["props"], HouseProp):
		ctx.props.append(o as HouseProp)
	for o: Object in WorldMemo.unpack(d["surfaces"], HouseSurface):
		ctx.surfaces.append(o as HouseSurface)
	for o: Object in WorldMemo.unpack(d["entries"], HouseReservations.Entry):
		ctx.reservations.entries.append(o as HouseReservations.Entry)
	if decor != null:
		for o: Object in WorldMemo.unpack(d["items"], DecorItem):
			decor.items.append(o as DecorItem)
		for o: Object in WorldMemo.unpack(d["decals"], DecorPlan.DecalSpec):
			decor.decals.append(o as DecorPlan.DecalSpec)
		decor.stories = d["stories"]
		decor.decors = d["decors"]
	return true
