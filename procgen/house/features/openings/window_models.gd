class_name WindowModels
extends RefCounted
## Fenêtres procédurales partagées (un maillage par variante) d'après un WindowArchetype :
## dormant, vantaux à petits bois, imposte, crémone, barreaux de soupirail, appui extérieur en
## pierre, tablette et allège intérieures ; carreaux (quad unité instancié, état par carreau),
## éclats de vitre cassée, volets (planches et Z, persiennes, panneaux), rideaux plissés et
## tringle, planches clouées.
## Repère fenêtre : origine au milieu du bas de l'ouverture sur la face EXTÉRIEURE du mur,
## x le long du mur, y vers le haut, z vers l'extérieur ; face intérieure en z = -t.

const SHUTTER_T := 0.044


## Disposition d'une fenêtre : profondeur du dormant, carreaux.
class Layout:
	var zf0: float = 0.0 ## dormant : face intérieure
	var zf1: float = 0.0 ## dormant : face extérieure
	var glass_z: float = 0.0
	var inner := Rect2() ## ouverture dans le dormant
	var leaves: Array[Rect2] = [] ## vantaux
	var transom := Rect2() ## imposte (vide si aucune)
	var panes: Array[Rect2] = []


class WinSpec:
	var arch: WindowArchetype
	var w: float = 1.0
	var h: float = 1.2
	var t: float = 0.25
	var wood: Material
	var metal: Material
	var stone: Material
	var sill_wood: Material

	func key() -> String:
		return "window|%s|%.2f|%.2f|%.3f|%d|%d|%d|%d" % [arch.id, w, h, t, wood.get_instance_id(), metal.get_instance_id(),
			stone.get_instance_id(), sill_wood.get_instance_id()]


static func layout(a: WindowArchetype, w: float, h: float, t: float) -> Layout:
	var l := Layout.new()
	var fw: float = a.frame_w
	l.zf0 = -t + a.inset
	l.zf1 = minf(l.zf0 + 0.065, -0.03)
	l.glass_z = l.zf0 + 0.03
	l.inner = Rect2(-w * 0.5 + fw, fw + 0.012, w - 2.0 * fw, h - 2.0 * fw - 0.012)
	if a.leaves <= 0:
		return l
	var top: float = l.inner.end.y
	if a.transom > 0.0:
		var yt: float = l.inner.end.y - l.inner.size.y * a.transom
		l.transom = Rect2(l.inner.position.x, yt + 0.03, l.inner.size.x, l.inner.end.y - yt - 0.03)
		top = yt - 0.03
	var n: int = a.leaves
	var lw: float = l.inner.size.x / float(n)
	var sw: float = a.sash_w
	for i: int in n:
		var r := Rect2(l.inner.position.x + lw * i, l.inner.position.y, lw, top - l.inner.position.y)
		l.leaves.append(r)
		var g := Rect2(r.position.x + sw, r.position.y + sw * 1.3, r.size.x - 2.0 * sw, r.size.y - sw * 2.3)
		_grid(l.panes, g, a.grid, a.bar_w)
	if l.transom.has_area():
		_grid(l.panes, l.transom, Vector2i(n, 1), 0.05)
	return l


static func _grid(out: Array[Rect2], g: Rect2, grid: Vector2i, bar: float) -> void:
	var cols: int = maxi(grid.x, 1)
	var rows: int = maxi(grid.y, 1)
	var cw: float = (g.size.x - bar * (cols - 1)) / float(cols)
	var rh: float = (g.size.y - bar * (rows - 1)) / float(rows)
	for j: int in rows:
		for i: int in cols:
			out.append(Rect2(g.position.x + i * (cw + bar), g.position.y + j * (rh + bar), cw, rh))


## Menuiserie complète (sans les carreaux).
static func frame(s: WinSpec) -> ArrayMesh:
	return OpeningMesh.cached(s.key(), func() -> ArrayMesh: return _build_frame(s))


