class_name GrandMaigreReach
extends RefCounted
## Ce que les membres du Grand Maigre peuvent atteindre sans traverser un mur : appuis posés du même côté
## du mur que le corps, membres raccourcis contre l'obstacle, coudes et genoux pliés là où il y a la place.

## Hauteur (m) à laquelle on regarde si un mur sépare le corps d'un appui : au-dessus des meubles bas.
const LOOK_HEIGHT := 0.9
## Épaisseur (m) gardée entre un membre et le mur.
const SKIN := 0.12
## Un appui plus bas que cela sous le plafond est cherché depuis cette hauteur (m) au-dessus du corps.
const TOP := 2.0
## Vitesses de rappel d'un membre qui se plaque (vite) et se déplie (doucement).
const PULL_IN := 40.0
const LET_GO := 7.0

var mask: int = 1

var _body: CharacterBody3D
var _query := PhysicsRayQueryParameters3D.new()
var _poles: Array[Vector3] = [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
var _short: PackedFloat32Array = [1.0, 1.0, 1.0, 1.0]


func _init(body: CharacterBody3D, p_mask: int) -> void:
	_body = body
	mask = p_mask


## À appeler une fois par image : corps à ignorer (lui, le joueur saisi, les battants qu'il franchit).
func refresh(excluded: Array[RID]) -> void:
	var list: Array[RID] = [_body.get_rid()]
	list.append_array(excluded)
	for b: PhysicsBody3D in _body.get_collision_exceptions():
		if is_instance_valid(b):
			list.append(b.get_rid())
	_query.exclude = list
	_query.collision_mask = mask


## Point d'arrêt du segment ; Vector3.INF s'il est libre.
func hit(from: Vector3, to: Vector3) -> Vector3:
	_query.from = from
	_query.to = to
	var found: Dictionary = _body.get_world_3d().direct_space_state.intersect_ray(_query)
	return Vector3.INF if found.is_empty() else found[&"position"] as Vector3


func distance(from: Vector3, to: Vector3) -> float:
	var at: Vector3 = hit(from, to)
	return from.distance_to(at if at.is_finite() else to)


## to, ramené devant l'obstacle qui le sépare de from.
func clip(from: Vector3, to: Vector3, margin: float = SKIN) -> Vector3:
	var dir: Vector3 = to - from
	var length: float = dir.length()
	if length < 0.01:
		return to
	dir /= length
	var at: Vector3 = hit(from, to + dir * margin)
	return from + dir * maxf(from.distance_to(at) - margin, 0.0) if at.is_finite() else to


## Sol sous world, du côté du mur où se trouve le corps.
func ground_at(world: Vector3) -> Vector3:
	var base: Vector3 = _body.global_position
	var eye: Vector3 = base + Vector3.UP * LOOK_HEIGHT
	var flat: Vector3 = clip(eye, Vector3(world.x, eye.y, world.z))
	var top: Vector3 = clip(flat, Vector3(flat.x, base.y + TOP, flat.z), 0.05)
	var at: Vector3 = hit(top, Vector3(flat.x, base.y - 3.0, flat.z))
	return at if at.is_finite() else Vector3(flat.x, base.y, flat.z)


## Un mur sépare le corps de cet appui posé (il a tourné au coin).
func cut_off(planted: Vector3) -> bool:
	var eye: Vector3 = _body.global_position + Vector3.UP * LOOK_HEIGHT
	return hit(eye, Vector3(planted.x, maxf(eye.y, planted.y + 0.2), planted.z)).is_finite()


## Raccourcit et plie un membre pour qu'il reste du bon côté du mur. root, target, pole et end_dir : repère
## du corps. Rend [cible, pôle].
func fit(limb: int, root: Vector3, target: Vector3, end: Vector3, lengths: Vector2, pole: Vector3, delta: float) -> Array[Vector3]:
	var xf: Transform3D = _body.global_transform
	var from: Vector3 = xf * root
	var full: float = maxf(root.distance_to(target), 0.01)
	var free: float = clampf(from.distance_to(clip(from, xf * target, 0.36 if limb < 2 else 0.2)) / full, 0.05, 1.0)
	var rate: float = PULL_IN if free < _short[limb] else LET_GO
	_short[limb] = lerpf(_short[limb], free, 1.0 - exp(-rate * delta))
	var goal: Vector3 = root.lerp(target, minf(_short[limb], free))
	var best: Vector3 = pole
	var best_room: float = -1.0
	for option: Vector3 in [pole, Vector3(0.0, 1.0, pole.z), Vector3(-pole.x, 1.0, pole.z), Vector3(0.0, 0.6, 1.0), Vector3(0.0, 0.6, -1.0)] as Array[Vector3]:
		var room: float = _room(xf, root, goal - end, lengths, option)
		if room > best_room + 0.05:
			best = option
			best_room = room
		if room >= 1.0:
			break
	if _poles[limb] == Vector3.ZERO:
		_poles[limb] = best
	_poles[limb] = _poles[limb].lerp(best, 1.0 - exp(-18.0 * delta))
	return [goal, _poles[limb]]


## Part (0..1) du membre qui tient sans toucher un mur, plié de ce côté.
func _room(xf: Transform3D, root: Vector3, wrist: Vector3, lengths: Vector2, pole: Vector3) -> float:
	var a: Vector3 = xf * root
	var elbow: Vector3 = xf * MonsterIK.two_bone_ik(root, wrist, lengths.x, lengths.y, pole)
	var at: Vector3 = hit(a, elbow + (elbow - a).normalized() * SKIN)
	if at.is_finite():
		return 0.5 * clampf(a.distance_to(at) / lengths.x, 0.0, 1.0)
	return 1.0 if not hit(elbow, xf * wrist).is_finite() else 0.75
