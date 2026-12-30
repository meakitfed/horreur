class_name OrderSimilarity
extends RefCounted
## Dernier recours quand aucun motif ne répond : l'exemple le plus proche, au son (« deux bouts » = « debout »,
## « fais le m ») ou par les mots communs, pondérés par leur rareté.

## Quelqu'un raconte ou questionne : la ressemblance ne vaut rien.
const TELLING := "^(?:@+ )*(?:on|il|elle|ils|elles|nous|vous|y|qui|que|qu|quel|quelle|pourquoi|comment|combien|quand|ou|si|est ce)(?: |$)"
## Bon pour une parole tendre ou fâchée, pas pour un ordre.
const NOT_ORDERING := "^(?:@+ )*(?:je|j|ca|c|le|les|un|une|t as|tu as|t es|tu es|faut)(?: |$)"


class Match:
	var def: OrderDef
	var score: float = 0.0


## Intention la plus ressemblante, null si aucune ne se détache.
static func find(clause: SpeechClauses.Clause, named: bool, index: OrderIndex, tuning: OrderTuning) -> Match:
	var bare: String = index.strip(OrderGrammar.regex(" *@[@ ]*").sub(clause.masked, " ", true).strip_edges())
	# « iens Rex iens » : le nom ôté, la répétition apparaît.
	bare = OrderGrammar.regex("(?<!\\w)(\\w+(?: \\w+)?)(?: \\1(?!\\w))+").sub(bare, "$1", true)
	var sound: String = FrenchSound.of(bare)
	var sound_min: float = tuning.sound_min if named else (tuning.sound_min_unnamed if clause.garbled else tuning.sound_min_plain)
	if not named and OrderGrammar.is_plural(clause.masked):
		return null
	if sound.length() < (2 if named else tuning.sound_length_unnamed):
		return null
	var negative: bool = OrderIndex.is_negative(bare)
	if OrderGrammar.regex(TELLING).search(clause.masked) != null:
		return null
	var telling: bool = OrderGrammar.regex(NOT_ORDERING).search(clause.masked) != null
	var stems: PackedStringArray = OrderIndex.stems(bare)
	var weight: float = index.weigh(stems)
	var best: Dictionary[OrderDef, float] = {}
	var size: float = sound.length()
	for ph: OrderIndex.Phrase in index.phrases:
		if (telling and ph.def.is_order()) or ph.negative != negative or (ph.needs_call and not named and not ph.def.is_order()):
			continue
		var score: float = 0.0
		if sound.length() - ph.sound.length() <= 2:
			var limit: float = size * (1.0 - sound_min)
			score = 1.0 - FrenchSound.distance(sound, ph.sound, tuning.cut_cost, limit) / size
			if score < sound_min:
				score = 0.0
		if named and score < 1.0:
			score = maxf(score, _by_words(stems, weight, ph, index, tuning.words_min))
		if score > best.get(ph.def, 0.0):
			best[ph.def] = score
	var top := Match.new()
	var second: float = 0.0
	for def: OrderDef in best:
		if best[def] > top.score:
			second = top.score
			top.score = best[def]
			top.def = def
		else:
			second = maxf(second, best[def])
	return top if top.def != null and top.score - second >= tuning.margin else null


## Part des mots communs, en poids ; ramenée sur la même échelle que le son.
static func _by_words(stems: PackedStringArray, weight: float, ph: OrderIndex.Phrase, index: OrderIndex, least: float) -> float:
	var common: float = 0.0
	for s: String in ph.stems:
		if stems.has(s):
			common += index.rarity[s]
	if common <= 0.0:
		return 0.0
	var score: float = 2.0 * common / (weight + ph.weight)
	return score if score >= least else 0.0