static func _build_frame(s: WinSpec) -> ArrayMesh:
	var a: WindowArchetype = s.arch
	var m := OpeningMesh.new()
	var w: float = s.w
	var h: float = s.h
	var t: float = s.t
	var l: Layout = layout(a, w, h, t)
	var wood: Material = s.wood
	var hw: float = w * 0.5
	# Appui extérieur en pierre (avec nez saillant et goutte d'eau).
	var nose: float = 0.05 if a.leaves > 0 else 0.02
	m.box(s.stone, Vector3(-hw, -0.05, l.zf1 - 0.01), Vector3(hw, 0.004, 0.0))
	m.box(s.stone, Vector3(-hw - nose, -0.07, -0.004), Vector3(hw + nose, -0.004, nose))
	m.box(s.stone, Vector3(-hw - nose, -0.004, -0.004), Vector3(hw + nose, 0.0, nose * 0.6))
	if a.leaves > 0:
		var fw: float = a.frame_w
		# Dormant.
		m.box(wood, Vector3(-hw, 0.0, l.zf0), Vector3(-hw + fw, h, l.zf1), Vector3.UP)
		m.box(wood, Vector3(hw - fw, 0.0, l.zf0), Vector3(hw, h, l.zf1), Vector3.UP)
		m.box(wood, Vector3(-hw + fw, h - fw, l.zf0), Vector3(hw - fw, h, l.zf1), Vector3.RIGHT)
		m.box(wood, Vector3(-hw + fw, 0.0, l.zf0), Vector3(hw - fw, fw + 0.012, l.zf1), Vector3.RIGHT)
		# Rejet d'eau de la pièce d'appui.
		m.box_xf(wood, Transform3D(Basis(Vector3.RIGHT, -0.35), Vector3(0.0, fw + 0.02, l.zf1 + 0.012)), Vector3(w - 2.0 * fw, 0.03, 0.028), Vector3.RIGHT)
		if l.transom.has_area():
			m.box(wood, Vector3(-hw + fw, l.transom.position.y - 0.06, l.zf0), Vector3(hw - fw, l.transom.position.y, l.zf1), Vector3.RIGHT)
			if a.leaves == 2:
				m.box(wood, Vector3(-0.02, l.transom.position.y, l.zf0 + 0.01), Vector3(0.02, l.transom.end.y, l.zf0 + 0.05), Vector3.UP)
		var sw: float = a.sash_w
		var z0: float = l.zf0 + 0.006
		var z1: float = l.zf0 + 0.052
		for r: Rect2 in l.leaves:
			# Ouvrant : montants, traverses (basse plus haute), mouchettes.
			m.box(wood, Vector3(r.position.x, r.position.y, z0), Vector3(r.position.x + sw, r.end.y, z1), Vector3.UP)
			m.box(wood, Vector3(r.end.x - sw, r.position.y, z0), Vector3(r.end.x, r.end.y, z1), Vector3.UP)
			m.box(wood, Vector3(r.position.x + sw, r.end.y - sw, z0), Vector3(r.end.x - sw, r.end.y, z1), Vector3.RIGHT)
			m.box(wood, Vector3(r.position.x + sw, r.position.y, z0), Vector3(r.end.x - sw, r.position.y + sw * 1.3, z1), Vector3.RIGHT)
			# Moulure intérieure (quart-de-rond) autour du vitrage.
			var g := Rect2(r.position.x + sw, r.position.y + sw * 1.3, r.size.x - 2.0 * sw, r.size.y - sw * 2.3)
			var prof := PackedVector2Array([Vector2(-0.006, 0.0), Vector2(-0.006, 0.002), Vector2(-0.004, 0.006), Vector2(0.0, 0.008), Vector2(0.002, 0.008)])
			var saved: Transform3D = m.xf
			m.xf = saved * Transform3D(Basis(Vector3.UP, PI), Vector3(g.get_center().x, g.position.y, z0))
			m.frame_profile(wood, g.size.x, g.size.y, prof, 15)
			m.xf = saved
			# Petits bois.
			var cols: int = maxi(a.grid.x, 1)
			var rows: int = maxi(a.grid.y, 1)
			var bar: float = a.bar_w
			var cw: float = (g.size.x - bar * (cols - 1)) / float(cols)
			var rh: float = (g.size.y - bar * (rows - 1)) / float(rows)
			for i: int in range(1, cols):
				var x: float = g.position.x + i * (cw + bar) - bar
				m.box(wood, Vector3(x, g.position.y, z0 + 0.004), Vector3(x + bar, g.end.y, z1 - 0.008), Vector3.UP)
			for j: int in range(1, rows):
				var y: float = g.position.y + j * (rh + bar) - bar
				m.box(wood, Vector3(g.position.x, y, z0 + 0.004), Vector3(g.end.x, y + bar, z1 - 0.008), Vector3.RIGHT)
		if a.leaves == 2:
			# Battement central (gueule de loup) et crémone côté intérieur.
			m.cylinder(wood, 0.011, l.leaves[0].position.y, l.leaves[0].end.y, 10, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, (z0 + z1) * 0.5)))
			var rx: float = sw * 0.5
			var rz: float = z0 - 0.007
			m.cylinder(s.metal, 0.0055, l.leaves[1].position.y + 0.02, l.leaves[1].end.y - 0.02, 8, Transform3D(Basis.IDENTITY, Vector3(rx, 0.0, rz)))
			var hy: float = l.leaves[1].get_center().y
			m.box(s.metal, Vector3(rx - 0.014, hy - 0.035, rz - 0.004), Vector3(rx + 0.014, hy + 0.035, z0))
			m.box_xf(s.metal, Transform3D(Basis(Vector3.BACK, 0.1), Vector3(rx + 0.004, hy - 0.06, rz - 0.016)), Vector3(0.014, 0.12, 0.012), Vector3.UP)
			for gy: float in [l.leaves[1].position.y + 0.12, l.leaves[1].end.y - 0.12]:
				m.box(s.metal, Vector3(rx - 0.01, gy - 0.01, rz - 0.003), Vector3(rx + 0.01, gy + 0.01, z0))
		elif a.leaves == 1 and l.leaves.size() == 1:
			var r: Rect2 = l.leaves[0]
			var hx: float = r.end.x - sw * 0.5
			m.box(s.metal, Vector3(hx - 0.01, r.get_center().y - 0.03, z0 - 0.004), Vector3(hx + 0.01, r.get_center().y + 0.03, z0))
			m.box(s.metal, Vector3(hx - 0.006, r.get_center().y - 0.06, z0 - 0.02), Vector3(hx + 0.006, r.get_center().y + 0.004, z0 - 0.008))
	if a.bars > 0:
		var zb: float = -t * 0.5 if a.leaves <= 0 else -0.045
		for i: int in a.bars:
			var x: float = lerpf(-hw, hw, (i + 1.0) / (a.bars + 1.0))
			m.cylinder(s.metal, 0.009, -0.02, h + 0.02, 8, Transform3D(Basis.IDENTITY, Vector3(x, 0.0, zb)))
		m.box(s.metal, Vector3(-hw - 0.01, h * 0.5 - 0.012, zb - 0.004), Vector3(hw + 0.01, h * 0.5 + 0.012, zb + 0.004))
		if a.leaves <= 0:
			# Fond sombre du soupirail (la cave est noire).
			m.box(OpeningMaterials.dark(), Vector3(-hw, 0.0, -t + 0.01), Vector3(hw, h, -t + 0.012))
	if a.casing:
		# Tablette et allège côté intérieur.
		m.box(s.sill_wood, Vector3(-hw - 0.06, -0.028, -t - 0.035), Vector3(hw + 0.06, 0.0, l.zf0), Vector3.RIGHT)
		m.box(s.sill_wood, Vector3(-hw - 0.03, -0.11, -t - 0.016), Vector3(hw + 0.03, -0.028, -t), Vector3.RIGHT)
	return m.commit()


