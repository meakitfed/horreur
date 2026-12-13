class_name PMEyeTuning
extends Resource
## Aspect des yeux des monstres procéduraux (phase 5) : sclère, iris, pupille ronde ou fendue,
## cornée humide. Le reflet (tapetum) et ses plafonds restent dans PMLightTuning (phase 1).
## Valeurs dans monsters/procedural/tuning/pm_eye_tuning.tres.

const PATH: String = "res://monsters/procedural/tuning/pm_eye_tuning.tres"

@export_group("Sclère et iris")
## Couleur du blanc de l'œil (linéaire) et part de veinules rouges.
@export var sclera_color: Color = Color(0.55, 0.5, 0.4)
@export_range(0.0, 1.0) var sclera_veins: float = 0.5
## Rayon de l'iris (sinus de l'angle depuis l'axe du regard).
@export_range(0.1, 0.95) var iris_radius: float = 0.62
## Assombrissement de l'anneau au bord de l'iris et contraste des fibres.
@export_range(0.0, 1.0) var iris_ring: float = 0.6
@export_range(0.0, 1.0) var iris_fibers: float = 0.5

@export_group("Pupille")
## Probabilité (déterministe par la graine) d'une pupille fendue plutôt que ronde.
@export_range(0.0, 1.0) var slit_chance: float = 0.45
## Rayon de la pupille ronde contractée, et demi-axes de la fente (largeur, hauteur).
@export_range(0.02, 0.6) var round_radius: float = 0.2
@export_range(0.01, 0.3) var slit_width: float = 0.05
@export_range(0.1, 0.9) var slit_height: float = 0.5
## Dilatation maximale dans le noir (facteur sur la largeur ; la lampe la contracte).
@export_range(1.0, 4.0) var dilate_max: float = 2.4
## Contraction par le reflet lissé de PMEyeGlow (0 = pupille fixe).
@export_range(0.0, 1.0) var constrict_by_light: float = 0.8

@export_group("Reflet tapetum (répartition)")
## Part du reflet émise par la pupille, l'iris et la sclère (la lumière revient par la pupille).
@export_range(0.0, 1.0) var glow_pupil: float = 1.0
@export_range(0.0, 1.0) var glow_iris: float = 0.35
@export_range(0.0, 1.0) var glow_sclera: float = 0.05

@export_group("Cornée")
## Vernis humide (clearcoat) et sa rugosité plancher (anti-scintillement).
@export_range(0.0, 1.0) var cornea_clearcoat: float = 0.6
@export_range(0.0, 1.0) var cornea_roughness: float = 0.3

static var _shared: PMEyeTuning = null


## Réglages partagés (chargés une fois ; valeurs par défaut si la ressource manque).
static func shared() -> PMEyeTuning:
	if _shared == null:
		_shared = load(PATH) as PMEyeTuning
		if _shared == null:
			_shared = PMEyeTuning.new()
	return _shared


## Pupille fendue pour cette graine ? Flux aléatoire à part : ne dépend pas de l'ordre des gènes.
func is_slit(seed_id: int) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("pm_eye_pupil:%d" % seed_id)
	return rng.randf() < slit_chance
