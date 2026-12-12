class_name DiseaseChance
extends Resource
## Maladie que peut porter un aliment (FoodComponent.diseases) et sa probabilité, tirée à la
## création de l'aliment (graine pour le butin, RNG de l'hôte sinon).

@export var disease: DiseaseDef
@export_range(0.0, 1.0) var chance: float = 0.2
