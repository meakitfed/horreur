class_name DoorModels
extends RefCounted
## Battants de porte procéduraux (maillages partagés, un par variante) d'après un DoorArchetype :
## cadre et panneaux à plate-bande et moulures, vitres à petits bois et grille, ou planches à
## barres et écharpe ; poignée, serrure, charnières ou pentures ; bas gonflé.
## Repère du battant : x de 0 (axe des gonds) à w (côté poignée), y de 0 (bas) à h, z de -t à 0
## (z = 0 : face côté ouverture). hand = -1 : battant miroir (x de -w à 0).
## Surfaces : bois (peint ou non), métal, noir (entrée de clé), vitre.

const HANDLE_Y := 0.98
const HANDLE_IN := 0.065


class LeafSpec:
	var arch: DoorArchetype
	var w: float = 0.8
	var h: float = 2.0
	var t: float = 0.04
	var hand: float = 1.0
	var wood: Material
	var metal: Material
	var glass: Material
	## Bas gonflé (0..1) et variante (largeur des planches...).
	var swell: float = 0.0
	var variant: int = 0

	func key() -> String:
		return "leaf|%s|%.2f|%.2f|%.3f|%d|%d|%d|%d|%d|%.1f|%d" % [arch.id, w, h, t, int(hand), wood.get_instance_id(), metal.get_instance_id(),
			glass.get_instance_id() if glass != null else 0, 0, snappedf(swell, 0.5), variant]


## Maillage partagé du battant.
static func leaf(spec: LeafSpec) -> ArrayMesh:
	return OpeningMesh.cached(spec.key(), func() -> ArrayMesh: return _build_leaf(spec))


static func _build_leaf(spec: LeafSpec) -> ArrayMesh:
	var m := OpeningMesh.new()
	if spec.hand < 0.0:
		m.xf = Transform3D(Basis.from_scale(Vector3(-1, 1, 1)), Vector3.ZERO)
	if spec.arch.leaf == &"planks":
		_planks(m, spec)
	else:
		_panels(m, spec)
	_hardware(m, spec)
	return m.commit()


# --- Panneaux ----------------------------------------------------------------------------

static func _panels(m: OpeningMesh, s: LeafSpec) -> void:
	var a: DoorArchetype = s.arch
	var w: float = s.w
	var h: float = s.h
	var t: float = s.t
	var wood: Material = s.wood
	var sw: float = minf(a.stile, w * 0.2)
	# Montants et traverses haute et basse.
	m.box(wood, Vector3(0, 0, -t), Vector3(sw, h, 0), Vector3.UP)
	m.box(wood, Vector3(w - sw, 0, -t), Vector3(w, h, 0), Vector3.UP)
	m.box(wood, Vector3(sw, h - a.top_rail, -t), Vector3(w - sw, h, 0), Vector3.RIGHT)
	m.box(wood, Vector3(sw, 0, -t), Vector3(w - sw, a.bottom_rail, 0), Vector3.RIGHT)
	if s.swell > 0.0:
		# Bas gonflé : la traverse basse déborde un peu des faces.
		var e: float = 0.003 * s.swell
		m.box(wood, Vector3(0.002, 0, -t - e), Vector3(w - 0.002, 0.09, e), Vector3.RIGHT)
	# Rangées entre les traverses (de haut en bas) ; la traverse la plus proche de la poignée
	# est la traverse de serrure.
	var rows: PackedFloat32Array = a.panel_rows
	var total: float = 0.0
	for r: float in rows:
		total += r
	var inner_top: float = h - a.top_rail
	var inner_bot: float = a.bottom_rail
	var n_rails: int = rows.size() - 1
	var rail_ws: PackedFloat32Array = PackedFloat32Array()
	# Hauteurs des traverses intermédiaires.
	var avail: float = inner_top - inner_bot
	var y: float = inner_top
	var bounds: Array[Vector2] = []
	var best: int = -1
	var best_d: float = INF
	var cuts: PackedFloat32Array = PackedFloat32Array()
	for i: int in n_rails:
		y -= avail * rows[i] / total
		cuts.append(y)
		if absf(y - HANDLE_Y) < best_d:
			best_d = absf(y - HANDLE_Y)
			best = i
	for i: int in n_rails:
		rail_ws.append(a.lock_rail if i == best else 0.1)
	var top: float = inner_top
	for i: int in rows.size():
		var bot: float = cuts[i] + rail_ws[i] * 0.5 if i < n_rails else inner_bot
		var this_top: float = top
		bounds.append(Vector2(bot, this_top))
		if i < n_rails:
			m.box(wood, Vector3(sw, cuts[i] - rail_ws[i] * 0.5, -t), Vector3(w - sw, cuts[i] + rail_ws[i] * 0.5, 0), Vector3.RIGHT)
			top = cuts[i] - rail_ws[i] * 0.5
	# Montant central (colonnes).
	var cols: int = maxi(a.panel_cols, 1)
	var mull: float = 0.095
	var inner_w: float = w - 2.0 * sw - (cols - 1) * mull
	var col_w: float = inner_w / float(cols)
	for i: int in rows.size():
		var b: Vector2 = bounds[i]
		var glazed: bool = a.glazed_rows.has(i)
		for c: int in cols:
			var x0: float = sw + c * (col_w + mull)
			if c > 0:
				m.box(wood, Vector3(x0 - mull, b.x, -t), Vector3(x0, b.y, 0), Vector3.UP)
			var cell := Rect2(x0, b.x, col_w, b.y - b.x)
			if glazed:
				_glazed_cell(m, s, cell)
			else:
				_panel_cell(m, s, cell)


