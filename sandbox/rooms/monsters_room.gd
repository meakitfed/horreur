extends SandboxRoom
## Une cage vitrée par monstre de MonsterRegistry, et une pour les monstres procéduraux. Une barrière garde le
## joueur hors de portée de saisie tant que la porte est fermée.

var cages: Array[SandboxCage] = []


func id() -> StringName:
	return &"monstres"


func title() -> String:
	return "Monstres"


func room_size() -> Vector2:
	var n: int = MonsterRegistry.DEFS.size() + 1
	return Vector2(n * (tuning.cage_size.x + tuning.cage_wall) + tuning.cage_wall, tuning.corridor + tuning.cage_size.y + tuning.cage_wall)


func build() -> void:
	for def: MonsterDef in MonsterRegistry.DEFS:
		_add_cage(SandboxDefCage.new(def))
	_add_cage(SandboxProcCage.new())
	var h: float = tuning.wall_height
	for i: int in cages.size() + 1:
		kit.block(self, Vector3(tuning.cage_wall, h, tuning.cage_size.y), Vector3(_wall_x(i), h * 0.5, -tuning.corridor - tuning.cage_size.y * 0.5), tuning.wall_color)
	kit.block(self, Vector3(size.x, h, tuning.cage_wall), Vector3(0.0, h * 0.5, -size.y + tuning.cage_wall * 0.5), tuning.wall_color)


func populate() -> void:
	for i: int in cages.size() + 1:
		SandboxCage.add_rail(self, kit, Vector3(tuning.cage_wall, 0.0, tuning.rail_distance), Vector3(_wall_x(i), 0.0, -tuning.corridor + tuning.rail_distance * 0.5))
	for cage: SandboxCage in cages:
		cage.populate()
	(cages[-1] as SandboxProcCage).add_choices(panel("Archétype", PMArchetypeRegistry.LIST.size() + 1, Wall.FRONT, -tuning.door_width * 0.5 - 0.6 - SandboxPanel.width_for(PMArchetypeRegistry.LIST.size() + 1) * 0.5))


func _add_cage(cage: SandboxCage) -> void:
	cage.sandbox = sandbox
	cage.position = Vector3(_wall_x(cages.size()) + (tuning.cage_wall + tuning.cage_size.x) * 0.5, 0.0, -tuning.corridor)
	cages.append(cage)
	add_child(cage)
	cage.build()


## Milieu du mur à gauche de la cage i.
func _wall_x(i: int) -> float:
	return (tuning.cage_wall - size.x) * 0.5 + i * (tuning.cage_size.x + tuning.cage_wall)
