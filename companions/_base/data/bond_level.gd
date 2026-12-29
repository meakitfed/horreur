class_name BondLevel
extends Resource
## Palier de relation : ses seuils (tous requis) et ce qu'il change dans l'attitude envers le joueur.

@export var id: StringName = &""
@export var name: String = ""

@export_group("Seuils")
@export_range(-100, 100) var min_affection: float = 0.0
@export_range(0, 100) var min_trust: float = 0.0
@export_range(0, 100) var min_familiarity: float = 0.0

@export_group("Attitude")
## Chance d'aboyer, de grogner, quand il aperçoit le joueur.
@export_range(0, 1) var bark_chance: float = 0.0
@export_range(0, 1) var growl_chance: float = 0.0
## Distance (m) en deçà de laquelle il s'écarte.
@export var personal_space: float = 0.0
@export var allows_petting: bool = false
## Obéissance de base.
@export_range(0, 1) var obedience: float = 0.0
## Peut se mettre en danger pour ce joueur.
@export var protects: bool = false
## Identifiant du comportement d'accueil.
@export var greeting: StringName = &""


## Vrai si la relation atteint ce palier, à slack points près.
func reached_by(state: BondState, slack: float = 0.0) -> bool:
	return (state.affection >= min_affection - slack and state.trust >= min_trust - slack
			and state.familiarity >= min_familiarity - slack)
