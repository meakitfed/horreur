class_name DecorItem
extends RefCounted
## Un objet de décor posé (données de plan) : clé de maillage, transformation et boîte dans le
## repère de la maison. Dessiné par la feature décor dans build_detail (MultiMesh par clé).
## Clé : id d'un modèle du catalogue, ou maillage procédural « @<genre>|... » (DecorMeshes).

var key: StringName
var xf := Transform3D.IDENTITY
## Boîte englobante (repère de la maison).
var box := AABB()
var level: int = 0
## Pièce : id dans le niveau.
var room: int = -1
## Couche qui l'a posé (surface, floor, wall, painting, textile, dust...).
var layer: StringName
## Collision (gros objets seulement), créée dans build().
var solid: bool = false
## Hauteur de la base (objet posé) ; NAN pour un objet accroché ou plaqué (mur, plafond).
var base_y: float = NAN
## Point d'appui (plan) vérifié par les tests : posé là, à base_y.
var rest := Vector2.ZERO
## Morceau d'un objet composé (toile ou vitre d'un tableau) : sa boîte est celle de l'objet.
var part: bool = false
## Distance d'affichage (m).
var visible: float = 22.0
