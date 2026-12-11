class_name NavIsland
extends RefCounted
## Un îlot de navigation : un nœud (une maison) dont le navmesh est cuit à part, dans son propre
## repère. Cuit dans le repère du monde, un bâtiment tourné voit ses portes de 0,85 m et ses
## escaliers crénelés par la grille de voxels, au point de se fermer.
## Le terrain est percé sous son emprise (holes) et des liens relient ses entrées au terrain.

## Nœud dont les collisions (couche 1) forment l'îlot ; sa transformation place la région.
var root: Node3D
## Emprise au sol, en quadrilatères du plan (x, z) monde : retirée du navmesh du terrain.
var holes: Array[PackedVector2Array] = []
## Liens [dans l'îlot, sur le terrain], en coordonnées monde (par exemple de part et d'autre
## d'une porte d'entrée ou du bas d'un perron).
var links: Array[PackedVector3Array] = []
## Points de contrôle en coordonnées monde, par lieu à relier à l'entrée (une pièce) : le lieu
## compte comme relié si l'un de ses points l'est. La cuisson garde la partition de Recast qui
## en relie le plus (chacune laisse de rares trous selon la géométrie).
var probes: Array[PackedVector3Array] = []
