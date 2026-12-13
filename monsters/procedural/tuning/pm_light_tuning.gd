class_name PMLightTuning
extends Resource
## Réglages de lumière des monstres procéduraux (phase 1 du plan : plus de flashs).
## Valeurs dans monsters/procedural/tuning/pm_light_tuning.tres ; aucun nombre magique dans le code.

const PATH: String = "res://monsters/procedural/tuning/pm_light_tuning.tres"

@export_group("Yeux (reflet tapetum)")
## Énergie d'émission propre des yeux, dans le noir (lueur à peine visible).
@export_range(0.0, 1.0) var eye_idle: float = 0.08
## Énergie maximale du reflet quand la lampe éclaire les yeux de face. Gardée sous le seuil HDR du
## bloom (glow_hdr_threshold = 1,0 par défaut) pour ne jamais produire de halo plein écran.
@export_range(0.0, 1.0) var eye_reflect_max: float = 0.85
## Plafond absolu de l'énergie d'émission des yeux (vérifié par test_pm_flashes).
@export_range(0.0, 2.0) var eye_emission_cap: float = 0.95
## Facteur du reflet pour le gène « eye_glow » à 0 (1,0 pour le gène à 1) : garde la variété.
@export_range(0.0, 1.0) var eye_gene_min_factor: float = 0.6
## Part de l'excitation ajoutée à l'exposition (yeux un peu plus vifs en chasse).
@export_range(0.0, 1.0) var eye_excitement_weight: float = 0.25
## Raideur du ressort amorti (rad/s) qui lisse le niveau du reflet ; amortissement critique.
@export_range(0.5, 30.0) var eye_spring: float = 6.0
## Vitesse maximale de variation de l'énergie des yeux (unités d'énergie par seconde).
@export_range(0.1, 20.0) var eye_max_rate: float = 2.4
## Pas de temps maximal d'une intégration du ressort (stabilité si une image est longue).
@export_range(0.005, 0.1) var eye_max_dt: float = 0.034
## Netteté du reflet selon l'alignement regard / normale de l'œil (exposant).
@export_range(0.5, 16.0) var eye_reflect_sharpness: float = 3.0
## Rugosité et spécularité des yeux (avant : 0,08 / 0,9, reflets qui clignotaient).
@export_range(0.0, 1.0) var eye_roughness: float = 0.38
@export_range(0.0, 1.0) var eye_specular: float = 0.45

@export_group("Cône de la lampe")
## Le cône d'exposition est l'angle de la lampe × ce facteur.
@export_range(0.5, 3.0) var cone_scale: float = 1.3
## Fraction du cône (depuis le bord) sur laquelle l'exposition s'éteint en douceur (smoothstep).
@export_range(0.05, 1.0) var cone_soft_edge: float = 0.6
## Part de la portée de la lampe en pleine exposition ; au-delà, extinction douce jusqu'à la portée.
@export_range(0.0, 0.95) var cone_full_range: float = 0.2

@export_group("Peau")
## Rugosité plancher de la peau (anti-scintillement des reflets spéculaires).
@export_range(0.0, 1.0) var skin_roughness_min: float = 0.3
## Anti-aliasing spéculaire géométrique : rugosité ajoutée selon la variation de la normale à l'écran.
@export_range(0.0, 4.0) var skin_specular_aa: float = 1.5
## Liseré (RIM) par type de peau (indice = PMGeneTable.SkinKind) : 0 = pas de liseré.
## Depuis la phase 5, la peau prend le liseré de sa matière (PMSkinPreset.rim) ; ceci reste un repli.
@export var skin_rim: PackedFloat32Array = PackedFloat32Array([0.0, 0.0, 0.0, 0.2, 0.0, 0.15, 0.0, 0.0])
## Plafond de l'émission de la peau (craquelures de cendre, combo Lanterne), par canal.
@export_range(0.0, 2.0) var skin_emission_cap: float = 0.35
## Pulsation lente de cette émission : fréquence (Hz) et profondeur (0 = fixe).
@export_range(0.0, 2.0) var skin_pulse_hz: float = 0.2
@export_range(0.0, 1.0) var skin_pulse_depth: float = 0.35

@export_group("Animation")
## Cadence minimale (images/s) des poses sautées du combo « stop_motion » (Pantin).
@export_range(1.0, 60.0) var stop_motion_min_fps: float = 12.0

@export_group("Test des flashs")
## Variation maximale admise de l'énergie des yeux d'une image à l'autre à 60 images/s.
@export_range(0.001, 1.0) var flash_max_step: float = 0.05

static var _shared: PMLightTuning = null


## Réglages partagés (chargés une fois ; valeurs par défaut si la ressource manque).
static func shared() -> PMLightTuning:
	if _shared == null:
		_shared = load(PATH) as PMLightTuning
		if _shared == null:
			_shared = PMLightTuning.new()
	return _shared


## Liseré pour un type de peau.
func rim_for(skin_type: int) -> float:
	if skin_type < 0 or skin_type >= skin_rim.size():
		return 0.0
	return skin_rim[skin_type]
