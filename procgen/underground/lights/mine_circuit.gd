class_name MineCircuit
extends RefCounted
## Un circuit d'éclairage de mine : les zones qu'il éclaire (une zone de départ et parfois ses
## voisines câblées dessus), ses luminaires, sa commande et son état. Décidé par MineLightPlanner
## (déterministe, depuis la graine), construit et animé par MineLightsRuntime.
## L'état (allumé, ampoule grillée, programme d'allumage) vit dans `state`, un LightCircuit des
## maisons : on réutilise tels quels leurs comportements (LightBehaviour).
## Coordonnées monde.

## Un luminaire posé.
class Fixture:
	var arch: MineLightFixture
	## Ancrage : HANG et STRING, point de fixation sous la voûte (le luminaire pend vers -Y) ;
	## WALL, pointe du crochet (Z sort de la paroi).
	var xf := Transform3D.IDENTITY
	## Longueur du fil sous la voûte (HANG).
	var drop: float = 0.0
	## Guirlande : câble (points successifs, flèche comprise) et ampoules.
	var cable := PackedVector3Array()
	var bulbs := PackedVector3Array()
	## Positions des sources de lumière.
	var lights := PackedVector3Array()
	## Zone portant le luminaire.
	var zone: int = -1


var id: int = 0
var network: int = 0
## Zones éclairées (ids dans ctx.underground_zones) ; la première est la zone de départ.
var zones := PackedInt32Array()
var fixtures: Array[Fixture] = []
## Commande : archétype, repère (WALL : sur la paroi, Z vers l'air ; FLOOR : au sol, Z vers
## l'air), zone qui la porte.
var switch_arch: MineLightSwitch
var switch_xf := Transform3D.IDENTITY
var switch_zone: int = -1
## Santé tirée de l'installation (0 ruinée .. 1 saine).
var health: float = 0.5
## État et comportement (LightCircuit.on, broken, level_now, behaviour…).
var state := LightCircuit.new()


func is_on() -> bool:
	return state.on


func light_count() -> int:
	var n: int = 0
	for f: Fixture in fixtures:
		n += f.lights.size()
	return n


## Empreinte texte (tests de déterminisme).
func describe() -> String:
	var parts: PackedStringArray = ["%d N%d %s %s %s" % [id, network, zones, state.behaviour.id if state.behaviour != null else &"", switch_arch.id]]
	parts.append("sw %s" % switch_xf.origin.snapped(Vector3.ONE * 0.001))
	for f: Fixture in fixtures:
		parts.append("%s z%d %s %d" % [f.arch.id, f.zone, f.xf.origin.snapped(Vector3.ONE * 0.001), f.lights.size()])
	return " ".join(parts)
