class_name DamageData
extends RefCounted
## Données publiées par la feature dégâts : ctx.data(&"damage") (DamageData).
## - sites : tous les dégâts placés (DamageSite) ;
## - sky : zones du sol à ciel ouvert sous un trou du toit (WetZone source &"sky", aussi dans
##   ctx.wet_zones) : la pluie y tombe vraiment (flaques, coulures) ;
## - leaks : zones où l'eau goutte sans ciel ouvert (tuiles manquantes, plancher percé au-dessus) ;
## - weak : planchers affaiblis (DamageSite.weak).

var sites: Array[DamageSite] = []
var sky: Array[WetZone] = []
var leaks: Array[WetZone] = []
var weak: Array[DamageSite] = []


func of_target(t: DamageArchetype.Target) -> Array[DamageSite]:
	var out: Array[DamageSite] = []
	for s: DamageSite in sites:
		if s.arch.target == t:
			out.append(s)
	return out
