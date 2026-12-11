class_name OpeningsData
extends RefCounted
## Décisions de la feature openings pour une maison, publiées dans le contexte :
## ctx.data(&"openings") as OpeningsData. Portes (modèle, état, pose du battant, corps HouseDoor
## une fois construit) et fenêtres (modèle, état de chaque carreau, volets, rideaux, planches).
## Repères : voir FrameModels (face, traversant) et WindowModels (fenêtre).

enum DoorState { OPEN, AJAR, CLOSED, OFF_HINGE, TORN, ABSENT }
const DOOR_STATE_NAMES: PackedStringArray = ["ouverte", "entrouverte", "fermée", "sortie d'un gond", "arrachée au sol", "absente"]

## Carreaux : 0 intact, 1..3 fêlé (variante), 4 cassé (éclats), 5 absent.
const PANE_INTACT := 0
const PANE_SHARDS := 4
const PANE_MISSING := 5

## Volets : ouvert, entrebâillé, fermé, pendant (un gond lâché), absent.
enum Shutter { OPEN, HALF, CLOSED, HANGING, MISSING }
## Rideaux : ouverts, tirés, déchirés.
enum Curtain { OPEN, DRAWN, TORN }


class DoorInfo:
	var opening: HousePlan.Opening
	var wall: HouseWall
	## interior, front, back, cellar, closet.
	var role: StringName
	var arch: DoorArchetype
	var state: int = DoorState.CLOSED
	## Ouverture initiale (radians).
	var angle: float = 0.0
	var wood: Material
	## Battant : taille (largeur, hauteur, épaisseur), sens du maillage, signe d'ouverture,
	## pose fermée (repère de la maison, axe des gonds en origine).
	var leaf_size := Vector3.ZERO
	var hand: float = 1.0
	var turn_sign: float = 1.0
	var closed_xf := Transform3D.IDENTITY
	var swell: float = 0.0
	var variant: int = 0
	## Battant sorti d'un gond (pose figée) ou arraché et posé au sol (repère de la maison).
	var fixed_xf := Transform3D.IDENTITY
	var sound_seed: int = 0
	## Corps du battant (feature openings, passe build) ; null sans battant.
	var door: HouseDoor

	func has_leaf_body() -> bool:
		return state == DoorState.OPEN or state == DoorState.AJAR or state == DoorState.CLOSED or state == DoorState.OFF_HINGE


class WindowInfo:
	var opening: HousePlan.Opening
	var wall: HouseWall
	## window, small, vent.
	var kind: StringName
	var arch: WindowArchetype
	## Repère de la fenêtre (face extérieure), épaisseur du mur, hauteur de maillage (arrondie).
	var xf := Transform3D.IDENTITY
	var t: float = 0.25
	var mesh_h: float = 1.2
	var pane_states := PackedInt32Array()
	var dirt: float = 0.4
	var shutter: StringName = &""
	var shutter_states := PackedInt32Array([Shutter.MISSING, Shutter.MISSING])
	var shutter_angles := PackedFloat32Array([0.0, 0.0])
	var shutter_tilt: float = 0.0
	var inner_shutters: bool = false
	var inner_open: bool = true
	var curtain: Material
	var curtain_state: int = Curtain.OPEN
	var curtain_long: bool = false
	var boards: int = 0


var style: OpeningsStyle
## Bois peint ou non des portes, des chambranles et huisseries, des fenêtres et volets.
var door_wood: Material
var trim_wood: Material
var window_wood: Material
var casing_profile: StringName = &"bead"
var casing_w: float = 0.08
var stone_surround: bool = false
var metal: Material
var doors: Array[DoorInfo] = []
var windows: Array[WindowInfo] = []


static func of(ctx: HouseContext) -> OpeningsData:
	return ctx.data(&"openings") as OpeningsData


# --- Repères -------------------------------------------------------------------------------

## Repère « face » d'une ouverture sur la face side du mur, à la hauteur y (repère de la maison).
static func face_xf(w: HouseWall, o: HousePlan.Opening, side: int, y: float) -> Transform3D:
	var n: Vector3 = w.normal(side)
	var x: Vector3 = Vector3.UP.cross(n)
	return Transform3D(Basis(x, Vector3.UP, n), w.point(o.center, w.face_p(side), y))


## Repère « traversant » : milieu de l'épaisseur du mur, z = axe p du mur.
static func through_xf(w: HouseWall, o: HousePlan.Opening, y: float) -> Transform3D:
	var z: Vector3 = w.p_axis()
	return Transform3D(Basis(Vector3.UP.cross(z), Vector3.UP, z), w.point(o.center, (w.line.p0 + w.line.p1) * 0.5, y))


## Face extérieure d'une ouverture extérieure (0 ou 1).
static func outside_side(w: HouseWall, o: HousePlan.Opening) -> int:
	return 0 if w.room_at(0, o.center) < 0 else 1
