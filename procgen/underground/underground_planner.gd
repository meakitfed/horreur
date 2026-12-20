class_name UndergroundPlanner
extends RefCounted
## Plan de tous les réseaux souterrains d'un monde (données seules, déterministe) :
## - sous un établissement (settlement_chance) : réseau calé sur la trappe d'une cave (la
##   première maison reliée fixe le repère du réseau), puis d'autres caves alignées reliées ;
## - mines isolées (wild_networks) : repère tiré au hasard.
## Chaque réseau reçoit ses entrées en surface ; un réseau sans entrée ni cave reliée est retiré.

## Cases réservées devant la trappe de la première cave (l'escalier y passera) : la croissance
## part juste après.
const ANCHOR_RESERVE := 3
## Trappes essayées par maison pour caler un réseau.
const ANCHOR_TRIES := 4
## Essais de point de départ d'une mine isolée.
const WILD_TRIES := 12

var ctx: GenContext
var tuning: UndergroundTuning
var networks: Array[UndergroundNetwork] = []
var corridor_ceiling: float = 2.3
var _taken: Array[Vector2] = []


func _init(p_ctx: GenContext, p_tuning: UndergroundTuning) -> void:
	ctx = p_ctx
	tuning = p_tuning
	corridor_ceiling = UndergroundModules.by_id(&"couloir").ceiling


func plan() -> Array[UndergroundNetwork]:
	for s: int in ctx.settlements.size():
		var rng: RandomNumberGenerator = ctx.rng("underground/settlement/%d" % s)
		if rng.randf() < tuning.settlement_chance:
			_settlement_network(ctx.settlements[s], rng)
	for w: int in tuning.wild_networks:
		_wild_network(ctx.rng("underground/wild/%d" % w))
	for k: int in networks.size():
		networks[k].id = k
	return networks


func _new_net(rng: RandomNumberGenerator) -> UndergroundNetwork:
	var n := UndergroundNetwork.new()
	n.cell = tuning.cell
	n.step = tuning.level_step
	n.id = networks.size()
	n.noise_seed = rng.randi()
	return n


func _layout(n: UndergroundNetwork, rng: RandomNumberGenerator) -> UndergroundLayout:
	var l := UndergroundLayout.new(n, tuning, ctx, rng)
	l.taken = _taken
	return l


func _settlement_network(st: Settlement, rng: RandomNumberGenerator) -> void:
	var lots: Array[Lot] = st.lots.duplicate()
	_shuffle(lots, rng)
	for lot: Lot in lots:
		var plan: HousePlan = UndergroundLinks.plan_for(lot, ctx)
		# Plusieurs trappes possibles : la première dont le réseau pousse assez et dont
		# l'escalier se réalise.
		for k: int in ANCHOR_TRIES:
			if _anchor_network(st, lot, plan, k, rng):
				return
	# Aucune cave ne peut caler le réseau : mine sous l'établissement, tournée comme ses maisons
	# (les caves alignées peuvent encore s'y relier).
	if not st.lots.is_empty():
		var n2: UndergroundNetwork = _new_net(rng)
		n2.yaw = st.lots[0].yaw
		n2.origin = st.center
		var layout2: UndergroundLayout = _layout(n2, rng)
		var target2: int = rng.randi_range(tuning.cells_range.x, tuning.cells_range.y)
		if layout2.grow(Vector2i.ZERO, rng.randi_range(0, 3), target2) >= tuning.cells_range.x / 2:
			layout2.fix_height()
			_link_others(n2, layout2, UndergroundLinks.new(layout2, corridor_ceiling), st, null, rng)
			_finish(n2, layout2, rng)