static func _panel_cell(m: OpeningMesh, s: LeafSpec, cell: Rect2) -> void:
	var t: float = s.t
	var pt: float = minf(0.018, t * 0.45)
	var zc: float = -t * 0.5
	var grain: Vector3 = Vector3.UP if cell.size.y > cell.size.x else Vector3.RIGHT
	m.box(s.wood, Vector3(cell.position.x - 0.006, cell.position.y - 0.006, zc - pt * 0.5), Vector3(cell.end.x + 0.006, cell.end.y + 0.006, zc + pt * 0.5), grain)
	var c: Vector2 = cell.get_center()
	if s.arch.raised:
		for face: float in [1.0, -1.0]:
			m.raised(s.wood, c, cell.size.x * 0.5, cell.size.y * 0.5, 0.045, zc + face * pt * 0.5, zc + face * (pt * 0.5 + 0.006), grain)
	_cell_moulding(m, s, cell, (t - pt) * 0.5)


static func _glazed_cell(m: OpeningMesh, s: LeafSpec, cell: Rect2) -> void:
	var t: float = s.t
	var zc: float = -t * 0.5
	var g: Vector2i = s.arch.glass_grid
	var bar: float = 0.022
	# Vitre (un seul carreau, les petits bois passent devant).
	var glass: Material = s.glass if s.glass != null else OpeningMaterials.glass(0.4, 0)
	var lo := Vector3(cell.position.x, cell.position.y, zc)
	var hi := Vector3(cell.end.x, cell.end.y, zc)
	m.quad(glass, lo, Vector3(hi.x, lo.y, zc), hi, Vector3(lo.x, hi.y, zc), Vector3.BACK, Vector3.RIGHT,
		[Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 1)])
	for i: int in range(1, g.x):
		var x: float = lerpf(cell.position.x, cell.end.x, float(i) / float(g.x))
		m.box(s.wood, Vector3(x - bar * 0.5, cell.position.y, zc - t * 0.3), Vector3(x + bar * 0.5, cell.end.y, zc + t * 0.3), Vector3.UP)
	for j: int in range(1, g.y):
		var yy: float = lerpf(cell.position.y, cell.end.y, float(j) / float(g.y))
		m.box(s.wood, Vector3(cell.position.x, yy - bar * 0.5, zc - t * 0.3), Vector3(cell.end.x, yy + bar * 0.5, zc + t * 0.3), Vector3.RIGHT)
	_cell_moulding(m, s, cell, t * 0.5 - 0.004)
	if s.arch.grille:
		# Grille en fer forgé côté extérieur (face z = -t) : barreaux et deux plats.
		var n: int = maxi(2, int(cell.size.x / 0.075))
		var zg: float = -t - 0.018
		for i: int in range(1, n):
			var x: float = lerpf(cell.position.x, cell.end.x, float(i) / float(n))
			m.cylinder(s.metal, 0.006, cell.position.y + 0.01, cell.end.y - 0.01, 6, Transform3D(Basis.IDENTITY, Vector3(x, 0, zg)))
		for yy: float in [cell.position.y + 0.06, cell.end.y - 0.06, cell.get_center().y]:
			m.box(s.metal, Vector3(cell.position.x + 0.01, yy - 0.012, zg - 0.004), Vector3(cell.end.x - 0.01, yy + 0.012, zg + 0.004))
		for x: float in [cell.position.x + 0.01, cell.end.x - 0.01]:
			for yy: float in [cell.position.y + 0.04, cell.end.y - 0.04]:
				m.box(s.metal, Vector3(x - 0.008, yy - 0.008, zg + 0.003), Vector3(x + 0.008, yy + 0.008, -t))


