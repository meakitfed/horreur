class_name UndergroundZone
extends RefCounted
## Une zone du souterrain (salle, tronçon de galerie, croisement, cul-de-sac, entrée, escalier de
## cave) : unité pour l'éclairage allumable et l'ambiance. Remplie par l'étape underground
## (UndergroundZones), lue par les étapes et systèmes qui habillent les galeries. Coordonnées
## monde ; les points d'ancrage sont SUR la surface de terre (ou de planches) réelle.

## Indice dans ctx.underground_zones, réseau (UndergroundNetwork.id).
var id: int = 0
var network: int = 0
## &"room", &"gallery", &"junction", &"dead_end", &"entrance" ou &"stair".
var kind: StringName = &"gallery"
## Salle : id de l'archétype (UndergroundRoomTypes) ; sinon &"".
var room_type: StringName = &""
## Cases du réseau (repère du réseau).
var cells: Array[Vector2i] = []
## Boîte englobante (monde) du vide de la zone, du sol au plafond.
var bounds := AABB()
## Point au sol au centre de la zone.
var center := Vector3.ZERO
## Points au sol praticables (un par case, sur le chemin de marche).
var floor_points := PackedVector3Array()
## Points du plafond (à la verticale des points au sol) : suspensions, lampes.
var ceiling_points := PackedVector3Array()
## Points des parois à hauteur d'homme (~1,5 m) et leur normale (vers l'air) : appliques,
## torches, interrupteurs.
var wall_points := PackedVector3Array()
var wall_normals := PackedVector3Array()
## Hauteur libre moyenne sous plafond (m).
var height: float = 0.0
## Zones voisines (ids), reliées par un passage.
var neighbors := PackedInt32Array()