## Carreau unité (x, y de 0 à 1, normale +z ; UV2 = coordonnées du carreau).
static func pane(mat: Material) -> ArrayMesh:
	return OpeningMesh.cached("pane|%d" % mat.get_instance_id(), func() -> ArrayMesh:
		var m := OpeningMesh.new()
		m.quad(mat, Vector3(0, 0, 0), Vector3(1, 0, 0), Vector3(1, 1, 0), Vector3(0, 1, 0), Vector3.BACK, Vector3.RIGHT,
			[Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
		return m.commit())


## Éclats restés dans la feuillure d'un carreau cassé (unité ; variante 0..2).
static func shards(mat: Material, variant: int) -> ArrayMesh:
	return OpeningMesh.cached("shards|%d|%d" % [mat.get_instance_id(), variant], func() -> ArrayMesh:
		var m := OpeningMesh.new()
		var rng := RandomNumberGenerator.new()
		rng.seed = 4211 + variant * 97
		var edges: Array[Array] = [[Vector2(0, 0), Vector2(1, 0), Vector2(0, 1)], [Vector2(1, 0), Vector2(1, 1), Vector2(-1, 0)],
			[Vector2(1, 1), Vector2(0, 1), Vector2(0, -1)], [Vector2(0, 1), Vector2(0, 0), Vector2(1, 0)]]
		for e: Array in edges:
			var a: Vector2 = e[0]
			var b: Vector2 = e[1]
			var inward: Vector2 = e[2]
			var n: int = rng.randi_range(0, 2)
			var f: float = rng.randf_range(0.0, 0.2)
			for k: int in n:
				var f1: float = minf(f + rng.randf_range(0.15, 0.45), 1.0)
				var p0: Vector2 = a.lerp(b, f)
				var p1: Vector2 = a.lerp(b, f1)
				var apex: Vector2 = a.lerp(b, lerpf(f, f1, rng.randf_range(0.2, 0.8))) + inward * rng.randf_range(0.08, 0.38)
				var pts: Array[Vector3] = [Vector3(p0.x, p0.y, 0), Vector3(p1.x, p1.y, 0), Vector3(apex.x, apex.y, 0)]
				var mid: Vector2 = p0.lerp(apex, 0.5) + inward * 0.03
				if rng.randf() < 0.5:
					pts = [Vector3(p0.x, p0.y, 0), Vector3(p1.x, p1.y, 0), Vector3(apex.x, apex.y, 0), Vector3(mid.x, mid.y, 0)]
				var uv2: Array[Vector2] = []
				for p: Vector3 in pts:
					uv2.append(Vector2(p.x, p.y))
				m.fan(mat, pts, Vector3.BACK, uv2)
				f = f1 + rng.randf_range(0.05, 0.25)
				if f > 0.9:
					break
		if m.is_empty():
			m.fan(mat, [Vector3(0, 0, 0), Vector3(0.3, 0, 0), Vector3(0, 0.25, 0)], Vector3.BACK, [Vector2(0, 0), Vector2(0.3, 0), Vector2(0, 0.25)])
		return m.commit())


## Volet (repère : x de 0, axe des gonds, à sw ; y de 0 à sh ; z centré, +z = face extérieure
## volet fermé). hand = -1 : miroir. Types : planks_z, louvre, panel.
static func shutter(type: StringName, sw: float, sh: float, wood: Material, metal: Material, hand: float) -> ArrayMesh:
	var key: String = "shutter|%s|%.2f|%.2f|%d|%d|%d" % [type, sw, sh, wood.get_instance_id(), metal.get_instance_id(), int(hand)]
	return OpeningMesh.cached(key, func() -> ArrayMesh:
		var m := OpeningMesh.new()
		if hand < 0.0:
			m.xf = Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO)
		var ht: float = SHUTTER_T * 0.5
		match type:
			&"louvre":
				var st: float = 0.055
				m.box(wood, Vector3(0, 0, -0.016), Vector3(st, sh, 0.016), Vector3.UP)
				m.box(wood, Vector3(sw - st, 0, -0.016), Vector3(sw, sh, 0.016), Vector3.UP)
				m.box(wood, Vector3(st, sh - 0.07, -0.016), Vector3(sw - st, sh, 0.016), Vector3.RIGHT)
				m.box(wood, Vector3(st, 0, -0.016), Vector3(sw - st, 0.09, 0.016), Vector3.RIGHT)
				m.box(wood, Vector3(st, sh * 0.5 - 0.03, -0.016), Vector3(sw - st, sh * 0.5 + 0.03, 0.016), Vector3.RIGHT)
				var y: float = 0.11
				while y < sh - 0.09:
					if absf(y - sh * 0.5) > 0.05:
						m.box_xf(wood, Transform3D(Basis(Vector3.RIGHT, -0.7), Vector3(sw * 0.5, y, 0.0)), Vector3(sw - 2.0 * st + 0.01, 0.048, 0.007), Vector3.RIGHT)
					y += 0.036
				_pentures(m, metal, sw, sh, 0.017, 0.5)
			&"panel":
				var st: float = 0.07
				m.box(wood, Vector3(0, 0, -0.017), Vector3(st, sh, 0.017), Vector3.UP)
				m.box(wood, Vector3(sw - st, 0, -0.017), Vector3(sw, sh, 0.017), Vector3.UP)
				m.box(wood, Vector3(st, sh - 0.08, -0.017), Vector3(sw - st, sh, 0.017), Vector3.RIGHT)
				m.box(wood, Vector3(st, 0, -0.017), Vector3(sw - st, 0.1, 0.017), Vector3.RIGHT)
				m.box(wood, Vector3(st, sh * 0.42 - 0.04, -0.017), Vector3(sw - st, sh * 0.42 + 0.04, 0.017), Vector3.RIGHT)
				for r: Rect2 in [Rect2(st, 0.1, sw - 2 * st, sh * 0.42 - 0.14), Rect2(st, sh * 0.42 + 0.04, sw - 2 * st, sh * 0.58 - 0.12)]:
					m.box(wood, Vector3(r.position.x - 0.005, r.position.y - 0.005, -0.008), Vector3(r.end.x + 0.005, r.end.y + 0.005, 0.008), Vector3.UP)
					for face: float in [1.0, -1.0]:
						m.raised(wood, r.get_center(), r.size.x * 0.5, r.size.y * 0.5, 0.035, face * 0.008, face * 0.013, Vector3.UP)
				_pentures(m, metal, sw, sh, 0.018, 0.55)
			_:
				# Planches verticales (face extérieure) et barres + écharpe (face intérieure).
				var n: int = maxi(2, int(round(sw / 0.13)))
				var pw: float = sw / float(n)
				for i: int in n:
					m.box(wood, Vector3(i * pw + 0.001, 0.0, 0.0), Vector3((i + 1) * pw - 0.001, sh - (0.004 if i % 2 else 0.0), ht), Vector3.UP)
				var ys: Array[float] = [0.14, sh - 0.14]
				for y: float in ys:
					m.box(wood, Vector3(0.03, y - 0.05, -ht), Vector3(sw - 0.03, y + 0.05, 0.0), Vector3.RIGHT)
				var p0 := Vector2(0.06, ys[0] + 0.05)
				var p1 := Vector2(sw - 0.06, ys[1] - 0.05)
				var d: Vector2 = p1 - p0
				m.box_xf(wood, Transform3D(Basis(Vector3.BACK, d.angle()), Vector3((p0 + p1).x * 0.5, (p0 + p1).y * 0.5, -ht * 0.5)), Vector3(d.length(), 0.08, ht), Vector3.RIGHT)
				_pentures(m, metal, sw, sh, ht, 0.7)
		return m.commit())


static func _pentures(m: OpeningMesh, metal: Material, sw: float, sh: float, z: float, frac: float) -> void:
	for y: float in [0.14, sh - 0.14]:
		m.box(metal, Vector3(0.0, y - 0.016, z), Vector3(sw * frac, y + 0.016, z + 0.004))
		m.cylinder(metal, 0.009, y - 0.03, y + 0.03, 8, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, z)))


