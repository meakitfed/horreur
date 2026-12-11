class_name DamageSite
extends RefCounted
## Un dégât placé (données de plan) : son archétype, son implémentation, où il est, et ce qu'il
## change pour le jeu (trou ouvert où l'on tombe, petit trou bloqué, plancher affaibli).
## Repères de rect selon la cible :
## - FLOOR / CEILING : rectangle du plan (x, z) de la maison, au niveau level ;
## - WALL : (u0, y0, largeur, hauteur) dans le repère du mur, y depuis le dessus du plancher ;
## - ROOF : (x le long du faîtage, d depuis le faîtage, largeur, profondeur) dans le pan.

var arch: DamageArchetype
var kind: DamageKind
var level: int = 0
## Pièce (id dans le niveau), -1 si aucune.
var room: int = -1
var rect := Rect2()
## Murs : le mur et la face (0 / 1) ; -1 = traversant (brèche).
var wall: HouseWall
var side: int = -1
## Toits : le pan.
var slope: SurfaceRegion
## Graine propre au dégât : le détail en est une fonction pure.
var seed: int = 0
## Cause du tirage : &"age" ou &"water".
var cause: StringName = &"age"
## Trou traversant un plancher assez grand pour qu'on y tombe (collision ouverte).
var open: bool = false
## Petit trou : bloqué à pied par une collision basse, pas de chute.
var blocked: bool = false
## Plancher affaibli qui cède (WeakFloor).
var weak: bool = false
## Trou du plafond du niveau du dessous (plan), vide si aucun.
var below_rect := Rect2()
## Réglages propres à l'implémentation (matériau tiré, variante...).
var data: Dictionary = {}


func rng(salt: String = "") -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = hash("%d/%s" % [seed, salt]) & 0x7fffffff
	return r


func describe() -> String:
	return "%s niveau %d pièce %d %s%s%s%s" % [arch.id, level, room, rect, " ouvert" if open else "",
		" bloqué" if blocked else "", " affaibli" if weak else ""]
