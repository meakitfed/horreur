extends TestCase
## Effets empilables (EffectStack) : résolution ADD / MUL / MAX, modes REFRESH / ADD / INDEPENDENT,
## piles max, expiration, rampes de montée et de descente, retrait, profil borné, teinte.


func run(_tree: SceneTree) -> void:
	_test_ops()
	_test_stack_modes()
	_test_time()
	_test_bounds_and_profile()
	_test_examples()


static func _fx(id: StringName, mods: Array, duration: float = 0.0, mode: StatusEffect.StackMode = StatusEffect.StackMode.REFRESH, max_stacks: int = 1) -> StatusEffect:
	var e := StatusEffect.new()
	e.id = id
	e.duration = duration
	e.stack_mode = mode
	e.max_stacks = max_stacks
	for m: Array in mods:
		var sm := StatModifier.new()
		sm.stat = m[0]
		sm.op = m[1]
		sm.value = m[2]
		e.modifiers.append(sm)
	return e


func _test_ops() -> void:
	var s := EffectStack.new()
	s.apply(_fx(&"a", [[Stat.VISION_BLUR, StatModifier.Op.ADD, 0.3], [Stat.MOVE_MUL, StatModifier.Op.MUL, 0.5]]))
	s.apply(_fx(&"b", [[Stat.VISION_BLUR, StatModifier.Op.ADD, 0.2], [Stat.VISION_DARK, StatModifier.Op.MAX, 0.4],
			[Stat.MOVE_MUL, StatModifier.Op.MUL, 0.8]]))
	check(is_equal_approx(s.resolve_stat(Stat.VISION_BLUR), 0.5), "ADD : flou %.3f (0,5 attendu)" % s.resolve_stat(Stat.VISION_BLUR))
	check(is_equal_approx(s.resolve_stat(Stat.MOVE_MUL), 0.4), "MUL : vitesse %.3f (0,4 attendu)" % s.resolve_stat(Stat.MOVE_MUL))
	check(is_equal_approx(s.resolve_stat(Stat.VISION_DARK), 0.4), "MAX : sombre %.3f (0,4 attendu)" % s.resolve_stat(Stat.VISION_DARK))
	# (base + ΣADD) × ΠMUL : sprint_mul 1 + 0,5 puis × 0,5 = 0,75.
	var s2 := EffectStack.new()
	s2.apply(_fx(&"c", [[Stat.SPRINT_MUL, StatModifier.Op.ADD, 0.5]]))
	s2.apply(_fx(&"d", [[Stat.SPRINT_MUL, StatModifier.Op.MUL, 0.5]]))
	check(is_equal_approx(s2.resolve_stat(Stat.SPRINT_MUL), 0.75), "ordre ADD puis MUL : %.3f" % s2.resolve_stat(Stat.SPRINT_MUL))
	# MAX ne baisse jamais une valeur déjà plus haute.
	s2.apply(_fx(&"e", [[Stat.SPRINT_MUL, StatModifier.Op.MAX, 0.5]]))
	check(is_equal_approx(s2.resolve_stat(Stat.SPRINT_MUL), 0.75), "MAX a baissé la valeur")


func _test_stack_modes() -> void:
	var s := EffectStack.new()
	var add: StatusEffect = _fx(&"add", [[Stat.VISION_BLUR, StatModifier.Op.ADD, 0.2], [Stat.MOVE_MUL, StatModifier.Op.MUL, 0.9]], 10.0, StatusEffect.StackMode.ADD, 3)
	for i: int in 5:
		s.apply(add)
	check(s.instances.size() == 1 and s.stacks_of(&"add") == 3, "ADD : %d piles (3 max attendues)" % s.stacks_of(&"add"))
	check(is_equal_approx(s.resolve_stat(Stat.VISION_BLUR), 0.6), "ADD × piles : %.3f" % s.resolve_stat(Stat.VISION_BLUR))
	check(is_equal_approx(s.resolve_stat(Stat.MOVE_MUL), pow(0.9, 3.0)), "MUL ^ piles : %.3f" % s.resolve_stat(Stat.MOVE_MUL))
	var ref: StatusEffect = _fx(&"ref", [[Stat.VISION_DARK, StatModifier.Op.ADD, 0.2]], 10.0)
	s.apply(ref)
	s.tick(6.0)
	s.apply(ref)
	var inst: EffectInstance = s.first(&"ref")
	check(s.count_of(&"ref") == 1 and inst.stacks == 1 and is_equal_approx(inst.remaining, 10.0), "REFRESH : durée non relancée ou pile ajoutée")
	var ind: StatusEffect = _fx(&"ind", [[Stat.VISION_TINT, StatModifier.Op.ADD, 0.1]], 5.0, StatusEffect.StackMode.INDEPENDENT, 2)
	s.apply(ind)
	s.tick(2.0)
	s.apply(ind)
	check(s.count_of(&"ind") == 2, "INDEPENDENT : %d instances (2 attendues)" % s.count_of(&"ind"))
	s.tick(3.5)
	check(s.count_of(&"ind") == 1, "INDEPENDENT : les durées ne sont pas séparées")
	for i: int in 3:
		s.apply(ind)
	check(s.count_of(&"ind") == 2, "INDEPENDENT : %d instances (2 max)" % s.count_of(&"ind"))


