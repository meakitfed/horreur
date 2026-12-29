class_name CareRules
extends RefCounted
## Règles des interactions, sans état : quelle action selon la situation et l'objet en main, quelle
## invite, quel mot pour l'humeur. Même calcul chez le joueur (invite) et chez l'hôte (vérification).

const PET := &"pet"
const BELLY := &"belly"
const FEED := &"feed"
## Trop méfiant pour manger dans la main : on pose l'aliment devant lui.
const PLACE := &"place"
const HEAL := &"heal"
const BALL := &"ball"
const CALM := &"calm"
const FAREWELL := &"farewell"

const BALL_CARRIED := &"ball"
const BANDAGE_TAG := &"bandage"

const PROMPTS: Dictionary[StringName, String] = {
	PET: "Caresser %s",
	BELLY: "Gratter le ventre de %s",
	FEED: "Donner %s à %s",
	PLACE: "Poser %s devant %s",
	HEAL: "Soigner %s",
	BALL: "Prendre la balle",
	CALM: "Calmer %s",
	FAREWELL: "Dire adieu à %s",
}
const NEEDS_BANDAGE := "il faut un bandage"


## Action de la touche E : la plus pressante d'abord.
static func choose(s: CareSituation, held: ItemStack) -> StringName:
	if s.has(CareSituation.Flag.DEAD):
		return FAREWELL
	if s.has(CareSituation.Flag.DOWNED):
		return HEAL if is_bandage(held) else CALM
	if s.carrying == BALL_CARRIED and s.trusts():
		return BALL
	if s.has(CareSituation.Flag.HURT) and s.trusts() and is_bandage(held):
		return HEAL
	if CompanionFoodComponent.value_of(held) > 0.0:
		return FEED if s.trusts() else PLACE
	if s.on_back and s.trusts():
		return BELLY
	if s.has(CareSituation.Flag.AFRAID) and s.trusts():
		return CALM
	return PET


## Gestes qu'on répète en gardant E enfoncé.
static func repeats(action: StringName) -> bool:
	return action in [PET, BELLY, CALM]


static func is_bandage(held: ItemStack) -> bool:
	var d: ItemDef = held.def() if held != null else null
	return d != null and d.has_tag(BANDAGE_TAG)


static func prompt(action: StringName, s: CareSituation, held: ItemStack) -> String:
	var text: String = PROMPTS[action]
	match action:
		BALL:
			pass
		FEED, PLACE:
			text = text % [ItemStack.new(held.id, 1, held.state).label() if held != null else "", s.name]
		_:
			text = text % s.name
	var note: String = mood(s)
	if action == CALM and s.has(CareSituation.Flag.DOWNED):
		note = NEEDS_BANDAGE
	return text if note.is_empty() else "%s · %s" % [text, note]


## Son humeur envers ce joueur, en un mot (vide : mort).
static func mood(s: CareSituation) -> String:
	if s.has(CareSituation.Flag.DEAD):
		return ""
	if s.has(CareSituation.Flag.DOWNED):
		return "mourant"
	if s.has(CareSituation.Flag.AFRAID):
		return "apeuré"
	if s.has(CareSituation.Flag.HURT):
		return "blessé"
	if not s.trusts():
		return "hostile" if s.level != null and s.level.min_affection <= -100.0 else "méfiant"
	if s.has(CareSituation.Flag.HUNGRY):
		return "affamé"
	if s.has(CareSituation.Flag.TIRED):
		return "fatigué"
	return "affectueux" if s.level.protects else "calme"