## Rideau plissé suspendu : origine au point d'accroche gauche, x de 0 à width, y de 0 à
## -height, plis en z. state : 0 ouvert (fronces serrées), 1 tiré, 2 déchiré (bas en lambeaux).
static func curtain(mat: Material, width: float, height: float, state: int, variant: int) -> ArrayMesh:
	var key: String = "curtain|%d|%.2f|%.2f|%d|%d" % [mat.get_instance_id(), width, height, state, variant]
	return OpeningMesh.cached(key, func() -> ArrayMesh:
		var m := OpeningMesh.new()
		var rng := RandomNumberGenerator.new()
		rng.seed = 6113 + variant * 31 + state * 7
		var pleats: int = maxi(3, int(width / (0.045 if state == 0 else 0.075)))
		var nx: int = pleats * 4 + 1
		var ny: int = 9
		var amp: float = 0.03 if state == 0 else 0.022
		var rows: Array[PackedVector3Array] = []
		var norms: Array[PackedVector3Array] = []
		var uvs: Array[PackedVector2Array] = []
		var ragged := PackedFloat32Array()
		for i: int in nx:
			ragged.append(rng.randf_range(0.0, 0.3) if state == 2 else rng.randf_range(0.0, 0.015))
		var phase: float = rng.randf_range(0.0, TAU)
		for j: int in ny:
			var v: float = float(j) / float(ny - 1)
			var row := PackedVector3Array()
			var uv := PackedVector2Array()
			for i: int in nx:
				var u: float = float(i) / float(nx - 1)
				var y: float = -height * v
				if j == ny - 1:
					y += ragged[i]
				var flare: float = 1.0 + 0.5 * v
				var z: float = amp * flare * sin(u * pleats * TAU + phase * v * 0.3) + 0.01 * sin(u * 7.0 + phase) * v
				var x: float = width * u
				if state == 0:
					# Ouvert : le bas s'évase un peu vers la fenêtre.
					x += width * 0.25 * v * v * (u - 0.5)
				row.append(Vector3(x, y, z))
				uv.append(Vector2(x, y))
			rows.append(row)
			uvs.append(uv)
		for j: int in ny:
			var nrow := PackedVector3Array()
			for i: int in nx:
				var a: Vector3 = rows[j][mini(i + 1, nx - 1)] - rows[j][maxi(i - 1, 0)]
				var b: Vector3 = rows[mini(j + 1, ny - 1)][i] - rows[maxi(j - 1, 0)][i]
				var n: Vector3 = b.cross(a).normalized()
				if n.z > 0.0:
					n = -n
				nrow.append(n)
			norms.append(nrow)
		m.grid(mat, rows, norms, uvs, true, 0.003)
		return m.commit())


