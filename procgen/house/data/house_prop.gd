class_name HouseProp
extends RefCounted
## Un objet posé dans la maison (meuble, objet de décor) : modèle, transformation (repère de la
## maison), empreinte, niveau et pièce. Rempli par les features (mobilier, décor), lu par les
## suivantes et par les tests.

## Clé du modèle (FurnitureModels) ou id du catalogue.
var model: StringName
## Transformation du point d'ancrage du modèle (bas centré de sa boîte), repère de la maison.
var xf := Transform3D.IDENTITY
## Boîte englobante dans le repère de la maison.
var box := AABB()
var foot := Rect2()
var level: int = 0
## Pièce : id dans le niveau.
var room: int = -1
var solid: bool = true
## Feature qui l'a posé.
var owner: StringName
