class_name SandboxProcCage
extends SandboxCage
## Cage des monstres procéduraux : construits par le PMSpawner de la partie, d'un archétype choisi ou au hasard.

## Id réseau réservé, loin de ceux que compte le PMSpawner.
const MONSTER_ID := 900
const YAW := 0.0

var seed_value: int = -1
## &"" : n'importe lequel.
var archetype: StringName = &""

var _name_label: Label3D


func id() -> StringName:
	return &"procedural"


func title() -> String:
	return "Procédural"


func populate() -> void:
	super()
	_name_label = sandbox.kit.label(self, "", Vector3(-sandbox.tuning.cage_door.x * 0.5, 2.65, 0.06), 0.14)
	sandbox.spawner.spawned.connect(_on_spawned)


## Un bouton par archétype : la graine suivante de cet archétype apparaît.
func add_choices(panel: SandboxPanel) -> void:
	panel.button(&"archetype/hasard", "N'importe lequel", func(_by: Node3D) -> void: _choose(&""))
	for a: PMArchetype in PMArchetypeRegistry.LIST:
		panel.button(StringName("archetype/%s" % a.id), a.display_name, func(_by: Node3D) -> void: _choose(a.id))


func monster() -> ProcMonster:
	return sandbox.spawner.monsters.get(MONSTER_ID)


## Une graine différente à chaque fois.
func spawn() -> void:
	remove()
	seed_value = maxi(seed_value + 1, sandbox.tuning.proc_seed)
	while archetype != &"" and PMArchetypeRegistry.pick(seed_value).id != archetype:
		seed_value += 1
	sandbox.spawner.spawn_local(MONSTER_ID, seed_value, center(), YAW)


func remove() -> void:
	sandbox.spawner.remove_local(MONSTER_ID)
	_name_label.text = ""


func has_monster() -> bool:
	return is_instance_valid(monster())


## Refermée sur un monstre resté dedans, la cage le retient ; dehors, il reste libre.
func set_open(on: bool) -> void:
	super(on)
	if has_monster():
		_hold(monster())


func _choose(id_wanted: StringName) -> void:
	archetype = id_wanted
	spawn()


func _on_spawned(m: ProcMonster) -> void:
	if m == monster():
		var kind: PMArchetype = m.genome.get_archetype()
		_name_label.text = "%s, graine %d" % [kind.display_name if kind != null else "Sans archétype", seed_value]
		_hold(m)
		_apply_sleep()


## Ces monstres n'ont pas de collision : c'est leur monde qui les tient dans la cage.
func _hold(m: ProcMonster) -> void:
	var inside: bool = area().has_point(Vector2(m.global_position.x, m.global_position.z))
	if inside and not is_open:
		sandbox.pm_world.cages[m] = area()
	else:
		sandbox.pm_world.cages.erase(m)


func _apply_sleep() -> void:
	if not has_monster():
		return
	var m: ProcMonster = monster()
	m.process_mode = Node.PROCESS_MODE_DISABLED if asleep else Node.PROCESS_MODE_INHERIT
