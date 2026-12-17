class_name LookEyeStyle
extends Resource
## Apparence et place des yeux (look_eyes.tres). Les modèles n'ont que deux petits cubes bruns
## sans blanc d'œil : LookEyes les remplace par deux globes dont l'iris suit le regard.

## Matériaux des cubes d'origine, dans la pièce « Head » des modèles.
@export var source_materials: Array[String] = ["Eye", "Brown"]
@export var skin_material: String = "Skin"
## Rayon du globe (m) et recul de son centre derrière le centre du cube, le long de la joue.
@export var radius: float = 0.019
@export var depth: float = 0.010
## Direction sortante du visage au niveau de l'œil gauche (+X), repère du modèle.
@export var outward := Vector3(0.3, -0.165, 0.94)
## Iris tourné vers l'extérieur pour rester centré dans l'ouverture (degrés, symétrique : la
## direction moyenne des deux yeux reste exacte).
@export var splay: float = 8.0
## Élévation du bord des paupières, œil ouvert (degrés), et part du tangage suivie par celle du haut.
@export var lid_top: float = 14.0
@export var lid_bottom: float = -24.0
@export var lid_follow: float = 0.7
@export var shader: Shader
@export var hide_shader: Shader
