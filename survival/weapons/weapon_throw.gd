class_name WeaponThrow
extends RefCounted
## Trajectoire d'un objet lancé (cloche sous la gravité), calculée par l'hôte, rejouée à l'identique
## par chaque machine pour l'affichage (position_at). S'arrête au premier obstacle (couche 1) ou
## au premier monstre rencontré.

const STEP := 1.0 / 30.0
const MAX_TIME := 4.0
## Marge ajoutée au rayon d'un monstre pour le toucher (m).
const HIT_MARGIN := 0.15

## Résultat : point d'arrivée, durée du vol (s), monstre touché (null : sol / mur / rien).
var landing: Vector3 = Vector3.ZERO
var time: float = 0.0
var monster: Node3D


static func gravity() -> float:
	return float(ProjectSettings.get_setting("physics/3d/default_gravity", 9.8))


## Position au temps t d'un objet parti de origin à la vitesse velocity.
static func position_at(origin: Vector3, velocity: Vector3, t: float) -> Vector3:
	return origin + velocity * t + Vector3.DOWN * (0.5 * gravity() * t * t)


## Vol depuis origin : premier monstre (parmi monsters) ou obstacle rencontré.
static func simulate(space: PhysicsDirectSpaceState3D, origin: Vector3, velocity: Vector3,
		exclude: Array[RID], monsters: Array[Node3D]) -> WeaponThrow:
	var r := WeaponThrow.new()
	var p: Vector3 = origin
	var t: float = 0.0
	while t < MAX_TIME:
		var nt: float = t + STEP
		var nxt: Vector3 = position_at(origin, velocity, nt)
		for m: Node3D in monsters:
			var c: Vector3 = MonsterTargets.center_of(m)
			var close: Vector3 = Geometry3D.get_closest_point_to_segment(c, p, nxt)
			if close.distance_to(c) < MonsterTargets.radius_of(m) + HIT_MARGIN:
				r.landing = close
				r.time = t + STEP * clampf(p.distance_to(close) / maxf(p.distance_to(nxt), 0.001), 0.0, 1.0)
				r.monster = m
				return r
		if space != null:
			var hit: Dictionary = space.intersect_ray(PhysicsRayQueryParameters3D.create(p, nxt, 1, exclude))
			if not hit.is_empty():
				var pos: Vector3 = hit[&"position"]
				r.landing = pos
				r.time = t + STEP * clampf(p.distance_to(pos) / maxf(p.distance_to(nxt), 0.001), 0.0, 1.0)
				r.monster = MonsterTargets.owner_monster(hit[&"collider"] as Node)
				return r
		p = nxt
		t = nt
	r.landing = p
	r.time = t
	return r
