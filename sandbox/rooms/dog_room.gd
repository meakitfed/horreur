extends SandboxRoom
## Enclos du chien : le vrai compagnon de la partie, sa relation et ses besoins réglés au bouton, une gamelle, une
## balle, des obstacles, une niche derrière une porte, et ce qu'il comprend affiché au mur.

const BOWL_KEY := "d:bac_gamelle"
const BOWL_ITEM := &"croquettes"
const TOY_TAG := &"toy"
const NICHE := 3.2
const DOOR := Vector3(0.95, 2.05, 0.05)

var board: SandboxDogBoard


func id() -> StringName:
	return &"chien"


func title() -> String:
	return "Enclos du chien"


func side() -> HallSide:
	return HallSide.SOUTH


func room_size() -> Vector2:
	return Vector2(12.0, 14.0)


## Le chien présent, ou null.
func dog() -> Companion:
	return sandbox.dogs.first()


# --------------------------------------------------------------------------- lieu

func build() -> void:
	var h: float = tuning.wall_height
	var z: float = -size.y + NICHE
	var side_width: float = (size.x - DOOR.x) * 0.5
	for s: float in [-1.0, 1.0]:
		kit.block(self, Vector3(side_width, h, WALL), Vector3(s * (DOOR.x + side_width) * 0.5, h * 0.5, z), tuning.wall_color)
	kit.block(self, Vector3(DOOR.x, h - DOOR.y, WALL), Vector3(0.0, (h + DOOR.y) * 0.5, z), tuning.wall_color)
	# Obstacles : caisses, muret, tremplin.
	kit.block(self, Vector3(0.9, 0.9, 0.9), Vector3(-2.2, 0.45, -8.2), tuning.furniture_color, &"wood")
	kit.block(self, Vector3(0.7, 0.5, 0.7), Vector3(-1.3, 0.25, -8.6), tuning.furniture_color, &"wood")
	kit.block(self, Vector3(2.4, 0.35, 0.25), Vector3(2.4, 0.175, -7.6), tuning.wall_color)


func populate() -> void:
	_add_door()
	kit.light(self, Vector3(0.0, tuning.wall_height - 0.35, -size.y + NICHE * 0.5))
	kit.light(self, Vector3(0.0, tuning.wall_height - 0.35, -8.5))
	add_child(kit.slab(Vector3(0.5, 0.04, 0.5), Vector3(3.6, 0.02, -5.0), Color(0.5, 0.2, 0.15)))
	kit.label(self, "GAMELLE", Vector3(3.6, 0.5, -5.0), 0.12).billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
	var toys: Array[ItemDef] = SurvivalRegistry.ITEMS.filter(func(d: ItemDef) -> bool: return d.has_tag(TOY_TAG))
	for i: int in toys.size():
		sandbox.stock.put("d:bac_jouet_%s" % toys[i].id, toys[i].id, to_global(Vector3(-3.6 + i * 0.6, 0.02, -5.0)))
	_add_bond_panel()
	_add_body_panel()
	board = SandboxDogBoard.create(sandbox)
	board.transform = on_wall(Wall.RIGHT, 7.6)
	add_child(board)
	_add_poster()
	sandbox.dogs.spawned.connect(func(c: Companion) -> void: board.follow(c))
	new_dog()


## Une vraie porte de maison : le chien et les monstres la connaissent.
func _add_door() -> void:
	var door := HouseDoor.new()
	door.name = &"Niche"
	door.setup(Transform3D(Basis.IDENTITY, Vector3(-DOOR.x * 0.5, 0.0, -size.y + NICHE + DOOR.z * 0.5)), 1.0, DOOR, 1.0, 0.0, tuning.house_seed)
	var leaf: Vector3 = (door.get_node(^"Shape") as CollisionShape3D).position
	door.add_child(kit.slab(DOOR, leaf, tuning.furniture_color))
	door.add_child(kit.slab(Vector3(0.12, 0.04, 0.14), leaf + Vector3(DOOR.x * 0.38, -0.05, 0.0), Color(0.6, 0.55, 0.4)))
	add_child(door)
	add_child(door.make_sensor())


## Affiche : un exemple par ordre compris, avec le nom qu'on donne au chien dans les exemples.
func _add_poster() -> void:
	var lines := PackedStringArray()
	for o: OrderDef in sandbox.dogs.def.order_set.orders:
		if not o.examples.is_empty():
			lines.append("%s : « %s »" % [o.name, o.examples[0]])
	var half: int = ceili(lines.size() * 0.5)
	var holder := Node3D.new()
	holder.transform = on_wall(Wall.LEFT, 7.6)
	add_child(holder)
	kit.label(holder, "CE QU'IL COMPREND", Vector3(0.0, 2.9, 0.0), 0.15)
	for c: int in 2:
		var l: Label3D = kit.label(holder, "\n".join(lines.slice(c * half, (c + 1) * half)), Vector3(-2.35 + c * 2.4, 2.75, 0.0), 0.068, 2.3)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		l.vertical_alignment = VERTICAL_ALIGNMENT_TOP


