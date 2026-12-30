extends TestCase
## Règles pures des interactions avec le chien (SPEC INT-1, INT-5, PRE-2) : action choisie et texte de l'invite
## selon la situation et l'objet en main ; fréquence des nouveaux objets dans le butin.

const DEF := "res://companions/dog/dog.tres"


func run(_tree: SceneTree) -> void:
	_check_rules()
	_check_loot()


func _check_rules() -> void:
	var def: CompanionDef = load(DEF)
	var friend: BondLevel = def.levels[def.level_index(&"ami")]
	var stranger: BondLevel = def.levels[def.level_index(&"inconnu")]
	var can := ItemStack.new(&"conserve", 3)
	var bandage := ItemStack.new(&"bandage")
	var knife := ItemStack.new(&"couteau")
	_rule(_sit(friend), null, CareRules.PET, "Caresser Rex · affectueux")
	_rule(_sit(friend), knife, CareRules.PET, "Caresser Rex · affectueux")
	_rule(_sit(stranger), null, CareRules.PET, "Caresser Rex · méfiant")
	_rule(_sit(def.levels[0]), null, CareRules.PET, "Caresser Rex · hostile")
	_rule(_sit(null), null, CareRules.PET, "Caresser Rex · méfiant")
	_rule(_sit(friend, CareSituation.Flag.HUNGRY), can, CareRules.FEED, "Donner Conserve à Rex · affamé")
	_rule(_sit(stranger), can, CareRules.PLACE, "Poser Conserve devant Rex · méfiant")
	_rule(_sit(friend), ItemStack.new(&"viande_crue", 2, {"cooked": true}), CareRules.FEED, "Donner Viande cuite à Rex · affectueux")
	_rule(_sit(friend), ItemStack.new(&"pilule_rouge"), CareRules.PET, "Caresser Rex · affectueux")
	_rule(_sit(friend, CareSituation.Flag.AFRAID), null, CareRules.CALM, "Calmer Rex · apeuré")
	_rule(_sit(friend, CareSituation.Flag.HURT), bandage, CareRules.HEAL, "Soigner Rex · blessé")
	_rule(_sit(friend), bandage, CareRules.PET, "Caresser Rex · affectueux")
	_rule(_sit(stranger, CareSituation.Flag.DOWNED), bandage, CareRules.HEAL, "Soigner Rex · mourant")
	_rule(_sit(friend, CareSituation.Flag.DOWNED), can, CareRules.CALM, "Calmer Rex · il faut un bandage")
	_rule(_sit(friend, CareSituation.Flag.DEAD), bandage, CareRules.FAREWELL, "Dire adieu à Rex")
	var s: CareSituation = _sit(friend)
	s.on_back = true
	_rule(s, null, CareRules.BELLY, "Gratter le ventre de Rex · affectueux")
	s.carrying = &"ball"
	_rule(s, can, CareRules.BALL, "Prendre la balle · affectueux")


func _sit(level: BondLevel, flags: int = 0) -> CareSituation:
	var s := CareSituation.new()
	s.name = "Rex"
	s.level = level
	s.flags = flags
	return s


func _rule(s: CareSituation, held: ItemStack, action: StringName, text: String) -> void:
	var got: StringName = CareRules.choose(s, held)
	check(got == action, "INT-1 : %s au lieu de %s (%s)" % [got, action, text])
	check(CareRules.prompt(got, s, held) == text, "invite « %s » au lieu de « %s »" % [CareRules.prompt(got, s, held), text])


## INT-5 : tirage des vraies tables ; le bandage reste rare, mais existe.
func _check_loot() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var share: Dictionary[StringName, float] = {}
	for room: HousePlan.RoomType in [HousePlan.RoomType.KITCHEN, HousePlan.RoomType.BEDROOM, HousePlan.RoomType.STORAGE]:
		var table: LootTable = SurvivalRegistry.loot_table_for(room, LootSpot.FURNITURE)
		for i: int in 3000:
			var got: ItemStack = table.roll(rng)
			if got != null:
				var key := StringName("%s_%d" % [got.id, room])
				share[key] = share.get(key, 0.0) + 1.0 / 3000.0
	check(share.get(&"croquettes_3", 0.0) > 0.1, "INT-5 : croquettes trop rares en cuisine")
	check(share.get(&"balle_4", 0.0) > 0.015 and not share.has(&"balle_3"), "INT-5 : balle dans les chambres et salons")
	check(share.get(&"bandage_6", 0.0) > 0.008 and share.get(&"bandage_6", 0.0) < 0.05, "INT-5 : bandage rare")
