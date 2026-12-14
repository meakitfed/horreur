class_name PMMeshTuning
extends Resource
## Réglages du maillage des monstres procéduraux (phase 3) : choix du constructeur (corps soudé
## SDF + Surface Nets, ou repli historique en primitives), grille, soudure, poids de peau,
## occlusion et cibles du banc de performance. Valeurs dans tuning/pm_mesh_tuning.tres.

const PATH := "res://monsters/procedural/tuning/pm_mesh_tuning.tres"

## SDF : corps soudé (PMSdfMesher). LEGACY : pile de primitives (PMMeshBuilder historique),
## à remettre si le banc de performance (tests/test_pm_sdf_mesh.gd) échoue.
enum Builder { SDF, LEGACY }

@export var builder: Builder = Builder.SDF

@export_group("Grille")
## Nombre de triangles visé pour le corps soudé : la taille de cellule en découle (surface estimée).
@export_range(1000, 60000) var target_triangles: int = 9000
## Triangles produits par cellule² de surface (Surface Nets ≈ 3) : sert à estimer la taille de cellule.
@export_range(0.5, 8.0) var triangles_per_cell_area: float = 3.0
## Part de la surface des primitives réellement visible après soudure (chevauchements).
@export_range(0.1, 1.0) var visible_area_ratio: float = 0.7
## Bornes de la taille de cellule (m).
@export_range(0.002, 0.2) var cell_min: float = 0.008
@export_range(0.002, 0.3) var cell_max: float = 0.06
## Plafond de points de grille par axe (la cellule grossit si le corps est trop grand).
@export_range(16, 512) var max_points_axis: int = 200
## Cellules fines par bloc (grille grossière de tri : AABB par bloc, puis bande étroite).
@export_range(2, 16) var block_cells: int = 4
## Marge du tri des blocs : un bloc est raffiné si |d(centre)| < demi-diagonale × marge.
@export_range(1.0, 3.0) var block_margin: float = 1.3
## Cellules de vide autour du corps (le bord de grille reste à l'extérieur).
@export_range(1, 6) var padding_cells: int = 2

@export_group("Soudure")
## Sous-segments Catmull-Rom par segment de tube (cônes-capsules).
@export_range(1, 6) var tube_subdivisions: int = 2
## Rayon de raccord (union douce) = ratio × rayon moyen de la primitive, borné.
@export_range(0.0, 2.0) var blend_ratio: float = 0.55
@export_range(0.0, 0.5) var blend_min: float = 0.012
@export_range(0.0, 0.5) var blend_max: float = 0.1
## Kératine / os (masque < 0,5 : cornes, griffes, dents) : raccord serré.
@export_range(0.0, 2.0) var keratin_blend_ratio: float = 0.15
## Une primitive plus fine que ce nombre de cellules (rayon max × aplatissement) n'entre pas dans
## la SDF : elle est maillée à part (rigide, ancien tube) pour ne pas disparaître.
@export_range(0.0, 4.0) var thin_cells: float = 0.9

@export_group("Peau")
## Étalement de l'influence d'une primitive au-delà de la dominante = ratio × rayon de raccord.
@export_range(0.1, 4.0) var weight_spread_ratio: float = 1.2
## Étalement minimal en cellules (évite les poids en marche d'escalier).
@export_range(0.1, 8.0) var weight_spread_min_cells: float = 1.5
## Humidité locale (CUSTOM0.x) : part des os bouche/mâchoire, puis multipliée par ce facteur.
@export_range(0.0, 2.0) var wet_gain: float = 1.0

@export_group("Occlusion")
## Échantillons le long de la normale et pas (en cellules) ; force de l'assombrissement.
@export_range(0, 8) var ao_samples: int = 4
@export_range(0.25, 6.0) var ao_step_cells: float = 1.5
@export_range(0.0, 2.0) var ao_strength: float = 1.0

@export_group("Banc de performance")
## Cibles : temps de construction du maillage complet et triangles du corps soudé.
## Les 150 / 400 ms du plan étaient estimés sans exécution ; mesuré le 14/12/2026 (GDScript) :
## médiane ≈ 740 ms, max ≈ 1340 ms, sur un fil de travail (fil principal < 1 ms). Seuils relevés
## pour rester un garde-fou contre une régression. Si c'est trop lent en partie : baisser
## target_triangles et ao_samples, ou en dernier recours builder = LEGACY.
@export var bench_seeds: int = 50
@export var bench_median_ms: float = 900.0
@export var bench_max_ms: float = 1800.0
@export var bench_triangles_min: int = 6000
@export var bench_triangles_max: int = 15000

static var _shared: PMMeshTuning = null


## Réglages partagés (chargés une fois ; valeurs par défaut si la ressource manque).
static func shared() -> PMMeshTuning:
	if _shared == null:
		_shared = load(PATH) as PMMeshTuning
		if _shared == null:
			_shared = PMMeshTuning.new()
	return _shared


## Pour les tests et la visionneuse : impose des réglages (null = recharger la ressource).
static func override(t: PMMeshTuning) -> void:
	_shared = t


func use_sdf() -> bool:
	return builder == Builder.SDF