## Moulure autour d'une case (deux faces) : profil en quart-de-rond du bord du cadre au panneau.
static func _cell_moulding(m: OpeningMesh, s: LeafSpec, cell: Rect2, depth: float) -> void:
	var prof := PackedVector2Array()
	var r: float = minf(depth, 0.01)
	prof.append(Vector2(-0.012, 0.0))
	for i: int in 6:
		var a: float = PI - float(i) / 5.0 * PI * 0.5
		prof.append(Vector2(-0.012 + r + cos(a) * r, r * 0.3 + sin(a) * r))
	prof.append(Vector2(0.004, depth + 0.002))
	prof.append(Vector2(0.008, depth))
	var c: Vector2 = cell.get_center()
	var saved: Transform3D = m.xf
	for face: float in [1.0, -1.0]:
		# Plan du panneau : z = -t/2 ± (profondeur) ; face -1 : retournée.
		var z0: float = -s.t * 0.5 + face * (s.t * 0.5 - depth)
		var b := Basis.IDENTITY if face > 0.0 else Basis(Vector3.UP, PI)
		m.xf = saved * Transform3D(b, Vector3(c.x, cell.position.y, z0))
		m.frame_profile(s.wood, cell.size.x, cell.size.y, prof, 15)
	m.xf = saved


# --- Planches ----------------------------------------------------------------------------

static func _planks(m: OpeningMesh, s: LeafSpec) -> void:
	var w: float = s.w
	var h: float = s.h
	var t: float = s.t
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * (s.variant + 1)
	var pt: float = t * 0.6
	var z_front: float = -t
	var z_back: float = -t + pt
	# Planches verticales de largeurs inégales, joints en V.
	var widths: PackedFloat32Array = PackedFloat32Array()
	var x: float = 0.0
	while x < w - 0.05:
		var pw: float = minf(rng.randf_range(0.1, 0.16), w - x)
		if w - x - pw < 0.07:
			pw = w - x
		widths.append(pw)
		x += pw
	x = 0.0
	for pw: float in widths:
		var dh: float = rng.randf_range(-0.006, 0.0)
		m.box(s.wood, Vector3(x + 0.0015, 0.0, z_front - rng.randf_range(0.0, 0.002)), Vector3(x + pw - 0.0015, h + dh, z_back), Vector3.UP)
		x += pw
	# Barres (côté ouverture) et écharpes en diagonale.
	var bars: Array[float] = [0.18, h * 0.5, h - 0.2]
	var bh: float = 0.11
	for by: float in bars:
		m.box(s.wood, Vector3(0.04, by - bh * 0.5, z_back), Vector3(w - 0.04, by + bh * 0.5, 0.0), Vector3.RIGHT)
	for k: int in 2:
		var y0: float = bars[k] + bh * 0.5
		var y1: float = bars[k + 1] - bh * 0.5
		var p0 := Vector2(0.09, y0)
		var p1 := Vector2(w - 0.09, y1)
		var d: Vector2 = p1 - p0
		var mid: Vector2 = (p0 + p1) * 0.5
		var ang: float = d.angle()
		m.box_xf(s.wood, Transform3D(Basis(Vector3.BACK, ang), Vector3(mid.x, mid.y, (z_back) * 0.5)), Vector3(d.length(), 0.09, -z_back), Vector3.RIGHT)
	# Clous : têtes sur la face des planches, en face des barres.
	for by: float in bars:
		var xx: float = 0.07
		while xx < w - 0.04:
			for dy: float in [-0.03, 0.03]:
				m.box(s.metal, Vector3(xx - 0.006, by + dy - 0.006, z_front - 0.003), Vector3(xx + 0.006, by + dy + 0.006, z_front))
			xx += 0.13


# --- Quincaillerie -----------------------------------------------------------------------

