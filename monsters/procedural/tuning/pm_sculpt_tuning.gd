class_name PMSculptTuning
extends Resource
## Réglages du sculpt du corps soudé (phase 4, body/pm_sculpt.gd) : tailles des opérations, budget
## d'éléments SDF ajoutés (coût du maillage) et bruit de déplacement. L'intensité de chaque
## opération (0..1) vient de PMArchetype.sculpt ; à défaut, de `defaults` ci-dessous.
## Valeurs dans tuning/pm_sculpt_tuning.tres.

const PATH := "res://monsters/procedural/tuning/pm_sculpt_tuning.tres"

## Intensités par défaut (archétype absent ou clé manquante). Clés : orbits, brow, ribs,
## clavicles, spine_ridge, belly_hollow, folds, wounds, noise.
@export var defaults: Dictionary[StringName, float] = {}
## Éléments SDF ajoutés au plus par monstre (chaque élément coûte à chaque évaluation du champ
## dans les blocs qu'il touche). Les opérations passent dans l'ordre de priorité de PMSculpt.
@export_range(0, 200) var elem_budget: int = 48
## Rayon minimal d'un relief ou d'un sillon, en cellules de grille (sinon il disparaît).
@export_range(0.5, 4.0) var min_cells: float = 1.1

@export_group("Tête")
## Orbites : nombre maximal creusé, rayon (× taille de l'œil), profondeur (× taille de l'œil).
@export var max_orbits: int = 6
@export var orbit_radius: float = 1.35
@export var orbit_depth: float = 0.9
## Arcade : longueur, épaisseur (× taille de l'œil) ; arcades au plus.
@export var brow_length: float = 1.7
@export var brow_thickness: float = 0.5
@export var max_brows: int = 4

@export_group("Tronc")
## Côtes : paires au plus, rayon (× girth), partie de la colonne qui en porte (depuis le cou).
@export var max_rib_pairs: int = 5
@export var rib_radius: float = 0.075
@export_range(0.1, 1.0) var rib_zone: float = 0.55
## Clavicules : rayon (× girth).
@export var clavicle_radius: float = 0.1
## Colonne en relief : vertèbres au plus, rayon (× girth).
@export var max_vertebrae: int = 10
@export var vertebra_radius: float = 0.12
## Ventre creux : rayon (× girth) de la soustraction.
@export var belly_radius: float = 0.75
## Plis de peau : sillons annulaires au plus, rayon (× girth).
@export var max_folds: int = 3
@export var fold_radius: float = 0.07
## Plaies : nombre au plus, longueur (× girth).
@export var max_wounds: int = 3
@export var wound_length: float = 0.6

@export_group("Bruit de déplacement")
## Longueurs d'onde (m, × échelle) et amplitudes (m, × échelle) des 2 échelles ; déformation (rad).
@export var noise_wavelength_large: float = 0.3
@export var noise_wavelength_fine: float = 0.08
@export var noise_amp_large: float = 0.008
@export var noise_amp_fine: float = 0.0025
@export var noise_warp: float = 0.8
## Pente maximale ajoutée au champ (≈ amplitude × fréquence × 2,3 par échelle) : borne les
## amplitudes pour que le champ reste presque Lipschitz 1 (tri des blocs, bande étroite).
@export_range(0.05, 1.0) var noise_slope_max: float = 0.6

static var _shared: PMSculptTuning = null


static func shared() -> PMSculptTuning:
	if _shared == null:
		_shared = load(PATH) as PMSculptTuning
		if _shared == null:
			_shared = PMSculptTuning.new()
	return _shared


## Intensité 0..1 d'une opération pour cet archétype (null : défaut).
func level(arch: PMArchetype, op: StringName) -> float:
	var fallback: float = float(defaults.get(op, 0.0))
	if arch == null:
		return clampf(fallback, 0.0, 1.0)
	return clampf(float(arch.sculpt.get(op, fallback)), 0.0, 1.0)
