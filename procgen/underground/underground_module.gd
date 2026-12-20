class_name UndergroundModule
extends Resource
## Un module de galerie (une case du réseau) : forme, ouvertures dans sa rotation de référence,
## profil (demi-largeur, plafond) qui fixe les collisions, et habillage.
## Ajouter un module = un .tres dans modules/ + une ligne dans UndergroundModules.LIST.
## Habillage : scene_path (scène complète, chargée seulement si elle existe, par
## ResourceLoader.exists) ; sinon le kit (UndergroundKit : vrais morceaux de l'asset s'ils sont
## importés) ; sinon des boîtes et des poutres provisoires. Les collisions viennent toujours du
## profil : elles ne dépendent jamais de l'asset.

enum Shape { CORRIDOR, ROOM, SLOPE, TRENCH, STAIR }

@export var id: StringName
@export var display_name: String = ""
@export var shape: Shape = Shape.CORRIDOR
## Ouvertures dans la rotation de référence (bits E=1, S=2, W=4, N=8). Ignoré si any_openings.
@export_flags("E", "S", "W", "N") var openings: int = 0
## Convient à toutes les combinaisons d'ouvertures (salles).
@export var any_openings: bool = false
## Poids entre modules qui conviennent à la même case.
@export var weight: float = 1.0
## Profil par défaut (m) des cases posées hors croissance (passages vers les caves, descentes
## d'entrée) et porte de l'escalier des caves ; les galeries tirent le leur par rang
## (UndergroundLayout.PROFILES), les salles celui de leur archétype.
@export var half_width: float = 1.25
@export var ceiling: float = 2.3
## Rails au sol (couloirs droits) et chance d'un wagonnet posé dessus.
@export var rails: bool = false
@export_range(0.0, 1.0) var cart_chance: float = 0.0
## Chance de caisses contre un mur (culs-de-sac ; salles : celle de l'archétype).
@export_range(0.0, 1.0) var crate_chance: float = 0.0
## Scène d'habillage complète (facultative, repère : centre de la case au sol, ouvertures de
## référence). Chaîne et non ressource : le module reste valide sans l'asset.
@export var scene_path: String = ""


## Quart de tour (0..3) qui amène les ouvertures du module sur mask, -1 si aucun.
func turn_for(mask: int) -> int:
	if any_openings:
		return 0
	for t: int in 4:
		if rotate_mask(openings, t) == mask:
			return t
	return -1


## Rotation d'un masque d'un quart de tour par pas (E -> S -> W -> N).
static func rotate_mask(m: int, turns: int) -> int:
	var out: int = m
	for _i: int in turns:
		out = ((out << 1) | (out >> 3)) & 15
	return out
