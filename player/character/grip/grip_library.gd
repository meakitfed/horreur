class_name GripLibrary
extends RefCounted
## Registre des prises (GripDef). Ajouter une prise : grip/defs/<nom>.tres + 1 ligne ici.
## Un objet trouve la sienne par son id, puis par une étiquette, sinon auto() en calcule une d'après
## ses dimensions : un nouvel objet est toujours tenu correctement, même sans rien déclarer.

const TORCH: GripDef = preload("res://player/character/grip/defs/torch.tres")
const DEFS: Array[GripDef] = [
	preload("res://player/character/grip/defs/barre_de_fer.tres"),
	preload("res://player/character/grip/defs/couteau.tres"),
	preload("res://player/character/grip/defs/bouteille.tres"),
	preload("res://player/character/grip/defs/conserve.tres"),
	preload("res://player/character/grip/defs/viande.tres"),
	preload("res://player/character/grip/defs/planches.tres"),
	preload("res://player/character/grip/defs/rechaud.tres"),
	preload("res://player/character/grip/defs/pilule.tres"),
	preload("res://player/character/grip/defs/vaccin.tres"),
	preload("res://player/character/grip/defs/croquettes.tres"),
	preload("res://player/character/grip/defs/bandage.tres"),
	preload("res://player/character/grip/defs/balle.tres"),
]
const CARRY_ONE: CarryPose = preload("res://player/character/grip/poses/one_hand.tres")
const CARRY_PINCH: CarryPose = preload("res://player/character/grip/poses/pinch.tres")
const CARRY_TWO: CarryPose = preload("res://player/character/grip/poses/two_hands.tres")
## Repli : plus petit que PINCH_MAX (m) -> pincé ; plus épais que PALM_MAX, ou à la fois plus long que
## ONE_HAND_MAX et large -> porté à deux mains ; le reste (barres comprises) -> serré dans une main.
const PINCH_MAX := 0.035
const PALM_MAX := 0.1
const ONE_HAND_MAX := 0.5

static var _auto: Dictionary[StringName, GripDef] = {}
static var _resolved: Dictionary[String, ResolvedGrip] = {}


static func of(item: ItemDef) -> GripDef:
	if item == null:
		return null
	for d: GripDef in DEFS:
		if d.items.has(item.id):
			return d
	for d: GripDef in DEFS:
		for t: StringName in d.tags:
			if item.has_tag(t):
				return d
	if not _auto.has(item.id):
		var v: Node3D = item.make_visual()
		_auto[item.id] = auto(GripShape.of(v))
		v.free()
	return _auto[item.id]


## Prise calculée sur la forme : l'axe le plus long dans le sens du pouce, le plus mince contre la paume.
static func auto(shape: GripShape) -> GripDef:
	var d := GripDef.new()
	var axes: Array[int] = [0, 1, 2]
	axes.sort_custom(func(a: int, b: int) -> bool: return shape.size[a] > shape.size[b])
	var long := Vector3.ZERO
	var thin := Vector3.ZERO
	long[axes[0]] = 1.0
	thin[axes[2]] = 1.0
	var longest: float = shape.size[axes[0]]
	d.point = shape.center
	if longest <= PINCH_MAX:
		d.kind = GripDef.Kind.PINCH
		d.carry = CARRY_PINCH
	elif shape.size[axes[2]] > PALM_MAX or (longest > ONE_HAND_MAX and shape.size[axes[1]] > PALM_MAX):
		# Deux mains : une de chaque côté de la largeur (x), paumes face à face.
		d.two_handed = true
		d.carry = CARRY_TWO
		var half: float = minf(shape.size.x * 0.5, 0.2)
		d.point += Vector3(half - 0.01, 0.0, 0.0)
		d.support_point = shape.center - Vector3(half - 0.01, 0.0, 0.0)
	else:
		d.carry = CARRY_ONE
		d.thumb = long
		d.fingers = long.cross(thin)
	d.use_point = shape.center + long * longest * 0.5
	return d


## Prise prête pour une main (gardée : le calcul des doigts n'est fait qu'une fois par squelette).
static func resolve(key: String, d: GripDef, shape: GripShape, frame: HandFrame, support: bool = false) -> ResolvedGrip:
	var full: String = "%s|%s|%s|%.4f|%.4f" % [key, frame.side, support, frame.contact.origin.y, frame.contact.origin.z]
	if not _resolved.has(full):
		_resolved[full] = ResolvedGrip.make(d, shape, frame, support)
	return _resolved[full]
