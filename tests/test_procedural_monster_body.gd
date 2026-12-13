extends TestCase
## Monstres procéduraux : corps et maillage (temps, cohérence, déterminisme), avec le constructeur
## choisi par PMMeshTuning.builder : 220 graines en repli historique, bench_seeds graines en corps
## soudé (plus lent ; le banc de performance détaillé est dans test_pm_sdf_mesh).

const SEEDS_LEGACY: int = 220
## Temps moyen admis (ms) avec le repli historique.
const LEGACY_AVG_MS: float = 60.0


func run(_tree: SceneTree) -> void:
	var t: PMMeshTuning = PMMeshTuning.shared()
	var seeds: int = t.bench_seeds if t.use_sdf() else SEEDS_LEGACY
	var limit_ms: float = t.bench_max_ms if t.use_sdf() else LEGACY_AVG_MS
	var total_us: int = 0
	var max_us: int = 0
	var total_verts: int = 0
	for s: int in seeds:
		var t0: int = Time.get_ticks_usec()
		var p: PMPhenotype = PMPhenotypeBuilder.build(PMGenome.from_seed(s))
		var spec: PMBodySpec = PMBodyPlanner.build(p)
		var bufs: Array[PMMeshBuilder.Buf] = PMMeshBuilder.build_buffers(spec)
		var us: int = Time.get_ticks_usec() - t0
		total_us += us
		max_us = maxi(max_us, us)
		total_verts += bufs[0].verts.size() + bufs[1].verts.size()
		_check_body(s, p, spec, bufs)
	var avg_ms: float = float(total_us) / float(seeds) / 1000.0
	print("  génome + corps + maillage (%s) : %.2f ms en moyenne, %.1f ms au pire, %d sommets en moyenne" % [
			"corps soudé" if t.use_sdf() else "repli", avg_ms, float(max_us) / 1000.0, total_verts / seeds])
	check(avg_ms < limit_ms, "génération trop lente : %.1f ms en moyenne" % avg_ms)
	_determinism()
	_array_mesh()


func _check_body(s: int, p: PMPhenotype, spec: PMBodySpec, bufs: Array[PMMeshBuilder.Buf]) -> void:
	var tag: String = "graine %d (%s)" % [s, p.plan_name()]
	check(spec.bone_count() > 0 and spec.bone_count() < 256, "%s : %d os" % [tag, spec.bone_count()])
	check(bufs[0].verts.size() > 200 and bufs[0].verts.size() < 80000, "%s : %d sommets" % [tag, bufs[0].verts.size()])
	var b: AABB = spec.bounds
	var tol: float = 0.08 * p.scale + 0.02
	var low: float = 0.0
	var low_bone: int = 0
	for i: int in bufs[0].verts.size():
		if bufs[0].verts[i].y < low:
			low = bufs[0].verts[i].y
			low_bone = bufs[0].bones[i * 4]
	check(low > -tol, "%s : sous le sol (%.2f, os %s)" % [tag, low, spec.names[low_bone]])
	check(b.size.y > 0.12 and b.size.y < 7.0, "%s : hauteur %.2f" % [tag, b.size.y])
	check(b.size.x < 9.0 and b.size.z < 9.0, "%s : emprise %.1f x %.1f" % [tag, b.size.x, b.size.z])
	for limb: PMBodySpec.Limb in spec.limbs:
		if not limb.walking:
			continue
		var toe: Vector3 = spec.tails_pos[limb.bones[2]]
		check(absf(toe.y) < 0.03 and absf(limb.home.y) < 1e-4, "%s : pied hors sol (%.3f)" % [tag, toe.y])
		var reach: float = limb.lengths[0] + limb.lengths[1]
		var hip: Vector3 = spec.heads_pos[limb.bones[0]]
		var ankle: Vector3 = spec.heads_pos[limb.bones[2]]
		check(hip.distance_to(ankle) <= reach * 1.001, "%s : jambe étirée" % tag)
	for v: Vector3 in bufs[0].verts:
		if not v.is_finite():
			check(false, "%s : sommet NaN" % tag)
			break
	var n: int = bufs[0].verts.size()
	for i: int in bufs[0].indices:
		if i < 0 or i >= n:
			check(false, "%s : indice hors limites" % tag)
			break
	for bone: int in bufs[0].bones:
		if bone >= spec.bone_count():
			check(false, "%s : os hors limites" % tag)
			break


func _determinism() -> void:
	for s: int in [3, 99, 5150]:
		var a: Array[PMMeshBuilder.Buf] = PMMeshBuilder.build_buffers(PMBodyPlanner.build(PMPhenotypeBuilder.build(PMGenome.from_seed(s))))
		var b: Array[PMMeshBuilder.Buf] = PMMeshBuilder.build_buffers(PMBodyPlanner.build(PMPhenotypeBuilder.build(PMGenome.from_seed(s))))
		check(a[0].verts == b[0].verts and a[1].verts == b[1].verts, "graine %d : maillage non déterministe" % s)


func _array_mesh() -> void:
	var t0: int = Time.get_ticks_usec()
	for s: int in 20:
		var p: PMPhenotype = PMPhenotypeBuilder.build(PMGenome.from_seed(1000 + s))
		var mesh: ArrayMesh = PMMeshBuilder.build(PMBodyPlanner.build(p))
		check(mesh.get_surface_count() == 2, "graine %d : %d surfaces" % [1000 + s, mesh.get_surface_count()])
	print("  ArrayMesh complet : %.2f ms en moyenne" % (float(Time.get_ticks_usec() - t0) / 20000.0))
