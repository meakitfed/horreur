extends TestCase
## Corps soudé (phase 3) : champ SDF + Surface Nets + poids de peau.
## - formes simples : sphère à la bonne distance, deux capsules soudées en une seule surface ;
## - monstres : maillage fermé (chaque arête partagée par un nombre pair de triangles, presque
##   toujours 2), orientation sortante, normales unitaires, poids (somme 1, ≤ 4 os, os valides),
##   occlusion et humidité dans [0, 1], déterminisme ;
## - banc de performance (PMMeshTuning, groupe « Banc ») : temps médian / max de la construction
##   complète (phénotype + corps + maillage + ArrayMesh, comme ProcMonster.prebuild) et triangles du
##   corps soudé sur bench_seeds graines. Si ce banc échoue après réglage : PMMeshTuning.builder =
##   LEGACY dans tuning/pm_mesh_tuning.tres (repli) et constat dans docs/monstres/AUDIT.md ;
## - bascule : le repli historique se construit encore.

const Prim := PMBodySpec.Prim


func run(_tree: SceneTree) -> void:
	var t: PMMeshTuning = PMMeshTuning.shared()
	_sphere(t)
	_two_capsules(t)
	_bench(t)
	_determinism(t)
	_legacy_switch()


func _sphere(t: PMMeshTuning) -> void:
	var spec := PMBodySpec.new()
	var bone: int = spec.add_bone("spine", PMBodySpec.Kind.SPINE, Vector3(0.0, 0.5, 0.0), Vector3(0.0, 1.0, 0.0), -1, 0.3, 0.3)
	spec.add_ellipsoid(bone, Vector3(0.0, 0.8, 0.0), Basis.from_scale(Vector3.ONE * 0.5), Color.WHITE)
	var r := PMSdfMesher.Report.new()
	var bufs: Array[PMMeshBuilder.Buf] = PMSdfMesher.build_report(spec, t, r)
	var worst: float = 0.0
	for v: Vector3 in bufs[0].verts:
		worst = maxf(worst, absf(v.distance_to(Vector3(0.0, 0.8, 0.0)) - 0.5))
	check(r.welded_triangles > 200, "sphère : %d triangles" % r.welded_triangles)
	check(worst < r.cell, "sphère : sommet à %.4f m de la surface (cellule %.4f)" % [worst, r.cell])
	_check_closed("sphère", bufs[0], r)
	_check_outward("sphère", bufs[0], r)


## Deux capsules qui se croisent : une seule surface fermée (pas de faces internes).
func _two_capsules(t: PMMeshTuning) -> void:
	var spec := PMBodySpec.new()
	var b0: int = spec.add_bone("spine", PMBodySpec.Kind.SPINE, Vector3(-0.5, 0.5, 0.0), Vector3(0.5, 0.5, 0.0), -1, 0.2, 0.2)
	var b1: int = spec.add_bone("leg", PMBodySpec.Kind.LEG, Vector3(0.0, 0.5, 0.0), Vector3(0.0, 0.0, 0.3), b0, 0.12, 0.1)
	spec.add_tube(PackedVector3Array([Vector3(-0.5, 0.5, 0.0), Vector3(0.5, 0.5, 0.0)]), PackedFloat32Array([0.2, 0.2]),
			PackedInt32Array([b0]), Color.WHITE, Color.WHITE)
	spec.add_tube(PackedVector3Array([Vector3(0.0, 0.5, 0.0), Vector3(0.0, 0.1, 0.3)]), PackedFloat32Array([0.12, 0.1]),
			PackedInt32Array([b1]), Color.RED, Color.RED)
	var r := PMSdfMesher.Report.new()
	var bufs: Array[PMMeshBuilder.Buf] = PMSdfMesher.build_report(spec, t, r)
	_check_closed("capsules", bufs[0], r)
	_check_outward("capsules", bufs[0], r)
	_check_weights("capsules", bufs[0], spec)
	# Aucun sommet à l'intérieur de la capsule horizontale (pas de face interne au croisement).
	var inner: int = 0
	for i: int in r.welded_vertices:
		var v: Vector3 = bufs[0].verts[i]
		var dx: float = clampf(v.x, -0.5, 0.5)
		if v.distance_to(Vector3(dx, 0.5, 0.0)) < 0.2 - 2.0 * r.cell:
			inner += 1
	check(inner == 0, "capsules : %d sommets à l'intérieur du corps" % inner)


