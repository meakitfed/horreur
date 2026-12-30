class_name SandboxTuning
extends Resource
## Réglages du bac à sable (sandbox/sandbox_tuning.tres) : tailles, éclairage, délais, libellés.

@export_group("Lieu")
## Largeur du hall et hauteur des murs (m).
@export var hall_width: float = 7.0
@export var wall_height: float = 3.4
@export var door_width: float = 3.0
## Vide entre deux salles voisines (m).
@export var room_gap: float = 0.6
## Côté du terrain clos autour du bâtiment (m) : assez pour les événements qui visent loin du joueur.
@export var ground_size: float = 96.0

@export_group("Éclairage")
@export var light_energy: float = 2.4
@export var light_range: float = 11.0
@export var light_color: Color = Color(1.0, 0.95, 0.86)
@export var wall_color: Color = Color(0.42, 0.44, 0.47)
@export var floor_color: Color = Color(0.26, 0.27, 0.28)
@export var furniture_color: Color = Color(0.36, 0.28, 0.2)

@export_group("Objets")
## Un objet pris réapparaît après ce délai (s).
@export var respawn_seconds: float = 2.0
@export var item_spacing: float = 0.85
## Dossier de survival/items/defs -> nom affiché ; un dossier absent d'ici affiche son propre nom.
@export var category_names: Dictionary[String, String] = {}

@export_group("Monstres")
## Largeur et profondeur d'une cage (m) ; épaisseur des murs entre cages, plus grande que la portée d'une saisie.
@export var cage_size: Vector2 = Vector2(7.0, 7.0)
@export var cage_wall: float = 2.0
@export var cage_door: Vector2 = Vector2(1.8, 2.7)
## Barrière qui tient le joueur à cette distance (m) de la vitre : hors de portée de saisie (grab_range).
@export var rail_distance: float = 1.8
@export var corridor: float = 5.0
@export var door_speed: float = 2.2
## Première graine de la cage des monstres procéduraux.
@export var proc_seed: int = 1

@export_group("Atelier")
## Maison type : plain-pied sans sous-sol, sûre (3/3). Elle change si la génération des maisons change.
@export var house_seed: int = 8

@export_group("Chien")
## Santé retirée par « Blesser » (part de la santé maximale).
@export_range(0.0, 1.0) var wound: float = 0.4
@export var need_names: Dictionary[StringName, String] = {}

@export_group("Ciel")
## Passage d'une météo à l'autre (s).
@export var weather_transition: float = 2.0
