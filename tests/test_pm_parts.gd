extends TestCase
## Pièces de détail et sculpt du corps soudé (phase 4) :
## - chaque pièce du registre se construit pour SEEDS_PER_PART graines où elle est demandée :
##   primitives ajoutées, os valides, pas de NaN, près du corps (bornes avant pièces gonflées),
##   maillage à part non vide et valide ;
## - choix : budget de détails respecté (pièce non structurelle = détail présent), groupes
##   exclusifs (épines OU plaques), dents sur toute tête à mâchoire, pièce signature construite ;
## - sculpt : budget d'éléments, orbites creusées sous les yeux de tête, bruit borné, champ fini,
##   coût du sculpt mesuré (affiché) ; repli historique : aucun creux maillé.

const SEEDS_PER_PART: int = 20
const SCAN_MAX: int = 900
const SELECTION_SEEDS: int = 200
const SCULPT_SEEDS: int = 30
const TIMING_SEEDS: int = 8
const Prim := PMBodySpec.Prim


func run(_tree: SceneTree) -> void:
	_registry()
	_parts_build()
	_selection()
	_sculpt()
	_sculpt_cost()
	_legacy()


func _phen(s: int) -> PMPhenotype:
	return PMPhenotypeBuilder.build(PMGenome.from_seed(s))


func _registry() -> void:
	var ids: Array[StringName] = []
	for part: PMPart in PMPartRegistry.make_all():
		check(part.id() != &"", "pièce sans identifiant")
		check(not ids.has(part.id()), "pièce en double : %s" % part.id())
		ids.append(part.id())
		if part.detail() != &"":
			check(PMDetails.is_known(part.detail()), "%s : détail inconnu %s" % [part.id(), part.detail()])
	# Chaque détail « pièce seule » de la phase 2 a sa pièce.
	var incarnated: PackedStringArray = PMPartRegistry.details()
	for d: String in PMDetails.PART_ONLY:
		check(incarnated.has(d), "détail %s sans pièce" % d)


func _parts_build() -> void:
	for part: PMPart in PMPartRegistry.make_all():
		var found: int = 0
		var s: int = 0
		while found < SEEDS_PER_PART and s < SCAN_MAX:
			var p: PMPhenotype = _phen(s)
			var pl: PMBodyPlanner = PMBodyPlanner.build_base(p)
			if PMPartRegistry.wanted(part, pl):
				found += 1
				var start: int = pl.spec.prims.size()
				PMPartRegistry.build_one(part, pl)
				_check_part(part, pl, start, s)
			s += 1
		print("  pièce %s : %d graines (sur %d parcourues)" % [part.id(), found, s])
		check(found >= SEEDS_PER_PART, "pièce %s : seulement %d graines" % [part.id(), found])


func _check_part(part: PMPart, pl: PMBodyPlanner, start: int, s: int) -> void:
	var spec: PMBodySpec = pl.spec
	var tag: String = "%s, graine %d" % [part.id(), s]
	var end: int = spec.prims.size()
	check(end > start, "%s : aucune primitive" % tag)
	check(spec.parts.get(part.id(), Vector2i(-1, -1)) == Vector2i(start, end), "%s : plage non notée" % tag)
	var margin: float = PMPart.TUNING.bounds_margin_scale * pl.p.scale + 0.1
	var box: AABB = spec.body_bounds.grow(margin)
	var buf := PMMeshBuilder.Buf.new()
	for i: int in range(start, end):
		var pr: Prim = spec.prims[i]
		for b: int in pr.seg_bones:
			if b < 0 or b >= spec.bone_count():
				check(false, "%s : os %d invalide" % [tag, b])
				return
		check(pr.blend_bone < spec.bone_count(), "%s : os secondaire invalide" % tag)
		for v: Vector3 in pr.points:
			if not v.is_finite() or not box.has_point(v):
				check(false, "%s : point %s hors du corps %s" % [tag, v, box])
				return
		for r: float in pr.radii:
			if is_nan(r) or r < 0.0:
				check(false, "%s : rayon %f" % [tag, r])
				return
		if pr.type == Prim.Type.TUBE:
			check(pr.seg_bones.size() == pr.points.size() - 1, "%s : os par segment" % tag)
		PMMeshBuilder.add_prim(buf, pr)
	check(buf.verts.size() > 0, "%s : maillage vide" % tag)
	for v: Vector3 in buf.verts:
		if not v.is_finite():
			check(false, "%s : sommet NaN" % tag)
			break
	for idx: int in buf.indices:
		if idx < 0 or idx >= buf.verts.size():
			check(false, "%s : indice hors limites" % tag)
			break