# --------------------------------------------------------------------------- commandes

func _add_bond_panel() -> void:
	var levels: Array[BondLevel] = sandbox.dogs.def.levels
	var count: int = levels.size() + 3
	var p: SandboxPanel = panel("Relation avec toi", count, Wall.LEFT, 0.6 + SandboxPanel.width_for(count) * 0.5)
	p.button(&"chien/nouveau", "Nouveau chien", func(_by: Node3D) -> void: new_dog())
	p.button(&"chien/retirer", "Retirer le chien", func(_by: Node3D) -> void: sandbox.dogs.clear())
	for i: int in levels.size():
		p.button(StringName("chien/palier/%s" % levels[i].id), levels[i].name.capitalize(), func(by: Node3D) -> void: set_level(by, i))
	p.button(&"chien/maitre", "Devenir son maître", func(by: Node3D) -> void: make_master(by))


func _add_body_panel() -> void:
	var needs: Array[NeedDef] = sandbox.dogs.def.needs
	var count: int = needs.size() * 2 + 5
	var p: SandboxPanel = panel("Son état", count, Wall.RIGHT, 0.6 + SandboxPanel.width_for(count) * 0.5)
	for n: NeedDef in needs:
		var text: String = tuning.need_names.get(n.id, String(n.id).capitalize())
		p.button(StringName("chien/%s/plein" % n.id), "%s au plus haut" % text, func(_by: Node3D) -> void: set_need(n.id, 1.0))
		p.button(StringName("chien/%s/vide" % n.id), "%s à zéro" % text, func(_by: Node3D) -> void: set_need(n.id, 0.0))
	p.button(&"chien/blesser", "Blesser", func(_by: Node3D) -> void: _with_dog(func(c: Companion) -> void: c.hurt(c.def.tuning.health * tuning.wound, null)))
	p.button(&"chien/a_terre", "Mettre à terre", func(_by: Node3D) -> void: _with_dog(func(c: Companion) -> void: c.go_down()))
	p.button(&"chien/soigner", "Soigner", func(by: Node3D) -> void: _with_dog(_heal.bind(by)))
	p.button(&"chien/tuer", "Tuer", func(_by: Node3D) -> void: _with_dog(func(c: Companion) -> void: c.die()))
	p.button(&"chien/gamelle", "Remplir la gamelle", func(_by: Node3D) -> void:
		sandbox.stock.put(BOWL_KEY, BOWL_ITEM, to_global(Vector3(3.6, 0.05, -5.0)), true))


## Remplace le chien par un autre, avec un nom et un caractère tirés au hasard comme en partie.
func new_dog() -> void:
	sandbox.dogs.clear()
	sandbox.dogs.spawn_at(to_global(Vector3(0.0, 0.05, -6.5)), global_rotation.y + PI)


## Relation posée au milieu du palier : ni gain ni oubli ne la fait sauter tout de suite.
func set_level(by: Node3D, index: int) -> void:
	_with_dog(func(c: Companion) -> void:
		var levels: Array[BondLevel] = c.def.levels
		var top: bool = index + 1 >= levels.size()
		var at: BondLevel = levels[index]
		var s: BondState = c.mind.bonds.state(sandbox.peer_of(by))
		s.affection = (at.min_affection + (100.0 if top else levels[index + 1].min_affection)) * 0.5
		s.trust = (at.min_trust + (100.0 if top else levels[index + 1].min_trust)) * 0.5
		s.familiarity = (at.min_familiarity + (100.0 if top else levels[index + 1].min_familiarity)) * 0.5
		s.floor = 0.0
		s.trust_floor = 0.0
		s.care = 0.0
		s.repeats.clear()
		c.mind.bonds.tick(0.0, {}))


func make_master(by: Node3D) -> void:
	_with_dog(func(c: Companion) -> void:
		set_level(by, c.def.levels.size() - 1)
		var wait: float = maxf(c.def.bond.master_gain_time, c.def.bond.master_switch_time) + 0.1
		for i: int in 2:
			c.mind.masters.tick(wait, c.mind.bonds, c.mind.available()))


func set_need(need: StringName, value: float) -> void:
	_with_dog(func(c: Companion) -> void: c.mind.needs.add(need, value - c.mind.needs.get_need(need)))


func _heal(c: Companion, by: Node3D) -> void:
	c.revive(sandbox.peer_of(by))
	c.mind.health = c.def.tuning.health
	c.mind.set_limp(0.0)


## Rien à faire sur un chien absent ou mort : on le dit.
func _with_dog(what: Callable) -> void:
	var c: Companion = dog()
	if c == null or c.is_dead():
		sandbox.say("Pas de chien vivant : « Nouveau chien »")
		return
	what.call(c)