func _test_time() -> void:
	var s := EffectStack.new()
	s.apply(_fx(&"court", [[Stat.VISION_BLUR, StatModifier.Op.ADD, 0.5]], 2.0))
	s.tick(1.9)
	check(s.has(&"court"), "expiré trop tôt")
	var gone: Array[EffectInstance] = s.tick(0.2)
	check(not s.has(&"court") and gone.size() == 1, "pas expiré après sa durée")
	check(is_zero_approx(s.resolve_stat(Stat.VISION_BLUR)), "valeur restante après expiration")
	# Rampe de montée.
	var ramp: StatusEffect = _fx(&"rampe", [[Stat.VISION_WOBBLE, StatModifier.Op.ADD, 0.8], [Stat.MOVE_MUL, StatModifier.Op.MUL, 0.5]], 10.0)
	ramp.ramp_in = 2.0
	ramp.ramp_out = 4.0
	s.apply(ramp)
	check(is_zero_approx(s.resolve_stat(Stat.VISION_WOBBLE)), "rampe : effet plein dès l'application")
	s.tick(1.0)
	check(is_equal_approx(s.resolve_stat(Stat.VISION_WOBBLE), 0.4), "rampe de montée : %.3f (0,4 attendu)" % s.resolve_stat(Stat.VISION_WOBBLE))
	check(is_equal_approx(s.resolve_stat(Stat.MOVE_MUL), 0.75), "rampe sur MUL : %.3f (0,75 attendu)" % s.resolve_stat(Stat.MOVE_MUL))
	s.tick(7.0)  # Reste 2 s sur 4 de descente.
	check(is_equal_approx(s.resolve_stat(Stat.VISION_WOBBLE), 0.4), "rampe de descente : %.3f (0,4 attendu)" % s.resolve_stat(Stat.VISION_WOBBLE))
	# Retrait : descente puis disparition ; retrait immédiat.
	var perm: StatusEffect = _fx(&"perm", [[Stat.HEARING_MUFFLE, StatModifier.Op.ADD, 1.0]])
	perm.ramp_out = 2.0
	s.apply(perm)
	s.tick(100.0)
	check(s.has(&"perm"), "effet sans durée expiré")
	s.remove(&"perm")
	s.tick(1.0)
	check(s.has(&"perm") and is_equal_approx(s.resolve_stat(Stat.HEARING_MUFFLE), 0.5), "retrait sans descente progressive")
	s.tick(1.1)
	check(not s.has(&"perm"), "retrait : toujours présent après ramp_out")
	s.apply(perm)
	s.remove(&"perm", true)
	s.tick(0.0)
	check(not s.has(&"perm"), "retrait immédiat inopérant")


func _test_bounds_and_profile() -> void:
	var s := EffectStack.new()
	var red: StatusEffect = _fx(&"rouge", [[Stat.VISION_BLUR, StatModifier.Op.ADD, 5.0], [Stat.MOVE_MUL, StatModifier.Op.MUL, 0.0],
			[Stat.VISION_TINT, StatModifier.Op.ADD, 0.3], [Stat.CAN_SPRINT, StatModifier.Op.MUL, 0.0]])
	red.tint_color = Color(1.0, 0.0, 0.0)
	var blue: StatusEffect = _fx(&"bleu", [[Stat.VISION_TINT, StatModifier.Op.ADD, 0.3]])
	blue.tint_color = Color(0.0, 0.0, 1.0)
	s.apply(red)
	s.apply(blue)
	var p: PerceptionProfile = s.resolve_profile()
	check(is_equal_approx(p.get_value(Stat.VISION_BLUR), 1.0), "flou non borné à 1")
	check(is_equal_approx(p.get_value(Stat.MOVE_MUL), Stat.BOUNDS[Stat.MOVE_MUL].x), "vitesse non bornée au minimum")
	check(not p.can_sprint(), "can_sprint × 0 laisse courir")
	check(p.tint_color.is_equal_approx(Color(0.5, 0.0, 0.5)), "teinte mélangée inattendue : %s" % p.tint_color)
	for stat: StringName in Stat.PROFILE:
		var b: Vector2 = Stat.BOUNDS[stat]
		check(p.get_value(stat) >= b.x and p.get_value(stat) <= b.y, "profil hors bornes : %s" % stat)
	# Aller-retour réseau.
	var back: PerceptionProfile = PerceptionProfile.from_packed(p.to_packed())
	check(back.is_equal_approx_to(p), "profil altéré par to_packed / from_packed")
	check(PerceptionProfile.new().is_vision_neutral() and PerceptionProfile.new().is_hearing_neutral(), "profil vide non neutre")


func _test_examples() -> void:
	var s := EffectStack.new()
	var ivresse: StatusEffect = SurvivalRegistry.effect(&"ivresse")
	s.apply(ivresse)
	s.apply(ivresse)
	s.tick(ivresse.ramp_in + 0.1)
	check(s.stacks_of(&"ivresse") == 2 and is_equal_approx(s.resolve_stat(Stat.VISION_WOBBLE), 0.6), "ivresse × 2 : ondulation %.3f" % s.resolve_stat(Stat.VISION_WOBBLE))
	s.apply(SurvivalRegistry.effect(&"epuisement"))
	s.tick(5.0)
	check(not s.resolve_profile().can_sprint(), "épuisement : la course reste possible")
	s.apply(SurvivalRegistry.effect(&"acouphene"))
	s.tick(1.0)
	check(s.resolve_stat(Stat.HEARING_RING) > 0.5, "acouphène : pas de sifflement")
