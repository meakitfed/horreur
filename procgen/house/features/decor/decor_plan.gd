class_name DecorPlan
extends RefCounted
## Résultat de plan() de la feature décor (publié sous &"decor/plan") : objets posés, decals,
## histoire et décor tirés par pièce. Lu par build/build_detail et par les tests.

## Un decal (salissure, poussière, marque d'un tableau disparu).
class DecalSpec:
	## Chemin res:// d'une image, ou « gen:<nom> » (DecorTextures : dust, mark).
	var texture: String
	var xf := Transform3D.IDENTITY
	var size := Vector3.ONE
	var color := Color.WHITE
	var level: int = 0
	var room: int = -1
	var visible: float = 40.0


var items: Array[DecorItem] = []
var decals: Array[DecalSpec] = []
## Par Room.uid : id de l'histoire (DecorStory) et du décor (RoomDecor) tirés, &"" sinon.
var stories: Dictionary = {}
var decors: Dictionary = {}


func items_in(level: int, room: int) -> Array[DecorItem]:
	var out: Array[DecorItem] = []
	for it: DecorItem in items:
		if it.level == level and it.room == room:
			out.append(it)
	return out
