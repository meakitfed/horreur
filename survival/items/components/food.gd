class_name FoodComponent
extends ItemComponent
## Aliment (champs seulement ; la faim, l'ingestion et les maladies viennent en phase 3).

## Satiété rendue en le mangeant.
@export var nutrition: float = 10.0
## Cru (à cuire sur une source de chaleur) ou prêt à manger.
@export var raw: bool = false
## Maladies possibles : [{ "disease": DiseaseDef, "chance": 0.2 }] (phase 3), tirées à la création.
@export var diseases: Array = []
