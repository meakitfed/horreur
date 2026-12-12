class_name GroundSealedCriterion
extends ShelterCriterion
## Rez-de-chaussée fermé : aucune ouverture béante sur un mur extérieur du niveau du sol.
## Béante : brèche de dégâts assez basse pour passer, porte extérieure qui ne se ferme pas (arrachée,
## absente, sortie d'un gond), passage ouvert vers dehors ; et, si broken_windows, fenêtre dont
## au moins window_missing_fraction des carreaux manquent (pas seulement fêlés ou en éclats), sans
## planches ni volets fermés.

## Une brèche dont le bas est plus haut (m au-dessus du plancher) ne laisse pas passer.
@export var breach_max_bottom: float = 1.2
@export var broken_windows: bool = true
## Part des carreaux absents à partir de laquelle une fenêtre est béante.
@export_range(0.0, 1.0) var window_missing_fraction: float = 1.0
## Nombre d'ouvertures béantes tolérées.
@export var max_open: int = 0


func passes(house: ProceduralHouse) -> bool:
	return open_count(house) <= max_open


## Nombre d'ouvertures béantes au rez-de-chaussée.
func open_count(house: ProceduralHouse) -> int:
	var ctx: HouseContext = house.ctx
	var ground: int = ctx.plan.ground_index
	var n: int = 0
	var doors: Dictionary = {}  # Opening -> DoorInfo
	var data: OpeningsData = OpeningsData.of(ctx)
	if data != null:
		for info: OpeningsData.DoorInfo in data.doors:
			doors[info.opening] = info
	for w: HouseWall in ctx.walls:
		if w.level != ground or not w.exterior():
			continue
		for o: HousePlan.Opening in w.openings:
			if o.kind == HousePlan.Kind.BREACH:
				if o.bottom <= breach_max_bottom:
					n += 1
			elif o.is_door() and o.kind != HousePlan.Kind.FRONT_DOOR:
				var info: OpeningsData.DoorInfo = doors.get(o)
				if info == null or not FrontDoorCriterion.closable(info):
					n += 1
	if broken_windows and data != null:
		for wi: OpeningsData.WindowInfo in data.windows:
			if wi.opening.level == ground and _window_open(wi):
				n += 1
	return n


func _window_open(wi: OpeningsData.WindowInfo) -> bool:
	if wi.boards > 0 or wi.opening.boarded:
		return false
	if wi.shutter_states.size() > 0 and Array(wi.shutter_states).all(func(s: int) -> bool: return s == OpeningsData.Shutter.CLOSED):
		return false
	if wi.pane_states.is_empty():
		return false
	var missing: int = 0
	for p: int in wi.pane_states:
		if p >= OpeningsData.PANE_MISSING:
			missing += 1
	return float(missing) / float(wi.pane_states.size()) >= window_missing_fraction