## Réseau calé sur la k-ième trappe possible de la maison du lot. Vrai si gardé.
func _anchor_network(st: Settlement, lot: Lot, plan: HousePlan, k: int, rng: RandomNumberGenerator) -> bool:
	var n: UndergroundNetwork = _new_net(rng)
	n.yaw = lot.yaw
	n.origin = lot.center
	var layout: UndergroundLayout = _layout(n, rng)
	var links := UndergroundLinks.new(layout, corridor_ceiling)
	var fits: Array[UndergroundLinks.Fit] = links.fits(lot, plan, rng, true)
	if fits.size() <= k:
		return false
	var f: UndergroundLinks.Fit = fits[k]
	# Repère calé sur le haut de l'escalier : il tombe au centre de la case (0, 0).
	var top: Vector2 = Vector2(f.a0, f.across) if f.side % 2 == 0 else Vector2(f.across, f.a0)
	n.origin = n.to_world(top)
	f = links.fit_room(lot, plan, f.room, f.side, false)
	if f == null:
		return false
	var dir: Vector2i = UndergroundNetwork.DIRS[f.side]
	var allowed: Dictionary[Vector2i, bool] = {}
	for i: int in ANCHOR_RESERVE:
		allowed[dir * i] = true
	layout.reserved = allowed.duplicate()
	var target: int = rng.randi_range(tuning.cells_range.x, tuning.cells_range.y)
	if layout.grow(dir * ANCHOR_RESERVE, f.side, target) < tuning.cells_range.x / 2:
		return false
	layout.reserved.clear()
	layout.fix_height()
	# Pas d'escalier possible (autre lot sur le chemin, trop profond...) : essai suivant.
	if links.realize(f, allowed) == null:
		return false
	_link_others(n, layout, links, st, lot, rng)
	_finish(n, layout, rng)
	return true


## Autres caves de l'établissement, alignées sur le réseau, reliées avec cellar_link_chance.
func _link_others(n: UndergroundNetwork, layout: UndergroundLayout, links: UndergroundLinks, st: Settlement, anchor: Lot, rng: RandomNumberGenerator) -> void:
	for lot: Lot in st.lots:
		if lot == anchor or not links.aligned(lot) or rng.randf() >= tuning.cellar_link_chance:
			continue
		var plan: HousePlan = UndergroundLinks.plan_for(lot, ctx)
		for f: UndergroundLinks.Fit in links.fits(lot, plan, rng, false):
			if links.realize(f, {}) != null:
				break


func _wild_network(rng: RandomNumberGenerator) -> void:
	var lim: float = ctx.map_size * 0.5 - tuning.map_margin * 2.0
	for _t: int in WILD_TRIES:
		var n: UndergroundNetwork = _new_net(rng)
		n.yaw = rng.randf() * TAU
		n.origin = Vector2(rng.randf_range(-lim, lim), rng.randf_range(-lim, lim))
		var layout: UndergroundLayout = _layout(n, rng)
		if layout.under_lot(Vector2i.ZERO, tuning.map_margin):
			continue
		var target: int = rng.randi_range(tuning.cells_range.x, tuning.cells_range.y)
		if layout.grow(Vector2i.ZERO, rng.randi_range(0, 3), target) < tuning.cells_range.x / 2:
			continue
		layout.fix_height()
		if _finish(n, layout, rng):
			return


## Entrées, modules, hauteurs ; garde le réseau s'il est accessible. Vrai si gardé.
func _finish(n: UndergroundNetwork, layout: UndergroundLayout, rng: RandomNumberGenerator) -> bool:
	var ent := UndergroundEntrances.new(layout, corridor_ceiling)
	ent.add(rng.randi_range(tuning.entrances_range.x, tuning.entrances_range.y), rng)
	if n.entrances.is_empty() and n.links.is_empty():
		return false
	for at: Vector2i in UndergroundLayout.sorted_keys(n):
		var c: UndergroundNetwork.Cell = n.get_cell(at)
		c.floor_y = n.level_y(c.level) + c.rise * 0.5
		if not UndergroundModules.assign(c, rng):
			push_warning("souterrain : aucun module pour la case %s (masque %d)" % [at, c.mask])
	for at: Vector2i in n.cells:
		_taken.append(n.to_world(n.cell_center(at)))
	networks.append(n)
	return true


static func _shuffle(a: Array, rng: RandomNumberGenerator) -> void:
	for i: int in range(a.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var t: Variant = a[i]
		a[i] = a[j]
		a[j] = t
