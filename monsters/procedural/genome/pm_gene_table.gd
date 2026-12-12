class_name PMGeneTable
extends RefCounted
## Liste ordonnée des gènes (flottants 0..1) et des choix qu'ils encodent.
## Ajouter un gène = 1 ligne dans GENES (à la fin pour garder les anciennes graines intactes),
## puis le lire dans PMPhenotypeBuilder.

enum Family { FORME, MEMBRES, TETE, PEAU, MOUVEMENT, VOIX, ESPRIT }

const FAMILY_NAMES: PackedStringArray = ["Forme", "Membres", "Tête", "Peau", "Mouvement", "Voix", "Esprit"]

## [nom, famille]
const GENES: Array = [
	[&"plan", Family.FORME], [&"scale", Family.FORME], [&"girth", Family.FORME],
	[&"spine_len", Family.FORME], [&"spine_segs", Family.FORME], [&"hunch", Family.FORME],
	[&"asym", Family.FORME], [&"tail", Family.FORME],
	[&"leg_len", Family.MEMBRES], [&"leg_thick", Family.MEMBRES], [&"knee_invert", Family.MEMBRES],
	[&"arm_pairs", Family.MEMBRES], [&"arm_len", Family.MEMBRES], [&"extra_limb", Family.MEMBRES],
	[&"missing_limb", Family.MEMBRES], [&"claws", Family.MEMBRES],
	[&"head_count", Family.TETE], [&"neck_len", Family.TETE], [&"head_size", Family.TETE],
	[&"head_shape", Family.TETE], [&"jaw", Family.TETE], [&"eye_count", Family.TETE],
	[&"eye_size", Family.TETE], [&"eye_place", Family.TETE], [&"eye_hue", Family.TETE],
	[&"eye_glow", Family.TETE], [&"body_mouths", Family.TETE], [&"horns", Family.TETE],
	[&"spikes", Family.TETE], [&"growths", Family.TETE], [&"tentacles", Family.TETE],
	[&"skin_type", Family.PEAU], [&"skin_hue", Family.PEAU], [&"veins", Family.PEAU],
	[&"spots", Family.PEAU], [&"wetness", Family.PEAU], [&"translucency", Family.PEAU],
	[&"blood", Family.PEAU], [&"rags", Family.PEAU],
	[&"speed", Family.MOUVEMENT], [&"jerk", Family.MOUVEMENT], [&"gait", Family.MOUVEMENT],
	[&"tremor", Family.MOUVEMENT], [&"tic_rate", Family.MOUVEMENT], [&"idle_style", Family.MOUVEMENT],
	[&"sway", Family.MOUVEMENT],
	[&"pitch", Family.VOIX], [&"rasp", Family.VOIX], [&"formant", Family.VOIX],
	[&"breath_rate", Family.VOIX], [&"click", Family.VOIX], [&"whisper", Family.VOIX],
	[&"voice_chaos", Family.VOIX],
	[&"curiosity", Family.ESPRIT], [&"aggression", Family.ESPRIT], [&"timidity", Family.ESPRIT],
	[&"light_response", Family.ESPRIT], [&"sociability", Family.ESPRIT],
	[&"noise_attraction", Family.ESPRIT], [&"mimicry", Family.ESPRIT], [&"territorial", Family.ESPRIT],
]

# --------------------------------------------------------------------------- choix encodés

enum Plan { BIPED, QUADRUPED, HEXAPOD, ARACHNID, CRAWLER, SERPENT, CENTIPEDE, FLOATER, COLONY, TRIPOD }
const PLAN_NAMES: PackedStringArray = ["bipède", "quadrupède", "hexapode", "arachnide", "rampant à bras",
		"serpent", "mille-pattes", "flottant", "colonie", "tripode"]
## Poids d'apparition des plans (mêmes indices que Plan).
const PLAN_WEIGHTS: PackedFloat32Array = [1.4, 1.3, 0.8, 0.9, 0.8, 0.7, 0.6, 0.6, 0.45, 0.45]

enum SkinKind { PALE, RAW, BARK, MOLD, PLASTIC, WAX, ASH, DROWNED }
const SKIN_NAMES: PackedStringArray = ["peau pâle", "chair à vif", "écorce", "moisissure", "plastique",
		"cire", "cendre", "noyé"]

enum Gait { WALK, DRAG, HOP, GLIDE, CRAWL, WRITHE, STAGGER, GALLOP }
const GAIT_NAMES: PackedStringArray = ["marche", "traîne", "sautille", "glisse", "rampe", "se tord",
		"titube", "galope"]

enum Idle { SCRATCH, SWAY, CEILING, TILT, CHEW, COUNT, SNIFF }
const IDLE_NAMES: PackedStringArray = ["se gratte", "se balance", "fixe le plafond", "penche la tête",
		"mâchonne", "compte ses doigts", "renifle le sol"]

enum Light { INDIFFERENT, FLEE, FREEZE, MOTH, ENRAGED, HIDE }
const LIGHT_NAMES: PackedStringArray = ["indifférent à la lumière", "fuit la lumière",
		"se fige dans la lumière", "attiré par la lumière", "enragé par la lumière", "se cache de la lumière"]

enum Eyes { NORMAL, CLUSTER, SCATTERED, STALKS, BODY }
const EYE_NAMES: PackedStringArray = ["yeux de face", "yeux en grappe", "yeux dispersés",
		"yeux pédonculés", "yeux sur le corps"]

enum HeadShape { ROUND, LONG, FLAT, BULB, SPLIT }
const HEAD_NAMES: PackedStringArray = ["crâne rond", "museau long", "tête plate", "crâne bulbeux",
		"tête fendue"]

const VOWELS: PackedStringArray = ["a", "o", "u", "i", "e"]

static var _index: Dictionary = {}


static func count() -> int:
	return GENES.size()


static func index_of(gene: StringName) -> int:
	if _index.is_empty():
		for i: int in GENES.size():
			_index[GENES[i][0]] = i
	return int(_index.get(gene, -1))


static func gene_name(i: int) -> StringName:
	return GENES[i][0]


static func family_of(i: int) -> int:
	return int(GENES[i][1])
