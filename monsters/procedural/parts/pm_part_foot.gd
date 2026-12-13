extends PMPart
## Pied de marche au bout des membres porteurs, trois styles :
## - griffe de marche (pattes d'araignée / mille-pattes, extrémité verticale) : crochet + ergot ;
## - sabot fendu (bipède ou quadrupède à griffes courtes, parfois) ;
## - orteils griffus posés à plat (sinon) ; rampant : mains-pieds à 5 doigts écartés.
## Structurelle, sans détail : construite dès qu'un membre porte le corps.

const HAND := preload("res://monsters/procedural/parts/pm_part_hand.gd")
const P := PMGeneTable.Plan


func id() -> StringName:
	return &"foot"


func structural() -> bool:
	return true


func fits(pl: PMBodyPlanner) -> bool:
	for limb: PMBodySpec.Limb in pl.spec.limbs:
		if limb.walking:
			return true
	return false


func build(pl: PMBodyPlanner, ctx: PMPart.Ctx) -> void:
	var p: PMPhenotype = pl.p
	var hoof_ok: bool = (p.plan == P.BIPED or p.plan == P.QUADRUPED) and p.claws < TUNING.hoof_claws_max
	var hoof: bool = hoof_ok and ctx.rng.randf() < TUNING.hoof_chance
	var toes: int = ctx.rng.randi_range(TUNING.toes_min, TUNING.toes_max)
	for limb: PMBodySpec.Limb in pl.spec.limbs:
		if not limb.walking:
			continue
		if limb.foot_down:
			_tarsal_claw(pl, limb)
		elif hoof:
			_hoof(pl, limb)
		elif p.plan == P.CRAWLER:
			_toes(pl, ctx, limb, 5, 1.4)
		else:
			_toes(pl, ctx, limb, toes, 1.0)


## Direction du pied à plat (horizontale), vers l'avant par défaut.
static func _foot_dir(spec: PMBodySpec, b: int) -> Vector3:
	var d: Vector3 = spec.tails_pos[b] - spec.heads_pos[b]
	d.y = 0.0
	return d.normalized() if d.length_squared() > 1e-6 else Vector3.BACK


func _toes(pl: PMBodyPlanner, ctx: PMPart.Ctx, limb: PMBodySpec.Limb, count: int, stretch: float) -> void:
	var spec: PMBodySpec = pl.spec
	var b: int = limb.bones[2]
	var toe: Vector3 = spec.tails_pos[b]
	var fwd: Vector3 = _foot_dir(spec, b)
	var across: Vector3 = fwd.cross(Vector3.UP).normalized()
	var fr: float = limb.thick * TUNING.finger_radius * 1.2
	var l: float = limb.lengths[2] * TUNING.toe_len * stretch
	var claw_len: float = (TUNING.claw_len_min + pl.p.claws * TUNING.claw_len_claws) * pl.p.scale
	var nail: Color = pl.claw
	for i: int in count:
		var u: float = (float(i) - float(count - 1) * 0.5) / maxf(float(count - 1), 1.0)
		var base: Vector3 = toe - fwd * l * 0.3 + across * u * limb.thick * 0.9
		base.y = fr * 1.2
		var dir: Vector3 = (fwd + across * u * 0.5).normalized()
		HAND.finger(pl, ctx, b, base, dir, Vector3.DOWN, l * (1.0 - absf(u) * 0.25) * jitter(ctx, 0.1),
				fr, 0.5, claw_len, nail)


func _hoof(pl: PMBodyPlanner, limb: PMBodySpec.Limb) -> void:
	var spec: PMBodySpec = pl.spec
	var b: int = limb.bones[2]
	var toe: Vector3 = spec.tails_pos[b]
	var fwd: Vector3 = _foot_dir(spec, b)
	var across: Vector3 = fwd.cross(Vector3.UP).normalized()
	var t: float = limb.thick
	var col: Color = pl.claw.lerp(pl.horn, 0.25)
	for side: float in [-1.0, 1.0]:
		var c: Vector3 = toe - fwd * t * 0.2 + across * side * t * 0.27
		c.y = t * 0.42
		var axes := Basis(across * t * 0.26, Vector3.UP * t * 0.42, fwd * t * 0.55)
		rigid_ellipsoid(pl, b, c, axes, col, KERATIN)
	# Couronne du sabot : bourrelet de chair au-dessus de la corne.
	var crown: Vector3 = toe - fwd * t * 0.2 + Vector3.UP * t * 0.8
	rigid_ellipsoid(pl, b, crown, Basis(across * t * 0.62, Vector3.UP * t * 0.22, fwd * t * 0.6), pl.skin.lerp(pl.dark, 0.3), FLESH)


func _tarsal_claw(pl: PMBodyPlanner, limb: PMBodySpec.Limb) -> void:
	var spec: PMBodySpec = pl.spec
	var b: int = limb.bones[2]
	var toe: Vector3 = spec.tails_pos[b]
	var out := Vector3(toe.x, 0.0, toe.z)
	out = out.normalized() if out.length_squared() > 1e-6 else Vector3.BACK
	var t: float = limb.thick
	var reach: float = (TUNING.claw_len_min + pl.p.claws * TUNING.claw_len_claws) * pl.p.scale * 0.8 + t
	var pts := PackedVector3Array([toe + Vector3.UP * reach * 0.9, toe + Vector3.UP * reach * 0.35 + out * reach * 0.25,
			Vector3(toe.x, 0.0, toe.z) + out * reach * 0.1])
	rigid_tube(pl, b, pts, PackedFloat32Array([t * 0.4, t * 0.28, 0.0]), pl.claw, pl.claw.lightened(0.1), KERATIN, 6, 3)
	# Ergot vers l'arrière.
	var spur: Vector3 = toe + Vector3.UP * reach * 0.6
	rigid_tube(pl, b, PackedVector3Array([spur, spur - out * reach * 0.3 + Vector3.UP * reach * 0.1]),
			PackedFloat32Array([t * 0.18, 0.0]), pl.claw, pl.claw, KERATIN, 5, 2)
