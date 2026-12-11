class_name WindowArchetype
extends Archetype
## Modèle de fenêtre (dormant, vantaux, petits bois, barreaux), tiré par la feature openings
## selon la taille de la fenêtre et le style de la maison. Ajouter un modèle = 1 .tres dans
## archetypes/openings/windows/ + son chemin dans OpeningsRegistry.WINDOWS.
## Construit par WindowModels (features/openings/window_models.gd).

## Genres acceptés : window (fenêtre de pièce), small (salle de bain, débarras), vent (soupirail).
@export var kinds: PackedStringArray = PackedStringArray(["window"])
## Styles de maison acceptés ; vide = tous.
@export var styles: PackedStringArray = PackedStringArray()
## Largeur d'ouverture acceptée (m).
@export var width_range: Vector2 = Vector2(0.0, 9.0)

@export_group("Menuiserie")
## Nombre de vantaux (1 ou 2) ; 0 = pas de châssis (soupirail à barreaux).
@export var leaves: int = 2
## Petits bois par vantail : colonnes, rangées.
@export var grid: Vector2i = Vector2i(1, 3)
## Imposte fixe en haut (hauteur relative), 0 = aucune.
@export var transom: float = 0.0
@export var frame_w: float = 0.055
@export var sash_w: float = 0.05
## Petits bois : largeur (m).
@export var bar_w: float = 0.022
## Barreaux verticaux (soupiraux) : nombre.
@export var bars: int = 0
## Distance du dormant à la face intérieure du mur (m).
@export var inset: float = 0.05

@export_group("Habillage")
## Volets extérieurs permis (types : planks_z, louvre, panel), multiplicateur de probabilité.
@export var shutter_mult: float = 1.0
@export var curtain_mult: float = 1.0
@export var interior_shutter_mult: float = 1.0
## Chambranle intérieur et tablette.
@export var casing: bool = true


func accepts(kind: StringName, style_id: StringName, width: float) -> bool:
	return kinds.has(String(kind)) and (styles.is_empty() or styles.has(String(style_id))) \
		and width >= width_range.x - 0.001 and width <= width_range.y + 0.001
