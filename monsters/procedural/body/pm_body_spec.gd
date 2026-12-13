class_name PMBodySpec
extends RefCounted
## Corps au repos d'un monstre procédural : os (tous racines du Skeleton3D, définis par tête/queue
## en espace squelette : sol en y = 0, avant vers +Z), membres, têtes, chaînes et primitives de
## maillage. Données pures produites par PMBodyPlanner, consommées par PMMeshBuilder et PMAnimator.

enum Kind { SPINE, NECK, HEAD, JAW, LEG, ARM, TAIL, TENTACLE, MOUTH, POD, DRAG, STALK }


class Limb:
	## Os : [haut, bas, extrémité (pied ou main)].
	var bones: PackedInt32Array = []
	var lengths: PackedFloat32Array = []
	var anchor: int = -1          ## os de colonne qui porte le membre
	var side: float = 1.0         ## -1 gauche, +1 droite, 0 centre
	var walking: bool = false     ## porte le corps (pas plantés)
	var home: Vector3             ## point d'appui au repos (sol) ou position de main au repos
	var pole: Vector3             ## direction du genou / coude au repos
	var group: int = 0            ## groupe de pas (alternance)
	var phase: float = 0.0        ## décalage de balancier (bras)
	var foot_down: bool = false   ## pied d'araignée : extrémité verticale vers le sol
	var thick: float = 0.05


class Head:
	var neck: PackedInt32Array = []
	var head: int = -1
	var jaws: PackedInt32Array = []
	var jaw_axes: PackedVector3Array = []  ## axe de charnière (espace squelette, repos)
	var anchor: int = -1
	var index: int = 0


class Chain:
	var bones: PackedInt32Array = []
	var anchor: int = -1
	var kind: int = Kind.TAIL
	var amplitude: float = 0.3
	var frequency: float = 1.0
	var phase: float = 0.0
	var ground_clamp: bool = true


class Prim:
	enum Type { TUBE, ELLIPSOID }
	enum Op { UNION, SUBTRACT }
	var type: int = Type.TUBE
	var surface: int = 0                 ## 0 peau, 1 yeux (émissifs)
	var points: PackedVector3Array = []  ## tube : points de passage ; ellipsoïde : [centre]
	var radii: PackedFloat32Array = []   ## tube : rayon par point
	var seg_bones: PackedInt32Array = [] ## tube : os de chaque segment ; ellipsoïde : [os]
	var blend_bone: int = -1             ## ellipsoïde : os secondaire (poids 0.5)
	var axes: Basis = Basis()            ## ellipsoïde : axes déjà multipliés par les rayons
	var ellipse: Vector2 = Vector2.ONE
	var up: Vector3 = Vector3.UP         ## orientation de départ des anneaux du tube
	var color_a: Color = Color.WHITE
	var color_b: Color = Color.WHITE
	var mask: float = 1.0                ## 1 chair, 0 kératine / os / tissu
	var sides: int = 10
	var rings: int = 4                   ## anneaux par segment
	var cap_start: bool = true
	var cap_end: bool = true
	## Corps soudé (PMSdfField) : opération sur le champ (union douce ou soustraction douce :
	## orbites, plaies, ventre creux…) et rayon de raccord imposé (< 0 : automatique, PMMeshTuning).
	var op: int = Op.UNION
	var blend: float = -1.0
	## true : jamais soudé, toujours maillé à part (rigide) même si la primitive est épaisse.
	var detached: bool = false
	## true : toujours soudé même si plus fin que la grille (sculpt : côtes, arcade, sillons).
	var weld: bool = false
	## Sous-segments Catmull-Rom dans la SDF (0 : PMMeshTuning.tube_subdivisions). 1 = bon marché.
	var subdivisions: int = 0


var names: PackedStringArray = []
var heads_pos: PackedVector3Array = []
var tails_pos: PackedVector3Array = []
var parents: PackedInt32Array = []
var kinds: PackedInt32Array = []
var radius_a: PackedFloat32Array = []
var radius_b: PackedFloat32Array = []

var spine: PackedInt32Array = []
var limbs: Array[Limb] = []
var heads: Array[Head] = []
var chains: Array[Chain] = []
var mouths: PackedInt32Array = []
var pods: PackedInt32Array = []
var prims: Array[Prim] = []
var hip_height: float = 1.0
## Forme réelle de la peau autour de certains os (crâne, tronc) : profil de rayon et ellipse.
var bone_profile: Dictionary = {}
var bone_ellipse: Dictionary = {}
var bounds: AABB = AABB()
## Corps avant les pièces de détail (phase 4) : sert à vérifier qu'une pièce reste près du corps.
var body_bounds: AABB = AABB()
## Pièces de détail construites (PMPartRegistry) : id -> Vector2i(première primitive, fin exclue).
var parts: Dictionary[StringName, Vector2i] = {}
## Bruit de déplacement du corps soudé (PMSculpt -> PMSdfField) : amplitudes (grande, fine) en m,
## fréquences angulaires (rad/m), déformation du domaine (rad) et décalage propre à la graine.
var noise_amp: Vector2 = Vector2.ZERO
var noise_freq: Vector2 = Vector2.ZERO
var noise_warp: float = 0.0
var noise_offset: Vector3 = Vector3.ZERO