func _bench(t: PMMeshTuning) -> void:
	var times := PackedFloat32Array()
	var tris := PackedInt32Array()
	var sum := PMSdfMesher.Report.new()
	for s: int in t.bench_seeds:
		var t0: int = Time.get_ticks_usec()
		var p: PMPhenotype = PMPhenotypeBuilder.build(PMGenome.from_seed(s))
		var spec: PMBodySpec = PMBodyPlanner.build(p)
		var r := PMSdfMesher.Report.new()
		var bufs: Array[PMMeshBuilder.Buf] = PMSdfMesher.build_report(spec, t, r)
		var tag: String = "graine %d (%s)" % [s, p.archetype_name()]
		# Contrôles avant from_buffers (qui peut compléter une surface vide).
		_check_closed(tag, bufs[0], r)
		_check_outward(tag, bufs[0], r)
		_check_weights(tag, bufs[0], spec)
		_check_attributes(tag, bufs[0])
		var mesh: ArrayMesh = PMMeshBuilder.from_buffers(bufs)
		times.append(float(Time.get_ticks_usec() - t0) / 1000.0)
		tris.append(r.welded_triangles)
		check(mesh.get_surface_count() == 2, "%s : %d surfaces" % [tag, mesh.get_surface_count()])
		check((mesh.surface_get_format(0) & Mesh.ARRAY_FORMAT_CUSTOM0) != 0, "%s : pas d'humidité CUSTOM0" % tag)
		sum.field_ms += r.field_ms
		sum.nets_ms += r.nets_ms
		sum.skin_ms += r.skin_ms
		sum.evals += r.evals
		sum.cell += r.cell
		sum.pieces += r.pieces
	var n: float = float(maxi(t.bench_seeds, 1))
	var sorted_t: PackedFloat32Array = times.duplicate()
	sorted_t.sort()
	var sorted_k: PackedInt32Array = tris.duplicate()
	sorted_k.sort()
	var median: float = sorted_t[sorted_t.size() / 2]
	var worst: float = sorted_t[sorted_t.size() - 1]
	print("  banc corps soudé (%d graines) : médiane %.1f ms, max %.1f ms (cibles %.0f / %.0f)" % [
			t.bench_seeds, median, worst, t.bench_median_ms, t.bench_max_ms])
	print("  triangles soudés : min %d, médiane %d, max %d (cible %d-%d)" % [sorted_k[0],
			sorted_k[sorted_k.size() / 2], sorted_k[sorted_k.size() - 1], t.bench_triangles_min, t.bench_triangles_max])
	print("  moyenne : champ %.1f ms, grille %.1f ms, peau %.1f ms, %d évaluations, cellule %.1f mm, %.1f pièces" % [
			sum.field_ms / n, sum.nets_ms / n, sum.skin_ms / n, int(float(sum.evals) / n), sum.cell / n * 1000.0,
			float(sum.pieces) / n])
	check(median < t.bench_median_ms, "banc : médiane %.1f ms ≥ %.0f ms" % [median, t.bench_median_ms])
	check(worst < t.bench_max_ms, "banc : max %.1f ms ≥ %.0f ms" % [worst, t.bench_max_ms])
	var k_med: int = sorted_k[sorted_k.size() / 2]
	check(k_med >= t.bench_triangles_min and k_med <= t.bench_triangles_max,
			"banc : %d triangles médians hors de %d-%d" % [k_med, t.bench_triangles_min, t.bench_triangles_max])


## Chaque arête du corps soudé est partagée par un nombre pair de triangles (pas de bord) ;
## les arêtes non manifold (4 triangles et plus, nappes fines dans une même cellule) restent rares.
func _check_closed(tag: String, buf: PMMeshBuilder.Buf, r: PMSdfMesher.Report) -> void:
	var count: Dictionary[int, int] = {}
	var n: int = maxi(r.welded_vertices, 1)
	for i: int in range(0, r.welded_triangles * 3, 3):
		for j: int in 3:
			var a: int = buf.indices[i + j]
			var b: int = buf.indices[i + (j + 1) % 3]
			var key: int = mini(a, b) * n + maxi(a, b)
			count[key] = count.get(key, 0) + 1
	var odd: int = 0
	var multi: int = 0
	for c: int in count.values():
		if c % 2 == 1:
			odd += 1
		elif c > 2:
			multi += 1
	check(odd == 0, "%s : %d arêtes de bord (maillage ouvert)" % [tag, odd])
	check(float(multi) <= 0.01 * float(maxi(count.size(), 1)), "%s : %d arêtes non manifold sur %d" % [tag, multi, count.size()])
	for i: int in range(0, r.welded_triangles * 3):
		var idx: int = buf.indices[i]
		if idx < 0 or idx >= r.welded_vertices:
			check(false, "%s : indice %d hors du corps soudé" % [tag, idx])
			return


