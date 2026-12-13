class_name PMGaitTuning
extends Resource
## Réglages de locomotion des monstres procéduraux (phase 6 du plan : animation propre).
## Valeurs dans monsters/procedural/tuning/pm_gait_tuning.tres ; aucun nombre magique dans le code.
## Lus par PMGait (pas), PMAnimator (corps, couche de vie), PMPoseLimbs, PMPoseHeads, PMPoseChains
## et ProcMonster (vitesse bornée, accélération lissée).

const PATH: String = "res://monsters/procedural/tuning/pm_gait_tuning.tres"

@export_group("Cycle de pas")
## Part du cycle où un pied est posé (facteur de service), marche lente et course.
@export_range(0.2, 0.95) var duty_walk: float = 0.62
@export_range(0.2, 0.95) var duty_run: float = 0.4
## Facteur de service des motifs onde (mille-pattes, rampe), saut et galop.
@export_range(0.2, 0.95) var duty_wave: float = 0.72
@export_range(0.2, 0.95) var duty_hop: float = 0.45
@export_range(0.2, 0.95) var duty_gallop: float = 0.42
## Foulée de base = portée de la jambe × stride_reach, bornée.
@export_range(0.1, 2.0) var stride_reach: float = 0.55
@export_range(0.02, 1.0) var stride_min: float = 0.12
@export_range(0.2, 3.0) var stride_max: float = 1.4
## Allongement de la foulée en course (× foulée de base).
@export_range(1.0, 3.0) var stride_run_mult: float = 1.7
## Cadence (cycles/s, foulée de base) à laquelle on considère la démarche « en course ».
@export_range(0.5, 6.0) var run_cadence: float = 2.6
## Bornes du multiplicateur de foulée tiré de la vitesse d'animation (frénésie, cire...).
@export_range(0.3, 1.0) var stride_scale_min: float = 0.8
@export_range(1.0, 2.0) var stride_scale_max: float = 1.25
## Durée minimale et maximale d'un pas (s). v_max = foulée × (1 − service) / durée mini.
@export_range(0.04, 0.5) var min_step_time: float = 0.1
@export_range(0.2, 2.0) var max_step_time: float = 0.7
## Marge sous v_max appliquée à la vitesse du corps.
@export_range(0.5, 1.0) var speed_margin: float = 0.95

@export_group("Motifs")
## Galop : avance de la jambe droite sur la gauche (part du cycle).
@export_range(0.0, 0.5) var gallop_lead: float = 0.1
## Onde : décalage de phase total d'un bout à l'autre d'un côté (part du cycle).
@export_range(0.1, 1.0) var wave_span: float = 0.8
## Traîne : le membre traîné met plus longtemps à revenir.
@export_range(1.0, 3.0) var drag_slow: float = 1.8
## Titube : variation aléatoire (±) de la durée du pas et décalage latéral (× foulée).
@export_range(0.0, 0.8) var stagger_time_jitter: float = 0.35
@export_range(0.0, 0.5) var stagger_side_jitter: float = 0.15

@export_group("Déclenchement des pas")
## Un pas prévu par le cycle est sauté si l'appui est déjà à moins de min_step_frac × foulée.
@export_range(0.0, 0.5) var min_step_frac: float = 0.08
## À l'arrêt : un appui à plus de settle_frac × foulée relance le cycle à settle_cadence.
@export_range(0.02, 1.0) var settle_frac: float = 0.18
@export_range(0.2, 5.0) var settle_cadence: float = 1.8
## Secours : appui à plus de emergency_frac × foulée de sa place → pas rapide planifié.
@export_range(0.3, 3.0) var emergency_frac: float = 1.0
## Corps téléporté (apparition, réseau) : au-delà de reset_strides foulées, appuis replacés.
@export_range(2.0, 30.0) var reset_strides: float = 8.0
## Vitesse de recalage de la cible d'un pas en cours (1/s).
@export_range(1.0, 40.0) var retarget_rate: float = 12.0
## Distance de sonde pour la normale du sol sous un appui (m).
@export_range(0.02, 0.5) var normal_probe: float = 0.15

@export_group("Levée du pied")
## Hauteur de levée (× foulée) : marche, saut ; multiplicateur au galop.
@export_range(0.0, 1.0) var step_height: float = 0.3
@export_range(0.0, 1.5) var hop_height: float = 0.6
@export_range(1.0, 2.0) var gallop_height_mult: float = 1.4
## Pantin : le pied claque (progression × puppet_snap) puis attend, au sol.
@export_range(1.0, 4.0) var puppet_snap: float = 1.6
## Inclinaison maximale du pied pour suivre la normale du sol (rad).
@export_range(0.0, 1.2) var foot_tilt_max: float = 0.5