static func _hardware(m: OpeningMesh, s: LeafSpec) -> void:
	var a: DoorArchetype = s.arch
	var w: float = s.w
	var h: float = s.h
	var t: float = s.t
	var hx: float = w - HANDLE_IN
	# Charnières : nœuds sur l'axe (x = 0, z = 0).
	var ys: Array[float] = [0.24, h - 0.24]
	if a.hinge_count >= 3:
		ys.insert(1, h * 0.5 + 0.1)
	for y: float in ys:
		m.cylinder(s.metal, 0.0085, y - 0.05, y + 0.05, 10, Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.002)))
		m.lathe(s.metal, PackedVector2Array([Vector2(0.0, y + 0.05), Vector2(0.006, y + 0.05), Vector2(0.004, y + 0.06), Vector2(0.0, y + 0.062)]), 8,
			Transform3D(Basis.IDENTITY, Vector3(0.0, 0.0, 0.002)))
		if a.hinges == &"strap":
			# Penture : bande de fer sur la face extérieure (z = -t), bout en fer de lance.
			var length: float = w * 0.62
			var zf: float = -t - 0.004
			m.box(s.metal, Vector3(0.0, y - 0.02, zf), Vector3(length, y + 0.02, -t))
			m.box_xf(s.metal, Transform3D(Basis(Vector3.BACK, PI * 0.25), Vector3(length, y, zf + 0.002)), Vector3(0.032, 0.032, 0.004))
			for k: int in 4:
				var nx: float = 0.06 + k * (length - 0.08) / 3.0
				m.box(s.metal, Vector3(nx - 0.006, y - 0.006, zf - 0.003), Vector3(nx + 0.006, y + 0.006, zf))
			m.box(s.metal, Vector3(-0.002, y - 0.02, -t), Vector3(0.01, y + 0.02, 0.0))
	match a.handle:
		&"knob":
			for face: int in 2:
				_knob(m, s, hx, HANDLE_Y, face)
		&"ring":
			_ring(m, s, hx - 0.02, HANDLE_Y, 0)
			_thumb_bar(m, s, hx, HANDLE_Y, 1)
		&"thumb":
			_thumb_grip(m, s, hx - 0.01, HANDLE_Y + 0.05, 0)
			_thumb_bar(m, s, hx, HANDLE_Y + 0.05, 1)
		_:
			for face: int in 2:
				_lever(m, s, hx, HANDLE_Y, face)
	if a.lock == &"rim":
		# Serrure en applique côté ouverture (face z = 0).
		var lx: float = w - 0.03
		m.box(s.metal, Vector3(lx - 0.15, HANDLE_Y - 0.11, 0.0), Vector3(lx, HANDLE_Y + 0.03, 0.026))
		m.box(OpeningMaterials.dark(), Vector3(lx - 0.1, HANDLE_Y - 0.075, 0.026), Vector3(lx - 0.093, HANDLE_Y - 0.055, 0.0265))
	elif a.lock == &"mortise":
		for face: int in 2:
			var z: float = 0.0 if face == 0 else -t
			var sg: float = 1.0 if face == 0 else -1.0
			m.box(s.metal, Vector3(hx - 0.017, HANDLE_Y - 0.14, z), Vector3(hx + 0.017, HANDLE_Y - 0.08, z + sg * 0.003))
			m.box(OpeningMaterials.dark(), Vector3(hx - 0.0035, HANDLE_Y - 0.125, z), Vector3(hx + 0.0035, HANDLE_Y - 0.1, z + sg * 0.0035))
		# Têtière sur le chant.
		m.box(s.metal, Vector3(w - 0.0, HANDLE_Y - 0.12, -t * 0.5 - 0.011), Vector3(w + 0.002, HANDLE_Y + 0.06, -t * 0.5 + 0.011))


## Base d'une face : z sortant de la face (0 : z = 0 vers +z ; 1 : z = -t vers -z).
static func _face_xf(s: LeafSpec, x: float, y: float, face: int) -> Transform3D:
	if face == 0:
		return Transform3D(Basis.IDENTITY, Vector3(x, y, 0.0))
	return Transform3D(Basis(Vector3.UP, PI), Vector3(x, y, -s.t))


static func _lever(m: OpeningMesh, s: LeafSpec, x: float, y: float, face: int) -> void:
	var saved: Transform3D = m.xf
	m.xf = saved * _face_xf(s, x, y, face)
	var flip: float = 1.0 if face == 0 else -1.0
	m.box(s.metal, Vector3(-0.021, -0.15, 0.0), Vector3(0.021, 0.04, 0.004))
	var to_z := Basis(Vector3.RIGHT, PI * 0.5)
	m.lathe(s.metal, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.016, 0.0), Vector2(0.015, 0.006), Vector2(0.009, 0.012), Vector2(0.0085, 0.05), Vector2(0.0, 0.052)]), 12,
		Transform3D(to_z, Vector3.ZERO))
	# Bras du bec-de-cane, vers les gonds (−x dans le repère du battant).
	var dir: float = -flip
	m.box_xf(s.metal, Transform3D(Basis(Vector3.BACK, 0.0), Vector3(dir * 0.055, 0.0, 0.05)), Vector3(0.11, 0.017, 0.013), Vector3.RIGHT)
	m.box_xf(s.metal, Transform3D(Basis(Vector3.BACK, dir * 0.25), Vector3(dir * 0.118, -0.006, 0.048)), Vector3(0.025, 0.018, 0.014), Vector3.RIGHT)
	m.xf = saved


