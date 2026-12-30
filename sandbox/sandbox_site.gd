class_name SandboxSite
extends Node3D
## Lieu du bac à sable (nœud « World » de sa scène, comme le monde généré : la survie s'y branche par `generated` et
## `ctx`). Terrain clos, hall, salles de SandboxRooms de part et d'autre, navmesh cuit au chargement.
## `ctx` est un contexte de monde plat et vide : ce qu'attendent les monstres procéduraux et le directeur.

signal generated(ctx: GenContext)

const NavigationStep := preload("res://procgen/navigation/navigation_step.gd")
const NAV_WAIT_MS := 8000
## Marge de carte au-delà du terrain (m) : les points d'apparition refusent les bords.
const MAP_MARGIN := 24.0

var ctx: GenContext
var rooms: Array[SandboxRoom] = []
var hall_length: float = 0.0

var _sandbox: Sandbox
var _kit: SandboxKit
var _tuning: SandboxTuning


func build(sandbox: Sandbox) -> void:
	_sandbox = sandbox
	_kit = sandbox.kit
	_tuning = sandbox.tuning
	ctx = GenContext.new(_tuning.house_seed)
	ctx.map_size = _tuning.ground_size + MAP_MARGIN
	ctx.height = MapGrid.new(ctx.map_size, 4.0)
	ctx.water_level = -50.0
	_build_ground()
	for script: GDScript in SandboxRooms.LIST:
		var room: SandboxRoom = script.new()
		room.setup(sandbox)
		rooms.append(room)
	_lay_out()
	_build_hall()
	for room: SandboxRoom in rooms:
		room.build_shell()
		@warning_ignore("redundant_await")
		await room.build()
	await _bake()


func room_of(id: StringName) -> SandboxRoom:
	for r: SandboxRoom in rooms:
		if r.id() == id:
			return r
	return null


func finish() -> void:
	var h: float = _tuning.wall_height
	_kit.block(self, Vector3(hall_length, 0.15, _tuning.hall_width), Vector3(0.0, h + 0.075, 0.0), _tuning.wall_color)
	generated.emit(ctx)
	for room: SandboxRoom in rooms:
		room.finish_shell()
		room.populate()


# --------------------------------------------------------------------------- structure

func _build_ground() -> void:
	var g: float = _tuning.ground_size
	_kit.block(self, Vector3(g, 0.5, g), Vector3(0.0, -0.25, 0.0), _tuning.floor_color)
	for s: float in [-1.0, 1.0]:
		_kit.block(self, Vector3(g, 5.0, 0.4), Vector3(0.0, 2.5, s * g * 0.5), _tuning.wall_color)
		_kit.block(self, Vector3(0.4, 5.0, g), Vector3(s * g * 0.5, 2.5, 0.0), _tuning.wall_color)


## Salles de chaque côté, côte à côte et centrées ; le hall prend la longueur du côté le plus long.
func _lay_out() -> void:
	var z: float = _tuning.hall_width * 0.5
	for side: SandboxRoom.HallSide in [SandboxRoom.HallSide.NORTH, SandboxRoom.HallSide.SOUTH]:
		var row: Array[SandboxRoom] = rooms.filter(func(r: SandboxRoom) -> bool: return r.side() == side)
		var x: float = -_length(row) * 0.5
		for r: SandboxRoom in row:
			var w: float = r.size.x + _tuning.room_gap
			var north: bool = side == SandboxRoom.HallSide.NORTH
			r.position = Vector3(x + w * 0.5, 0.0, -z if north else z)
			r.rotation.y = 0.0 if north else PI
			x += w
			add_child(r)
		hall_length = maxf(hall_length, _length(row))


func _length(row: Array[SandboxRoom]) -> float:
	var total: float = 0.0
	for r: SandboxRoom in row:
		total += r.size.x + _tuning.room_gap
	return total


func _build_hall() -> void:
	var h: float = _tuning.wall_height
	var w: float = _tuning.hall_width
	var t: float = SandboxRoom.WALL
	for s: float in [-1.0, 1.0]:
		_kit.block(self, Vector3(t, h, w), Vector3(s * (hall_length + t) * 0.5, h * 0.5, 0.0), _tuning.wall_color)
		var side: SandboxRoom.HallSide = SandboxRoom.HallSide.NORTH if s < 0.0 else SandboxRoom.HallSide.SOUTH
		var used: float = _length(rooms.filter(func(r: SandboxRoom) -> bool: return r.side() == side))
		var rest: float = (hall_length - used) * 0.5
		if rest > 0.01:  # Côté le plus court : murs pleins aux deux bouts.
			for e: float in [-1.0, 1.0]:
				_kit.block(self, Vector3(rest, h, t), Vector3(e * (used + rest) * 0.5, h * 0.5, s * (w + t) * 0.5), _tuning.wall_color)
	var lights: int = maxi(roundi(hall_length / 8.0), 1)
	for i: int in lights:
		_kit.light(self, Vector3((i + 0.5) * hall_length / lights - hall_length * 0.5, h - 0.35, 0.0))


# --------------------------------------------------------------------------- navigation

## Cuit en tâche de fond tout ce qui est fixe ici (portes et boutons n'existent pas encore), puis attend la carte.
func _bake() -> void:
	var map: RID = get_world_3d().navigation_map
	NavigationStep.setup_map(map)
	var nm: NavigationMesh = NavigationStep.new_navmesh()
	var source := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, source, self)
	var done: Array[bool] = [false]
	NavigationServer3D.bake_from_source_geometry_data_async(nm, source, func() -> void: done[0] = true)
	while not done[0]:
		await get_tree().process_frame
	var region := NavigationRegion3D.new()
	region.name = &"Navigation"
	region.navigation_mesh = nm
	add_child(region)
	var end: int = Time.get_ticks_msec() + NAV_WAIT_MS
	while not NavigationServer3D.map_get_closest_point_owner(map, Vector3.ZERO).is_valid():
		if Time.get_ticks_msec() > end:
			push_warning("Bac à sable : navigation pas prête")
			return
		await get_tree().physics_frame