func _selection() -> void:
	var by_id: Dictionary[StringName, PMPart] = {}
	for part: PMPart in PMPartRegistry.make_all():
		by_id[part.id()] = part
	var incarnated: PackedStringArray = PMPartRegistry.details()
	var counts: Dictionary[StringName, int] = {}
	for s: int in SELECTION_SEEDS:
		var p: PMPhenotype = _phen(s)
		var spec: PMBodySpec = PMBodyPlanner.build(p)
		var tag: String = "graine %d (%s)" % [s, p.archetype_name()]
		var optional: int = 0
		for pid: StringName in spec.parts:
			counts[pid] = counts.get(pid, 0) + 1
			var part: PMPart = by_id[pid]
			if part.structural() or part.detail() == &"":
				continue
			optional += 1
			check(PMDetails.has_detail(p, part.detail()), "%s : pièce %s hors budget" % [tag, pid])
		check(optional <= 1 + PMDetails.BUDGET.max_secondary, "%s : %d pièces de détail" % [tag, optional])
		check(not (spec.parts.has(&"spines") and spec.parts.has(&"plates")), "%s : épines ET plaques" % tag)
		var has_jaw: bool = false
		for h: PMBodySpec.Head in spec.heads:
			has_jaw = has_jaw or not h.jaws.is_empty()
		if has_jaw:
			check(spec.parts.has(&"jaw_teeth"), "%s : tête sans dents" % tag)
		# Signature incarnée par une pièce : la pièce est construite si le corps s'y prête.
		if incarnated.has(String(p.signature_detail)):
			var built: bool = false
			for pid2: StringName in spec.parts:
				built = built or by_id[pid2].detail() == p.signature_detail
			var could: bool = false
			var pl: PMBodyPlanner = PMBodyPlanner.build_base(p)
			for part2: PMPart in PMPartRegistry.make_all():
				could = could or (part2.detail() == p.signature_detail and part2.fits(pl))
			check(built or not could, "%s : signature %s sans pièce" % [tag, p.signature_detail])
	print("  pièces construites sur %d graines : %s" % [SELECTION_SEEDS, counts])


func _sculpt() -> void:
	if not PMMeshTuning.shared().use_sdf():
		print("  sculpt : repli historique actif, test sauté")
		return
	var st: PMSculptTuning = PMSculptTuning.shared()
	var orbit_heads: int = 0
	for s: int in SCULPT_SEEDS:
		var p: PMPhenotype = _phen(s)
		var pl: PMBodyPlanner = PMBodyPlanner.build_base(p)
		PMPartRegistry.build_all(pl)
		var before: int = pl.spec.prims.size()
		var sc := PMSculpt.new()
		sc._run(pl)
		var tag: String = "graine %d (%s)" % [s, p.archetype_name()]
		check(sc.used <= st.elem_budget, "%s : %d éléments de sculpt" % [tag, sc.used])
		var subs: int = 0
		for i: int in range(before, pl.spec.prims.size()):
			var pr: Prim = pl.spec.prims[i]
			if pr.op == Prim.Op.SUBTRACT:
				subs += 1
			for v: Vector3 in pr.points:
				check(v.is_finite(), "%s : point de sculpt NaN" % tag)
		var head_eyes: bool = false
		for b: int in pl.eye_bones:
			head_eyes = head_eyes or pl.spec.kinds[b] == PMBodySpec.Kind.HEAD
		if head_eyes and st.level(p.archetype, &"orbits") > 0.0:
			check(subs > 0, "%s : yeux sans orbites" % tag)
			orbit_heads += 1
		var a: Vector2 = pl.spec.noise_amp
		check(a.is_finite() and a.x >= 0.0 and a.y >= 0.0, "%s : bruit %s" % [tag, a])
		var slope: float = a.x * 2.31 * pl.spec.noise_freq.x * (1.0 + 0.5 * pl.spec.noise_warp) \
				+ a.y * 2.31 * (pl.spec.noise_freq.y + 0.25 * pl.spec.noise_freq.x * pl.spec.noise_warp)
		check(slope <= st.noise_slope_max + 1e-3, "%s : pente du bruit %.2f" % [tag, slope])
		var f: PMSdfField = PMSdfField.from_spec(pl.spec, PMMeshTuning.shared())
		var all := PackedInt32Array()
		for i: int in f.elems.size():
			all.append(i)
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		for k: int in 20:
			var q: Vector3 = f.bounds.position + f.bounds.size * Vector3(rng.randf(), rng.randf(), rng.randf())
			check(is_finite(f.eval(q, all)), "%s : champ non fini" % tag)
	print("  sculpt : orbites sur %d graines à yeux de tête" % orbit_heads)


## Coût du sculpt : maillage complet avec et sans (affiché ; la cible globale est celle du banc
## de test_pm_sdf_mesh).
func _sculpt_cost() -> void:
	if not PMMeshTuning.shared().use_sdf():
		return
	var with_ms: float = 0.0
	var without_ms: float = 0.0
	for s: int in TIMING_SEEDS:
		var p: PMPhenotype = _phen(s)
		var plain: PMBodyPlanner = PMBodyPlanner.build_base(p)
		PMPartRegistry.build_all(plain)
		plain.spec.compute_bounds()
		var r0 := PMSdfMesher.Report.new()
		PMSdfMesher.build_report(plain.spec, PMMeshTuning.shared(), r0)
		var r1 := PMSdfMesher.Report.new()
		PMSdfMesher.build_report(PMBodyPlanner.build(p), PMMeshTuning.shared(), r1)
		without_ms += r0.total_ms
		with_ms += r1.total_ms
	print("  sculpt : maillage %.1f ms sans, %.1f ms avec (moyenne sur %d graines)" % [
			without_ms / float(TIMING_SEEDS), with_ms / float(TIMING_SEEDS), TIMING_SEEDS])


func _legacy() -> void:
	var lt := PMMeshTuning.new()
	lt.builder = PMMeshTuning.Builder.LEGACY
	PMMeshTuning.override(lt)
	for s: int in 10:
		var spec: PMBodySpec = PMBodyPlanner.build(_phen(s))
		var subs: int = 0
		for pr: Prim in spec.prims:
			if pr.op == Prim.Op.SUBTRACT:
				subs += 1
		check(subs == 0, "graine %d : creux sculptés en repli historique" % s)
		check(spec.noise_amp == Vector2.ZERO, "graine %d : bruit en repli historique" % s)
		var bufs: Array[PMMeshBuilder.Buf] = PMMeshBuilder.build_buffers(spec)
		check(bufs[0].verts.size() > 0, "graine %d : repli vide" % s)
	PMMeshTuning.override(null)
