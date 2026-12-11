class_name DoorArchetype
extends Archetype
## Modèle de porte (battant), tiré par la feature openings selon le rôle de la porte et le style
## de la maison. Ajouter un modèle = 1 .tres dans archetypes/openings/doors/ + son chemin dans
## OpeningsRegistry.DOORS (features/openings/openings_registry.gd).
## Le battant est construit par DoorModels (features/openings/door_models.gd) d'après ces champs.

## Rôles acceptés : interior, front, back, cellar, closet.
@export var roles: PackedStringArray = PackedStringArray(["interior"])
## Styles de maison (HouseStyle.id) acceptés ; vide = tous.
@export var styles: PackedStringArray = PackedStringArray()

@export_group("Battant")
## « panels » (cadre et panneaux) ou « planks » (planches et barres en Z).
@export var leaf: StringName = &"panels"
@export var thickness: float = 0.04
## Panneaux : colonnes, et hauteurs relatives des rangées (de haut en bas).
@export var panel_cols: int = 2
@export var panel_rows: PackedFloat32Array = PackedFloat32Array([1.0, 1.0])
## Rangées vitrées (indices, 0 = en haut) et petits bois de chaque vitre (colonnes, rangées).
@export var glazed_rows: PackedInt32Array = PackedInt32Array()
@export var glass_grid: Vector2i = Vector2i(1, 1)
## Grille en fer forgé devant les vitres (porte d'entrée).
@export var grille: bool = false
## Panneaux à plate-bande (sinon plats).
@export var raised: bool = true
## Montants, traverse haute, traverse de serrure, traverse basse (m).
@export var stile: float = 0.11
@export var top_rail: float = 0.11
@export var lock_rail: float = 0.17
@export var bottom_rail: float = 0.21

@export_group("Quincaillerie")
## Poignée : lever (bec-de-cane), knob (bouton), ring (anneau), thumb (loquet à poucier).
@export var handle: StringName = &"lever"
## Serrure : mortise (encastrée, entrée de clé), rim (serrure en applique), none.
@export var lock: StringName = &"mortise"
## Charnières : butt (paumelles) ou strap (pentures).
@export var hinges: StringName = &"butt"
@export var hinge_count: int = 2
## Laiton (sinon fer).
@export var brass: bool = false

@export_group("Finition")
## Bois du catalogue (ids « door_wood ») ; vide = ceux du style d'ouvertures.
@export var woods: PackedStringArray = PackedStringArray()
## Probabilité d'être peint (multiplie celle du style).
@export var paint_mult: float = 1.0
## Seuil : none, wood, stone.
@export var threshold: StringName = &"none"
## Poids des états : ouverte, entrouverte, fermée, sortie d'un gond, arrachée au sol, absente.
@export var state_weights: PackedFloat32Array = PackedFloat32Array([0.35, 0.25, 0.3, 0.04, 0.03, 0.03])


func accepts(role: StringName, style_id: StringName) -> bool:
	return roles.has(String(role)) and (styles.is_empty() or styles.has(String(style_id)))
