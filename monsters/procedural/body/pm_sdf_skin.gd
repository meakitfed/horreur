class_name PMSdfSkin
extends RefCounted
## Attributs des sommets du corps soudé (phase 3), écrits dans un PMMeshBuilder.Buf :
## - poids de peau à 4 os : chaque élément du champ proche pèse selon son écart à l'élément dominant
##   (lissé sur weight_spread), cumulé par os, 4 plus forts gardés, normalisés (somme = 1) ;
## - teinte (COLOR.rgb), masque chair/kératine (UV2.y) et humidité locale (CUSTOM0.x) mêlés pareil ;
## - occlusion de cavité (COLOR.a) : quelques échantillons du champ le long de la normale.
## Position de repos dans UV / UV2.x (Buf.add_skinned), comme le constructeur historique.

const MAX_BONES := 4


static func write(sn: PMSurfaceNets, f: PMSdfField, t: PMMeshTuning, buf: PMMeshBuilder.Buf) -> void:
	var spread_min: float = t.weight_spread_min_cells * sn.h
	var ao_step: float = t.ao_step_cells * sn.h
	var dists := PackedFloat32Array()
	var bl := PackedInt32Array()
	var bw := PackedFloat32Array()
	var bones := PackedInt32Array()
	bones.resize(MAX_BONES)
	var weights := PackedFloat32Array()
	weights.resize(MAX_BONES)
	for v: int in sn.positions.size():
		var p: Vector3 = sn.positions[v]
		var n: Vector3 = sn.normals[v]
		var list: PackedInt32Array = sn.list_of_vertex(v)
		dists.resize(list.size())
		var dmin: float = PMSdfField.FAR
		for j: int in list.size():
			var e: PMSdfField.Elem = f.elems[list[j]]
			if e.op != PMBodySpec.Prim.Op.UNION:
				dists[j] = PMSdfField.FAR
				continue
			dists[j] = f.dist(e, p)
			dmin = minf(dmin, dists[j])
		bl.clear()
		bw.clear()
		var col := Color(0.0, 0.0, 0.0, 0.0)
		var mask: float = 0.0
		var wet: float = 0.0
		var wsum: float = 0.0
		for j: int in list.size():
			if dists[j] >= PMSdfField.FAR:
				continue
			var e: PMSdfField.Elem = f.elems[list[j]]
			var spread: float = maxf(t.weight_spread_ratio * e.k, spread_min)
			var w: float = 1.0 - clampf((dists[j] - dmin) / spread, 0.0, 1.0)
			w *= w
			if w <= 1e-5:
				continue
			_add_bone(bl, bw, e.bone, w * (1.0 - e.w2))
			if e.bone2 >= 0:
				_add_bone(bl, bw, e.bone2, w * e.w2)
			var c: Color = e.col_a.lerp(e.col_b, f.param(e, p))
			col.r += c.r * w
			col.g += c.g * w
			col.b += c.b * w
			mask += e.mask * w
			wet += e.wet * w
			wsum += w
		if wsum > 0.0:
			col = Color(col.r / wsum, col.g / wsum, col.b / wsum, 1.0)
			mask /= wsum
			wet /= wsum
		else:
			col = Color.WHITE
			mask = 1.0
			wet = 0.0
		_top_bones(bl, bw, bones, weights)
		col.a = _occlusion(sn, p, n, ao_step, t)
		buf.add_skinned(p, n, col, mask, bones, weights, clampf(wet * t.wet_gain, 0.0, 1.0))
	buf.indices.append_array(sn.indices)


static func _add_bone(bl: PackedInt32Array, bw: PackedFloat32Array, bone: int, w: float) -> void:
	if w <= 0.0:
		return
	var at: int = bl.find(bone)
	if at < 0:
		bl.append(bone)
		bw.append(w)
	else:
		bw[at] += w


## Les MAX_BONES plus forts, normalisés ; os 0 poids 1 si rien ne pèse.
static func _top_bones(bl: PackedInt32Array, bw: PackedFloat32Array, bones: PackedInt32Array, weights: PackedFloat32Array) -> void:
	var total: float = 0.0
	for k: int in MAX_BONES:
		var best: int = -1
		var best_w: float = 0.0
		for i: int in bw.size():
			if bw[i] > best_w:
				best_w = bw[i]
				best = i
		if best < 0:
			bones[k] = 0
			weights[k] = 0.0
			continue
		bones[k] = bl[best]
		weights[k] = best_w
		total += best_w
		bw[best] = 0.0
	if total <= 0.0:
		bones[0] = bl[0] if not bl.is_empty() else 0
		weights[0] = 1.0
		return
	for k: int in MAX_BONES:
		weights[k] /= total


## Occlusion : 1 surface dégagée, 0 creux. Échantillons à i × pas le long de la normale : si le
## champ y est plus petit que la distance parcourue, une autre partie du corps est proche.
static func _occlusion(sn: PMSurfaceNets, p: Vector3, n: Vector3, step: float, t: PMMeshTuning) -> float:
	if t.ao_samples <= 0:
		return 1.0
	var occl: float = 0.0
	var norm: float = 0.0
	var wgt: float = 1.0
	for i: int in range(1, t.ao_samples + 1):
		var dd: float = step * float(i)
		var d: float = sn.sample(p + n * dd)
		occl += wgt * clampf((dd - d) / dd, 0.0, 1.0)
		norm += wgt
		wgt *= 0.5
	return clampf(1.0 - t.ao_strength * occl / norm, 0.0, 1.0)