## Tringle (x centré, longueur length) avec embouts et deux supports vers le mur (+z).
static func rod(length: float, mat: Material) -> ArrayMesh:
	return OpeningMesh.cached("rod|%.2f|%d" % [length, mat.get_instance_id()], func() -> ArrayMesh:
		var m := OpeningMesh.new()
		var to_x := Basis(Vector3.BACK, -PI * 0.5)
		m.cylinder(mat, 0.011, -length * 0.5, length * 0.5, 10, Transform3D(to_x, Vector3.ZERO))
		for s: float in [-1.0, 1.0]:
			var b: Basis = to_x if s > 0.0 else Basis(Vector3.BACK, PI * 0.5)
			m.lathe(mat, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.014, 0.0), Vector2(0.02, 0.012), Vector2(0.022, 0.026), Vector2(0.014, 0.04), Vector2(0.0, 0.045)]), 12,
				Transform3D(b, Vector3(s * length * 0.5, 0, 0)))
			m.box(mat, Vector3(s * (length * 0.5 - 0.09) - 0.008, -0.01, 0.0), Vector3(s * (length * 0.5 - 0.09) + 0.008, 0.01, 0.1))
			m.box(mat, Vector3(s * (length * 0.5 - 0.09) - 0.02, -0.04, 0.1), Vector3(s * (length * 0.5 - 0.09) + 0.02, 0.03, 0.106))
		return m.commit())


## Planche clouée (x centré de longueur length, hauteur bh, z centré) avec ses clous (+z).
static func board(length: float, bh: float, wood: Material, metal: Material) -> ArrayMesh:
	return OpeningMesh.cached("board|%.2f|%.2f|%d|%d" % [length, bh, wood.get_instance_id(), metal.get_instance_id()], func() -> ArrayMesh:
		var m := OpeningMesh.new()
		m.box(wood, Vector3(-length * 0.5, -bh * 0.5, -0.0125), Vector3(length * 0.5, bh * 0.5, 0.0125), Vector3.RIGHT)
		# Bout cassé en biais d'un côté.
		m.box_xf(wood, Transform3D(Basis(Vector3.BACK, 0.5), Vector3(length * 0.5 - 0.01, bh * 0.2, 0.0)), Vector3(0.04, bh * 0.5, 0.02), Vector3.RIGHT)
		for s: float in [-1.0, 1.0]:
			for dy: float in [-bh * 0.25, bh * 0.25]:
				var x: float = s * (length * 0.5 - 0.06)
				m.cylinder(metal, 0.006, 0.0125, 0.016, 6, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(x, dy, 0.0)))
		return m.commit())
