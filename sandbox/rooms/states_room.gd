extends SandboxRoom
## Effets, maladies, remèdes, pilules et vaccins, et de quoi tout guérir.

const REMEDY_TAGS: Array[StringName] = [&"pilule", &"meds"]


func id() -> StringName:
	return &"etats"


func title() -> String:
	return "États"


func room_size() -> Vector2:
	var tables: float = remedies().size() * tuning.item_spacing + 1.6
	var panels: float = SandboxPanel.width_for(SurvivalRegistry.EFFECTS.size() + 1) + SandboxPanel.width_for(SurvivalRegistry.DISEASES.size()) + 1.8
	return Vector2(maxf(maxf(tables, 7.0), panels), 7.0)


static func remedies() -> Array[ItemDef]:
	var out: Array[ItemDef] = []
	for d: ItemDef in SurvivalRegistry.ITEMS:
		if REMEDY_TAGS.any(d.has_tag):
			out.append(d)
	return out


func build() -> void:
	table(_table_at(), remedies().size() * tuning.item_spacing + 0.1)


func populate() -> void:
	shelve(remedies(), _table_at(), "remede")
	var effects: SandboxPanel = panel("Effets", SurvivalRegistry.EFFECTS.size() + 1, Wall.LEFT, 2.6)
	for e: StatusEffect in SurvivalRegistry.EFFECTS:
		effects.button(StringName("effet/%s" % e.id), e.name, func(by: Node3D) -> void:
			sandbox.game.stats_of(by).apply_effect(e))
	effects.button(&"etat/guerir", "TOUT GUÉRIR", func(_by: Node3D) -> void:
		sandbox.care.cure_all()
		sandbox.say("Plus aucun effet ni maladie"))
	var diseases: SandboxPanel = panel("Maladies : attraper, puis stade suivant", SurvivalRegistry.DISEASES.size(), Wall.RIGHT, 2.6)
	for d: DiseaseDef in SurvivalRegistry.DISEASES:
		diseases.button(StringName("maladie/%s" % d.id), d.name, func(by: Node3D) -> void: _advance(d, by))


func _table_at() -> Vector3:
	return Vector3(0.0, 0.0, -size.y + 0.5)


## Contamine sans attendre l'incubation, ou passe au stade suivant ; un vaccin protège comme en jeu.
func _advance(d: DiseaseDef, by: Node3D) -> void:
	var carrier: DiseaseCarrier = sandbox.game.food.carrier_of(sandbox.peer_of(by))
	if not carrier.has(d.id):
		if SurvivalFood.is_immune(sandbox.game.stats_of(by), d):
			sandbox.say("%s : immunisé" % d.name)
			return
		carrier.infect(d)
	var passed: float = d.incubation
	for i: int in carrier.stage[d.id] + 1:
		passed += d.stages[i].duration
	carrier.elapsed[d.id] = passed + 0.01
	var next: int = carrier.stage[d.id] + 2
	sandbox.say("%s : %s" % [d.name, "stade %d sur %d" % [next, d.stages.size()] if next <= d.stages.size() else "guérie"])
