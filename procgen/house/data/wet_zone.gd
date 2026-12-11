class_name WetZone
extends RefCounted
## Zone mouillée d'un niveau (plan x, z de la maison) : pièce humide, sous-sol, inondation,
## dessous d'un trou de toit (ciel), fuite. Lue par le décor (moisissure), les dégâts, la géométrie
## (matériaux mouillables sous le ciel).

var level: int = 0
var rect := Rect2()
## 0..1
var strength: float = 0.5
## &"room", &"basement", &"flood", &"sky", &"leak"...
var source: StringName = &"room"


static func make(p_level: int, p_rect: Rect2, p_strength: float, p_source: StringName) -> WetZone:
	var w := WetZone.new()
	w.level = p_level
	w.rect = p_rect
	w.strength = p_strength
	w.source = p_source
	return w
