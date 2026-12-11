class_name HousePalette
extends RefCounted
## Matériaux d'une maison, tirés selon son style (HouseStyle) : façade, toit, et pour chaque
## pièce (indice Room.uid) un revêtement mural et un sol (avec la surface des pas associée).
## Sous-sol en béton ou en maçonnerie (surface « stone »), planchers en bois aux étages.
## Les matériaux sont partagés entre maisons (HouseMaterials) ; les surfaces exposées à la pluie
## (façade, soubassement, toit, perrons) en ont une variante mouillable (exterior_wet...).

var exterior: Material
var foundation: Material
var roof: Material
var ceiling: Material
var trim: Material
var soffit: Material
var glass: Material
var board: Material
## Variantes mouillables par la météo (HouseMaterials.weathered).
var exterior_wet: Material
var foundation_wet: Material
var roof_wet: Material
var stoop_wet: Material
var room_walls: Array[Material] = []
var room_floors: Array[Material] = []
var room_surfaces: Array[StringName] = []

static var _glass: StandardMaterial3D


func _init(plan: HousePlan, style: HouseStyle, rng: RandomNumberGenerator) -> void:
	exterior = HouseMaterials.pick_option(rng, style.exterior, "plaster_exterior")
	foundation = HouseMaterials.resolve("concrete")
	roof = HouseMaterials.pick_option(rng, style.roof, "roof")
	ceiling = HouseMaterials.pick_option(rng, style.ceilings, "plaster_interior")
	trim = HouseMaterials.resolve("planks_dark", Color(0.55, 0.5, 0.47))
	soffit = HouseMaterials.resolve("planks", Color(0.45, 0.43, 0.42))
	board = HouseMaterials.resolve("planks", Color(0.6, 0.57, 0.53))
	exterior_wet = HouseMaterials.weathered(exterior)
	foundation_wet = HouseMaterials.weathered(foundation)
	roof_wet = HouseMaterials.weathered(roof)
	stoop_wet = HouseMaterials.weathered(foundation, HouseMaterials.Wet.GROUND)
	if _glass == null:
		_glass = StandardMaterial3D.new()
		_glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glass.albedo_color = Color(0.32, 0.36, 0.34, 0.28)
		_glass.roughness = 0.25
		_glass.metallic_specular = 0.7
		_glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	glass = _glass

	# Même revêtement pour plusieurs pièces de la maison : on tire une petite palette commune.
	var living_walls: Array[Material] = []
	for i: int in rng.randi_range(style.wall_palette_size.x, style.wall_palette_size.y):
		living_walls.append(HouseMaterials.pick_option(rng, style.living_walls))
	var wood_floor: Material = HouseMaterials.pick_option(rng, style.wood_floors, "planks")
	var cellar_wall: Material = HouseMaterials.pick_option(rng, style.cellar_walls, "concrete")
	var tiles: Material = HouseMaterials.pick_option(rng, style.tiled_walls, "tiles_wall_white")
	var kitchen_floor: Material = HouseMaterials.pick_option(rng, style.kitchen_floors, "tiles_checker")
	var bath_floor: Material = HouseMaterials.pick_option(rng, style.bath_floors, "tiles_dirty")
	var concrete: Material = HouseMaterials.resolve("concrete")
	for room: HousePlan.Room in plan.all_rooms():
		var wall: Material = living_walls[rng.randi_range(0, living_walls.size() - 1)]
		var floor_mat: Material = wood_floor
		var surface: StringName = &"wood"
		var kind: int = plan.levels[room.level].kind
		if kind == FloorPlan.Kind.BASEMENT:
			wall = cellar_wall if rng.randf() < 0.75 else concrete
			floor_mat = concrete
			surface = &"stone"
		elif kind == FloorPlan.Kind.UPPER:
			# Étages : planchers en bois partout ; carrelage mural dans la salle de bain.
			if room.type == HousePlan.RoomType.BATHROOM:
				wall = tiles
			elif room.type == HousePlan.RoomType.STORAGE and rng.randf() < 0.4:
				wall = HouseMaterials.resolve("planks")
		else:
			match room.type:
				HousePlan.RoomType.KITCHEN:
					if rng.randf() < 0.5:
						wall = tiles
					if rng.randf() < 0.65:
						floor_mat = kitchen_floor
						surface = &"stone"
				HousePlan.RoomType.BATHROOM:
					wall = tiles if rng.randf() < 0.8 else concrete
					floor_mat = bath_floor
					surface = &"stone"
				HousePlan.RoomType.STORAGE:
					var r: float = rng.randf()
					wall = HouseMaterials.resolve("brick") if r < 0.35 else (concrete if r < 0.6 else wall)
					if rng.randf() < 0.5:
						floor_mat = concrete
						surface = &"stone"
				HousePlan.RoomType.CORRIDOR, HousePlan.RoomType.HALL:
					if rng.randf() < 0.3:
						floor_mat = kitchen_floor
						surface = &"stone"
		room_walls.append(wall)
		room_floors.append(floor_mat)
		room_surfaces.append(surface)