func bone_count() -> int:
	return names.size()


func add_bone(bone_name: String, kind: int, head: Vector3, tail: Vector3, parent: int, ra: float, rb: float) -> int:
	names.append("%s_%d" % [bone_name, names.size()])
	kinds.append(kind)
	heads_pos.append(head)
	if head.distance_squared_to(tail) < 1e-8:
		tail = head + Vector3.UP * 0.01
	tails_pos.append(tail)
	parents.append(parent)
	radius_a.append(ra)
	radius_b.append(rb)
	return names.size() - 1


func bone_dir(bone: int) -> Vector3:
	return (tails_pos[bone] - heads_pos[bone]).normalized()


func bone_len(bone: int) -> float:
	return heads_pos[bone].distance_to(tails_pos[bone])


## Repère d'os : Y le long de l'os, Z côté « dos » (vers le haut si possible), X sur le côté.
static func frame_for(dir: Vector3, hint: Vector3 = Vector3.UP) -> Basis:
	var y: Vector3 = dir.normalized()
	var z: Vector3 = hint - y * hint.dot(y)
	if z.length_squared() < 1e-6:
		z = Vector3.BACK - y * y.z
		if z.length_squared() < 1e-6:
			z = Vector3.RIGHT
	z = z.normalized()
	return Basis(y.cross(z), y, z)


func bone_frame(bone: int) -> Basis:
	var d: Vector3 = bone_dir(bone)
	var hint: Vector3 = Vector3.UP if absf(d.y) < 0.85 else Vector3.BACK * signf(-d.y + 0.001)
	return frame_for(d, hint)


## Point sur la peau d'un os : t le long (0..1), theta autour (0 = dos, +PI/2 = côté +X).
## Retourne [position, normale].
func surface_point(bone: int, t: float, theta: float, lift: float = 0.0) -> Array[Vector3]:
	var f: Basis = bone_frame(bone)
	var c: Vector3 = heads_pos[bone].lerp(tails_pos[bone], t)
	var r: float = lerpf(radius_a[bone], radius_b[bone], t)
	if bone_profile.has(bone):
		r = PMBodyPlanner._profile(t, bone_profile[bone])
	var e: Vector2 = bone_ellipse.get(bone, Vector2.ONE)
	var off: Vector3 = f.x * sin(theta) * e.x + f.z * cos(theta) * e.y
	var n: Vector3 = (f.x * sin(theta) / e.x + f.z * cos(theta) / e.y).normalized()
	return [c + off * r * (1.0 + lift), n]


# --------------------------------------------------------------------------- primitives

func add_tube(points: PackedVector3Array, radii: PackedFloat32Array, seg_bones: PackedInt32Array,
		col_a: Color, col_b: Color, sides: int = 10, rings: int = 4, mask: float = 1.0) -> Prim:
	var pr := Prim.new()
	pr.type = Prim.Type.TUBE
	pr.points = points
	pr.radii = radii
	pr.seg_bones = seg_bones
	pr.color_a = col_a
	pr.color_b = col_b
	pr.sides = sides
	pr.rings = rings
	pr.mask = mask
	prims.append(pr)
	return pr


## Tube rigide le long d'un os unique (corne, griffe, dent : rayon final 0 = pointe).
func add_spike(bone: int, base: Vector3, tip: Vector3, radius: float, col: Color, curve: Vector3 = Vector3.ZERO) -> Prim:
	var mid: Vector3 = base.lerp(tip, 0.5) + curve
	return add_tube(PackedVector3Array([base, mid, tip]), PackedFloat32Array([radius, radius * 0.55, 0.0]),
			PackedInt32Array([bone, bone]), col, col.lightened(0.15), 6, 2, 0.0)


func add_ellipsoid(bone: int, center: Vector3, axes: Basis, col: Color, surface: int = 0,
		blend_bone: int = -1, mask: float = 1.0) -> Prim:
	var pr := Prim.new()
	pr.type = Prim.Type.ELLIPSOID
	pr.points = PackedVector3Array([center])
	pr.seg_bones = PackedInt32Array([bone])
	pr.blend_bone = blend_bone
	pr.axes = axes
	pr.color_a = col
	pr.color_b = col
	pr.surface = surface
	pr.mask = mask
	prims.append(pr)
	return pr


func compute_bounds() -> void:
	var first: bool = true
	for pr: Prim in prims:
		for i: int in pr.points.size():
			var r: float = pr.radii[i] if pr.type == Prim.Type.TUBE else pr.axes.get_scale().length()
			var box := AABB(pr.points[i] - Vector3.ONE * r, Vector3.ONE * r * 2.0)
			bounds = box if first else bounds.merge(box)
			first = false
