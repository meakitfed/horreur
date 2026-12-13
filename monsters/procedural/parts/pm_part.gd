class_name PMPart
extends RefCounted
## Pièce de détail paramétrique (phase 4) : ajoute au PMBodySpec des primitives rigides, maillées à
## part (Prim.detached : jamais soudées), attachées à un os valide (dents, doigts, cornes, plaques...).
## Ajouter une pièce = parts/pm_part_<nom>.gd (extends PMPart) + 1 ligne dans PMPartRegistry.LIST.
## Choix (PMPartRegistry) : pièce structurelle (dents, mains, pieds) dès que le corps s'y prête ;
## sinon seulement si son détail est dans le budget de la phase 2 (PMDetails.has_detail).

const TUNING: PMPartTuning = preload("res://monsters/procedural/tuning/pm_part_tuning.tres")
const Prim := PMBodySpec.Prim
const K := PMBodySpec.Kind
## Masques de matière (UV2.y) : kératine / os, tissu, chair.
const KERATIN := 0.0
const TISSUE := 0.5
const FLESH := 1.0


## Contexte de construction d'une pièce.
class Ctx:
	var rng: RandomNumberGenerator
	## La pièce incarne le détail signature du monstre (plus grande, plus nombreuse).
	var signature: bool = false
	## Le détail de la pièce fait partie des détails retenus (signature ou secondaire).
	var present: bool = false
	## 1, TUNING.secondary_scale ou TUNING.signature_scale.
	var scale: float = 1.0


## Identifiant stable de la pièce.
func id() -> StringName:
	return &""


## Détail (PMDetails) incarné par la pièce ; vide : pièce purement structurelle.
func detail() -> StringName:
	return &""


## Structurelle : construite dès que le corps s'y prête, même sans son détail (qui l'amplifie).
func structural() -> bool:
	return false


## Pièces exclusives : une seule pièce d'un même groupe (non vide) est construite.
func group() -> StringName:
	return &""


## Poids dans le tirage du groupe.
func group_weight(_pl: PMBodyPlanner) -> float:
	return 1.0


## Le corps s'y prête (tête, bras, membres porteurs...).
func fits(_pl: PMBodyPlanner) -> bool:
	return true


## Ajoute les primitives de la pièce à pl.spec.
func build(_pl: PMBodyPlanner, _ctx: Ctx) -> void:
	pass


# --------------------------------------------------------------------------- aides

## Tube rigide le long d'un os (jamais soudé au corps).
static func rigid_tube(pl: PMBodyPlanner, bone: int, pts: PackedVector3Array, radii: PackedFloat32Array,
		col_a: Color, col_b: Color, mask: float, sides: int = 6, rings: int = 2) -> Prim:
	var bones := PackedInt32Array()
	for i: int in pts.size() - 1:
		bones.append(bone)
	var pr: Prim = pl.spec.add_tube(pts, radii, bones, col_a, col_b, sides, rings, mask)
	pr.detached = true
	return pr


## Ellipsoïde rigide (jamais soudé), éventuellement partagé à moitié avec un second os.
static func rigid_ellipsoid(pl: PMBodyPlanner, bone: int, center: Vector3, axes: Basis, col: Color,
		mask: float, blend_bone: int = -1) -> Prim:
	var pr: Prim = pl.spec.add_ellipsoid(bone, center, axes, col, 0, blend_bone, mask)
	pr.detached = true
	return pr


## Vecteur unitaire perpendiculaire à dir, le plus proche de hint.
static func perp(dir: Vector3, hint: Vector3) -> Vector3:
	var v: Vector3 = hint - dir * hint.dot(dir)
	if v.length_squared() < 1e-8:
		v = PMBodySpec.frame_for(dir).z
	return v.normalized()


## Petite variation (1 ± amount) tirée sur le flux de la pièce.
static func jitter(ctx: Ctx, amount: float) -> float:
	return 1.0 + ctx.rng.randf_range(-amount, amount)
