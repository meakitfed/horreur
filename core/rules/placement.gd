class_name Placement
extends RefCounted
## Une pose candidate (ou acceptée) proposée par une PlacementRule dans une PlacementArea.
## Coordonnées du plan de l'aire : Vector2(x, z).

## Centre de l'empreinte au sol (objet posé) ou point du mur (objet accroché).
var center := Vector2.ZERO
## Rotation autour de Y ; la face avant (+Z) du modèle regarde dans la direction (sin, cos).
var yaw: float = 0.0
## Rotation supplémentaire appliquée avant le yaw (objet renversé, couché...).
var topple := Basis.IDENTITY
## Hauteur absolue du bas de l'objet ; NAN = posé sur le sol de l'aire.
var base_y: float = NAN
## Face du mur concernée (0 = -Z, 1 = +Z, 2 = -X, 3 = +X), -1 si aucune.
var side: int = -1
## Position le long de la face (NAN si sans objet).
var u: float = NAN
## Objet accroché au mur (pas d'empreinte au sol) : hauteur de son centre au-dessus du sol.
var mounted: bool = false
var mount_height: float = 0.0
## Inclinaison dans le plan du mur (objet accroché de travers).
var tilt: float = 0.0
## Empreinte au sol et hauteur, renseignées par l'aire quand la pose est acceptée.
var foot := Rect2()
var top_y: float = 0.0
## Taille locale (avant rotation) de l'objet posé : x largeur, y hauteur, z profondeur.
var size := Vector3.ZERO


func basis() -> Basis:
	return Basis(Vector3.UP, yaw) * topple


## Avant de l'objet dans le plan.
func forward() -> Vector2:
	return Vector2(sin(yaw), cos(yaw))
