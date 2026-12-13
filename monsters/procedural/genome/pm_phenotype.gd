class_name PMPhenotype
extends RefCounted
## Monstre « exprimé » : valeurs utiles (mètres, comptes, couleurs, choix) tirées du génome par
## PMPhenotypeBuilder, après contraintes de cohérence, combos, nom et rareté.
## Lu par le planificateur de corps, l'animateur, la voix et le cerveau ; jamais modifié ensuite.

const RARITY_NAMES: PackedStringArray = ["Commun", "Peu commun", "Rare", "Aberrant", "Abomination"]
const RARITY_COLORS: Array[Color] = [Color(0.75, 0.75, 0.72), Color(0.45, 0.8, 0.45),
		Color(0.4, 0.6, 1.0), Color(0.75, 0.4, 0.95), Color(1.0, 0.3, 0.25)]

var genome: PMGenome
## Archétype du génome (null : génome libre, ancien comportement).
var archetype: PMArchetype

# Forme
var plan: int = 0
var scale: float = 1.0
var girth: float = 0.2            ## rayon du tronc (m)
var fat: float = 0.0              ## 0 = décharné, 1 = obèse (bedaine)
var spine_len: float = 1.0        ## m
var spine_segs: int = 4
var hunch: float = 0.3            ## 0..1
var asym: float = 0.0             ## 0..1
var tail_len: float = 0.0         ## m (0 = pas de queue)

# Membres
var leg_pairs: int = 1
var leg_len: float = 1.0          ## hanche -> cheville (m)
var leg_thick: float = 0.06       ## rayon de cuisse (m)
var knee_inverted: bool = false
var arm_pairs: int = 1
var arm_len: float = 0.8          ## épaule -> poignet (m)
var extra_limb: bool = false
var missing_limb: bool = false
var claws: float = 0.3            ## longueur relative des griffes

# Tête
var head_count: int = 1
var neck_len: float = 0.2
var head_size: float = 0.25       ## longueur du crâne (m)
var head_shape: int = 0
var jaw: float = 0.5              ## taille / ouverture max de la mâchoire
var eye_count: int = 2
var eye_size: float = 0.025       ## rayon (m)
var eye_place: int = 0
var eye_color: Color = Color.WHITE
var eye_glow: float = 0.6
var body_mouths: int = 0
var horns: int = 0
var spikes: float = 0.0
var growths: int = 0
var tentacles: int = 0

# Peau
var skin_type: int = 0
var skin_color: Color = Color(0.7, 0.68, 0.64)
var skin_dark: Color = Color(0.3, 0.28, 0.27)
var veins: float = 0.0
var spots: float = 0.0
var wetness: float = 0.2
var translucency: float = 0.0
var blood: float = 0.0
var rags: bool = false

# Mouvement
var speed: float = 1.2            ## marche (m/s)
var jerk: float = 0.0
var gait: int = 0
var tremor: float = 0.0
var tic_rate: float = 0.1         ## tics par seconde
var idle_style: int = 0
var sway: float = 0.2

# Voix
var pitch_hz: float = 110.0
var rasp: float = 0.3
var vowel: int = 0
var breath_rate: float = 0.4      ## respirations par seconde
var click: float = 0.3
var whisper: float = 0.2
var voice_chaos: float = 0.2

# Esprit
var curiosity: float = 0.5
var aggression: float = 0.5
var timidity: float = 0.5
var light_response: int = 0
var sociability: float = 0.5
var noise_attraction: float = 0.5
var mimicry: float = 0.0
var territorial: float = 0.3

# Dérivé
var name: String = ""
var title: String = ""
var rarity: int = 0
var rarity_score: float = 0.0
## Traits lisibles (« 6 yeux dispersés », « genoux inversés »...).
var traits: PackedStringArray = []
## Combos actifs : identifiants et titres affichés.
var combos: Array[StringName] = []
var combo_titles: PackedStringArray = []
## Effets des combos, lus par l'animation, la voix et le comportement (clé -> valeur).
var effects: Dictionary = {}
## Budget de détails (PMDetails) : détail signature et liste des détails gardés (signature en tête).
var signature_detail: StringName = &""
var details: Array[StringName] = []


func fx(key: StringName, default_value: float = 0.0) -> float:
	return float(effects.get(key, default_value))


func has_fx(key: StringName) -> bool:
	return effects.has(key)


func has_legs() -> bool:
	return leg_pairs > 0


## Taille approximative (m) : sert aux relations (gros / petit) et à la voix.
func body_size() -> float:
	return scale * (1.0 + girth * 2.0)


func rarity_name() -> String:
	return RARITY_NAMES[rarity]


func plan_name() -> String:
	return PMGeneTable.PLAN_NAMES[plan]


func archetype_name() -> String:
	return archetype.display_name if archetype != null else "sans archétype"