@export_group("Corps")
## Bassin abaissé quand la jambe la plus tendue dépasse cette part de sa portée.
@export_range(0.7, 1.0) var leg_reach_limit: float = 0.95
## Abaissement maximal du bassin (× hauteur de hanche) et vitesse de remontée (1/s).
@export_range(0.0, 0.8) var max_drop_hip: float = 0.35
@export_range(0.5, 20.0) var drop_recover: float = 4.0
## Part de la hauteur / pente des appuis réels reprise par le bassin, bornée (rad).
@export_range(0.0, 1.0) var support_follow: float = 0.8
@export_range(0.0, 1.0) var support_tilt_follow: float = 0.7
@export_range(0.0, 1.2) var support_tilt_max: float = 0.45
## Raideur (rad/s) du ressort qui lisse hauteur et pente des appuis.
@export_range(1.0, 40.0) var support_omega: float = 10.0
## Rebond aux posés de pieds : impulsion vers le bas (m/s × poids × échelle), raideur.
@export_range(0.0, 3.0) var bob_impulse: float = 0.5
@export_range(2.0, 40.0) var bob_omega: float = 14.0
## Bond du corps au saut (× levée moyenne).
@export_range(0.0, 1.5) var hop_body: float = 0.7
## Inclinaison tirée des pieds levés : tangage (avant / arrière), roulis (gauche / droite).
@export_range(0.0, 2.0) var gait_pitch: float = 0.35
@export_range(0.0, 2.0) var gait_roll: float = 0.25
## Titube : multiplicateur du roulis venant des pieds levés.
@export_range(1.0, 6.0) var stagger_roll: float = 2.5

@export_group("Vitesse du corps")
## Gain de l'accélération voulue ((cible − vitesse) × gain), plafond calme / en plus excité (m/s²).
@export_range(0.5, 20.0) var accel_gain: float = 4.0
@export_range(0.5, 30.0) var accel_base: float = 5.0
@export_range(0.0, 30.0) var accel_excited: float = 7.0
## Lissage de l'accélération (1/s). 4 × accel_gain = amortissement critique (pas de recul à l'arrêt).
@export_range(1.0, 60.0) var accel_response: float = 16.0

@export_group("Ressorts (suivent avec retard)")
## Regard : raideur calme / enragé (rad/s).
@export_range(1.0, 40.0) var head_omega: float = 7.0
@export_range(1.0, 60.0) var head_omega_excited: float = 16.0
## Queue, tentacules : raideur à la base et au bout de la chaîne.
@export_range(1.0, 40.0) var chain_omega_base: float = 9.0
@export_range(0.5, 40.0) var chain_omega_tip: float = 3.5
## Queue au repos : part de l'ondulation gardée (1 = toute, en mouvement).
@export_range(0.0, 1.0) var tail_idle_wave: float = 0.35
## Mâchoire.
@export_range(1.0, 60.0) var jaw_omega: float = 18.0
## Tics hors pantin : part gardée (lissée en coup d'œil).
@export_range(0.0, 1.0) var tic_scale: float = 0.4

@export_group("Couche de vie au repos")
## Respiration : amplitude verticale du corps (m × échelle).
@export_range(0.0, 0.1) var breath_amp: float = 0.01
## Micro-mouvements : amplitude (rad), fréquence, gain apporté par le gène de tremblement.
@export_range(0.0, 0.2) var life_amp: float = 0.025
@export_range(0.05, 2.0) var life_freq: float = 0.35
@export_range(0.0, 4.0) var life_tremor_gain: float = 1.5
## Part de la couche de vie dans le roulis du corps, la tête et les bras.
@export_range(0.0, 2.0) var life_roll: float = 0.6
@export_range(0.0, 6.0) var life_head: float = 2.0
@export_range(0.0, 2.0) var life_arm: float = 1.0

@export_group("Archétype (PMArchetype.gait_tuning)")
## Clés lues dans PMArchetype.gait_tuning (absente = 0) : stride (× foulée, 0 = 1), scuttle (pas plus
## vifs), stillness (calme la couche de vie, 1 = immobile), weight (rebond plus lourd, démarrage plus
## lent), lean (penché vers l'avant), sway (roulis × (1 + sway)), crouch (bassin plus bas), lunge,
## wave, bounce (× (1 + valeur × arch_boost)), stop_motion (pantin), jerk_bias (pas brusques 0..1).
## Clé non lue pour l'instant : roll.
@export_range(0.0, 0.9) var arch_scuttle: float = 0.4
@export_range(0.0, 1.0) var arch_lean: float = 0.3
@export_range(0.0, 0.5) var arch_crouch: float = 0.15
@export_range(0.0, 3.0) var arch_weight_bob: float = 1.0
@export_range(0.0, 0.9) var arch_weight_accel: float = 0.4
@export_range(0.0, 2.0) var arch_boost: float = 0.5

static var _shared: PMGaitTuning = null


## Réglages partagés (chargés une fois ; valeurs par défaut si la ressource manque).
static func shared() -> PMGaitTuning:
	if _shared == null:
		_shared = load(PATH) as PMGaitTuning
		if _shared == null:
			_shared = PMGaitTuning.new()
	return _shared


## Valeur d'un réglage de démarche de l'archétype du monstre (0 sans archétype ni clé).
static func arch_value(p: PMPhenotype, key: StringName) -> float:
	if p == null or p.archetype == null:
		return 0.0
	return float(p.archetype.gait_tuning.get(key, 0.0))