## Faces avant de Godot (horaire vu de l'extérieur) : (c - a) × (b - a) va dans le sens des normales.
func _check_outward(tag: String, buf: PMMeshBuilder.Buf, r: PMSdfMesher.Report) -> void:
	var bad: int = 0
	for i: int in range(0, r.welded_triangles * 3, 3):
		var ia: int = buf.indices[i]
		var ib: int = buf.indices[i + 1]
		var ic: int = buf.indices[i + 2]
		var fn: Vector3 = (buf.verts[ic] - buf.verts[ia]).cross(buf.verts[ib] - buf.verts[ia])
		if fn.dot(buf.normals[ia] + buf.normals[ib] + buf.normals[ic]) < 0.0:
			bad += 1
	check(bad <= maxi(r.welded_triangles / 100, 1), "%s : %d triangles retournés sur %d" % [tag, bad, r.welded_triangles])


func _check_weights(tag: String, buf: PMMeshBuilder.Buf, spec: PMBodySpec) -> void:
	var nv: int = buf.verts.size()
	if buf.bones.size() != nv * 4 or buf.weights.size() != nv * 4:
		check(false, "%s : %d os / %d poids pour %d sommets (4 par sommet attendus)" % [tag, buf.bones.size(), buf.weights.size(), nv])
		return
	for v: int in nv:
		var s: float = 0.0
		for k: int in 4:
			var w: float = buf.weights[v * 4 + k]
			var b: int = buf.bones[v * 4 + k]
			s += w
			if w < 0.0 or b < 0 or b >= spec.bone_count():
				check(false, "%s : sommet %d, os %d poids %.3f invalide" % [tag, v, b, w])
				return
		if absf(s - 1.0) > 1e-4:
			check(false, "%s : sommet %d, somme des poids %.5f" % [tag, v, s])
			return


func _check_attributes(tag: String, buf: PMMeshBuilder.Buf) -> void:
	check(buf.custom0.size() == buf.verts.size(), "%s : humidité %d / %d sommets" % [tag, buf.custom0.size(), buf.verts.size()])
	for i: int in buf.verts.size():
		var nl: float = buf.normals[i].length()
		var ao: float = buf.colors[i].a
		var m: float = buf.uv2[i].y
		if not buf.verts[i].is_finite() or absf(nl - 1.0) > 1e-3 or ao < 0.0 or ao > 1.0 or m < 0.0 or m > 1.0:
			check(false, "%s : sommet %d invalide (normale %.4f, occlusion %.3f, masque %.3f)" % [tag, i, nl, ao, m])
			return
	for w: float in buf.custom0:
		if w < 0.0 or w > 1.0:
			check(false, "%s : humidité %.3f hors de [0, 1]" % [tag, w])
			return


func _determinism(t: PMMeshTuning) -> void:
	for s: int in [7, 4242]:
		var a: Array[PMMeshBuilder.Buf] = PMSdfMesher.build_report(PMBodyPlanner.build(PMPhenotypeBuilder.build(PMGenome.from_seed(s))), t, PMSdfMesher.Report.new())
		var b: Array[PMMeshBuilder.Buf] = PMSdfMesher.build_report(PMBodyPlanner.build(PMPhenotypeBuilder.build(PMGenome.from_seed(s))), t, PMSdfMesher.Report.new())
		check(a[0].verts == b[0].verts and a[0].weights == b[0].weights and a[0].colors == b[0].colors,
				"graine %d : corps soudé non déterministe" % s)


## Bascule PMMeshTuning.builder : le repli historique reste disponible.
func _legacy_switch() -> void:
	var legacy := PMMeshTuning.new()
	legacy.builder = PMMeshTuning.Builder.LEGACY
	PMMeshTuning.override(legacy)
	var spec: PMBodySpec = PMBodyPlanner.build(PMPhenotypeBuilder.build(PMGenome.from_seed(11)))
	var bufs: Array[PMMeshBuilder.Buf] = PMMeshBuilder.build_buffers(spec)
	check(not bufs[0].has_wet and bufs[0].verts.size() > 200, "repli : tampons inattendus (%d sommets)" % bufs[0].verts.size())
	var sdf := PMMeshTuning.new()
	sdf.builder = PMMeshTuning.Builder.SDF
	PMMeshTuning.override(sdf)
	bufs = PMMeshBuilder.build_buffers(spec)
	check(bufs[0].has_wet, "bascule SDF sans effet")
	PMMeshTuning.override(null)