static func _knob(m: OpeningMesh, s: LeafSpec, x: float, y: float, face: int) -> void:
	var saved: Transform3D = m.xf
	m.xf = saved * _face_xf(s, x, y, face)
	var to_z := Basis(Vector3.RIGHT, PI * 0.5)
	m.lathe(s.metal, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.026, 0.0), Vector2(0.024, 0.006), Vector2(0.008, 0.01), Vector2(0.0, 0.011)]), 14, Transform3D(to_z, Vector3.ZERO))
	var knob_mat: Material = OpeningMaterials.porcelain() if not s.arch.brass else s.metal
	m.lathe(knob_mat, PackedVector2Array([Vector2(0.0, 0.0), Vector2(0.007, 0.0), Vector2(0.007, 0.028), Vector2(0.016, 0.038), Vector2(0.024, 0.05), Vector2(0.026, 0.06),
		Vector2(0.022, 0.07), Vector2(0.012, 0.076), Vector2(0.0, 0.078)]), 16, Transform3D(to_z, Vector3.ZERO))
	m.xf = saved


static func _ring(m: OpeningMesh, s: LeafSpec, x: float, y: float, face: int) -> void:
	var saved: Transform3D = m.xf
	m.xf = saved * _face_xf(s, x, y, face)
	var to_z := Basis(Vector3.RIGHT, PI * 0.5)
	m.cylinder(s.metal, 0.035, 0.0, 0.004, 12, Transform3D(to_z, Vector3.ZERO))
	m.cylinder(s.metal, 0.008, 0.0, 0.025, 8, Transform3D(to_z, Vector3.ZERO))
	# Anneau pendant : 14 segments dans le plan vertical.
	var r: float = 0.045
	var cy: float = -r + 0.005
	for k: int in 14:
		var a0: float = TAU * float(k) / 14.0
		var a1: float = TAU * float(k + 1) / 14.0
		var p0 := Vector3(cos(a0) * r, cy + sin(a0) * r, 0.03)
		var p1 := Vector3(cos(a1) * r, cy + sin(a1) * r, 0.03)
		var d: Vector3 = p1 - p0
		var b := Basis(Vector3.BACK, Vector2(d.x, d.y).angle() - PI * 0.5)
		m.cylinder(s.metal, 0.006, -d.length() * 0.5 - 0.002, d.length() * 0.5 + 0.002, 6, Transform3D(b, (p0 + p1) * 0.5))
	m.xf = saved


## Poignée de loquet (face extérieure) : prise cintrée et poucier.
static func _thumb_grip(m: OpeningMesh, s: LeafSpec, x: float, y: float, face: int) -> void:
	var saved: Transform3D = m.xf
	m.xf = saved * _face_xf(s, x, y, face)
	for dy: float in [-0.09, 0.09]:
		m.box(s.metal, Vector3(-0.018, dy - 0.03, 0.0), Vector3(0.018, dy + 0.03, 0.004))
		m.box(s.metal, Vector3(-0.007, dy - 0.006, 0.0), Vector3(0.007, dy + 0.006, 0.045))
	m.box(s.metal, Vector3(-0.008, -0.09, 0.038), Vector3(0.008, 0.09, 0.05), Vector3.UP)
	m.box(s.metal, Vector3(-0.007, 0.075, 0.0), Vector3(0.007, 0.088, 0.07))
	m.xf = saved


## Barre de loquet et mentonnet (face côté ouverture).
static func _thumb_bar(m: OpeningMesh, s: LeafSpec, x: float, y: float, face: int) -> void:
	var saved: Transform3D = m.xf
	m.xf = saved * _face_xf(s, x, y, face)
	var dir: float = 1.0 if face == 0 else -1.0
	m.box(s.metal, Vector3(minf(-dir * 0.2, dir * 0.06), -0.008, 0.012), Vector3(maxf(-dir * 0.2, dir * 0.06), 0.008, 0.02), Vector3.RIGHT)
	m.box(s.metal, Vector3(-dir * 0.2 - 0.015, -0.02, 0.0), Vector3(-dir * 0.2 + 0.015, 0.02, 0.022))
	m.xf = saved
