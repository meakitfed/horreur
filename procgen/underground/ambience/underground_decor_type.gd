class_name UndergroundDecorType
extends RefCounted
## Archétype de décor narratif du souterrain (traces d'une mine abandonnée) : quoi poser, où, avec
## quelle chance selon la zone. Une ligne de UndergroundDecorTypes.list() par archétype.
## Les objets ne portent pas de collision (sauf `collide`) et restent hors des chemins de marche.

## Ce qui est posé.
## PROP : objet du catalogue (assets/library), `variants` = ids d'AssetEntry.
## MARK : inscription sur la paroi (décalque procédural), `variants` = motifs de UndergroundDecorArt.MARKS.
## WEB : toile d'araignée tendue dans l'angle paroi-voûte.
## PUDDLE : flaque au sol (décalque mouillé), le plus souvent sous une goutte (`sound`).
## STAIN : coulure ou moisissure sur la paroi, `variants` = chemins d'images (assets/decals).
## CART : wagonnet du kit couché sur le flanc (collision boîte, hors chemin).
enum Kind { PROP, MARK, WEB, PUDDLE, STAIN, CART }

## Pose d'un PROP : debout, couché sur le flanc (lampe tombée, outil lâché), appuyé contre la paroi.
enum Pose { UPRIGHT, LYING, LEAN }

var id: StringName
var kind: int = Kind.PROP
var variants: PackedStringArray = PackedStringArray()
## Chance de l'archétype par zone. Clé : genre de zone (&"gallery", &"junction", &"dead_end",
## &"entrance", &"room", &"stair") ou &"room:<archétype de salle>" (prioritaire sur &"room").
var chances: Dictionary[StringName, float] = {}
## Nombre d'exemplaires quand l'archétype est tiré dans une zone (min, max).
var count := Vector2i(1, 1)
var pose: int = Pose.UPRIGHT
## Son d'ambiance accroché à l'objet (id de UndergroundSoundTypes), placé à la voûte au-dessus.
var sound: StringName = &""
## Rayon d'encombrement au sol (m) ; 0 = d'après la taille de l'asset.
var radius: float = 0.0
## Hauteur de pose (m au-dessus du sol) pour MARK / STAIN : min, max.
var height := Vector2(1.1, 1.8)
## Taille du décalque ou de la toile (m).
var size: float = 0.6
## Couleur du décalque (craie, suie, eau…).
var tint := Color(1, 1, 1, 1)
var collide: bool = false


## Une ligne de registre. chances : {clé: chance} (flottants).
static func make(p_id: StringName, p_kind: int, p_variants: PackedStringArray, p_chances: Dictionary,
		p_count := Vector2i(1, 1), p_pose: int = Pose.UPRIGHT, p_sound: StringName = &"") -> UndergroundDecorType:
	var t := UndergroundDecorType.new()
	t.id = p_id
	t.kind = p_kind
	t.variants = p_variants
	for k: Variant in p_chances:
		t.chances[StringName(k)] = float(p_chances[k])
	t.count = p_count
	t.pose = p_pose
	t.sound = p_sound
	return t


## Réglages optionnels chaînables : make(...).look(0.5, Color(...), Vector2(1, 2)).
func look(p_size: float, p_tint: Color = Color(1, 1, 1, 1), p_height := Vector2(1.1, 1.8)) -> UndergroundDecorType:
	size = p_size
	tint = p_tint
	height = p_height
	return self


## Chance de l'archétype dans la zone z.
func chance_in(z: UndergroundZone) -> float:
	if z.kind == &"room":
		var k := StringName("room:%s" % z.room_type)
		if chances.has(k):
			return chances[k]
	return chances.get(z.kind, 0.0)
