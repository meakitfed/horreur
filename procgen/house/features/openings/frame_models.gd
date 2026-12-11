class_name FrameModels
extends RefCounted
## Huisseries partagées (un maillage par variante) : chambranles moulurés (profils extrudés et
## mitrés), huisseries de porte dans l'embrasure (montants, traverse, arrêts de battant), seuils,
## encadrements extérieurs. Ajouter un profil = une entrée dans profile().
##
## Repères :
## - face (chambranle, encadrement) : origine au milieu du bas de l'ouverture, sur la face du mur ;
##   x le long du mur, y vers le haut, z sortant du mur ;
## - traversant (huisserie, seuil) : origine au milieu du bas de l'ouverture, au milieu de
##   l'épaisseur du mur ; z = axe en travers du mur (p de HouseWall).

## Épaisseur de l'huisserie dans l'embrasure, et retrait du battant derrière la face du mur.
const LINING := 0.024
const LEAF_INSET := 0.012
const STOP := 0.013


## Profil (s, d) d'un chambranle de largeur cw : s depuis le bord de l'ouverture, d sortant du mur.
## Noms : flat, rustic, bead, ogee.
static func profile(name: StringName, cw: float) -> PackedVector2Array:
	var p := PackedVector2Array()
	var e: float = -0.006 # recouvre le bord de l'embrasure
	match name:
		&"rustic":
			p.append_array([Vector2(e, 0.0), Vector2(e, 0.019), Vector2(e + 0.004, 0.023), Vector2(cw - 0.006, 0.024), Vector2(cw, 0.019), Vector2(cw, 0.0)])
		&"bead":
			p.append_array([Vector2(e, 0.0), Vector2(e, 0.012)])
			_arc(p, Vector2(e + 0.008, 0.014), 0.008, PI, 0.15, 6)
			p.append_array([Vector2(e + 0.018, 0.017), Vector2(cw * 0.55, 0.02), Vector2(cw - 0.012, 0.023)])
			_arc(p, Vector2(cw - 0.012, 0.014), 0.009, PI * 0.5, 0.0, 4)
			p.append(Vector2(cw - 0.003, 0.0))
		&"ogee":
			p.append_array([Vector2(e, 0.0), Vector2(e, 0.014), Vector2(e + 0.006, 0.016), Vector2(0.006, 0.016)])
			_arc(p, Vector2(0.012, 0.016), 0.006, PI, PI * 0.5, 3)
			p.append(Vector2(cw * 0.45, 0.024))
			# Doucine : creux puis bombé vers la bande de bord.
			_arc(p, Vector2(cw * 0.45 + 0.008, 0.032), 0.008, PI * 1.5, PI * 2.0, 4)
			_arc(p, Vector2(cw * 0.45 + 0.024, 0.032), 0.008, PI, PI * 0.5, 4)
			p.append_array([Vector2(cw - 0.012, 0.04), Vector2(cw - 0.006, 0.04)])
			_arc(p, Vector2(cw - 0.006, 0.034), 0.006, PI * 0.5, 0.0, 3)
			p.append(Vector2(cw, 0.0))
		_:
			p.append_array([Vector2(e, 0.0), Vector2(e, 0.017), Vector2(e + 0.003, 0.02), Vector2(cw - 0.004, 0.021), Vector2(cw, 0.017), Vector2(cw, 0.0)])
	return p


## Arc de cercle (angles en radians, de a0 à a1) ajouté au profil.
static func _arc(p: PackedVector2Array, c: Vector2, r: float, a0: float, a1: float, n: int) -> void:
	for i: int in range(1, n + 1):
		var a: float = lerpf(a0, a1, float(i) / float(n))
		p.append(c + Vector2(cos(a), sin(a)) * r)


## Chambranle mouluré (repère face) : sides 7 = montants et traverse, 15 = cadre fermé.
static func casing(prof: StringName, w: float, h: float, cw: float, mat: Material, sides: int = 7) -> ArrayMesh:
	var key: String = "casing|%s|%.2f|%.2f|%.3f|%d|%d" % [prof, w, h, cw, mat.get_instance_id(), sides]
	return OpeningMesh.cached(key, func() -> ArrayMesh:
		var m := OpeningMesh.new()
		m.frame_profile(mat, w, h, profile(prof, cw), sides)
		return m.commit())


## Huisserie d'une porte (repère traversant) : montants et traverse plaqués dans l'embrasure,
## arrêts du battant (swing : côté où il s'ouvre, 0 sans battant), seuil (none, wood, stone).
static func lining(w: float, h: float, t: float, swing: float, leaf_t: float, threshold: StringName, mat: Material, stone: Material) -> ArrayMesh:
	var key: String = "lining|%.2f|%.2f|%.3f|%d|%.3f|%s|%d|%d" % [w, h, t, int(swing), leaf_t, threshold, mat.get_instance_id(), stone.get_instance_id()]
	return OpeningMesh.cached(key, func() -> ArrayMesh:
		var m := OpeningMesh.new()
		var hw: float = w * 0.5
		var hz: float = t * 0.5 + 0.0015
		m.box(mat, Vector3(-hw, 0.0, -hz), Vector3(-hw + LINING, h, hz), Vector3.UP)
		m.box(mat, Vector3(hw - LINING, 0.0, -hz), Vector3(hw, h, hz), Vector3.UP)
		m.box(mat, Vector3(-hw + LINING, h - LINING, -hz), Vector3(hw - LINING, h, hz), Vector3.RIGHT)
		if swing != 0.0:
			var zs: float = swing * (t * 0.5 - LEAF_INSET) - swing * (leaf_t + 0.002)
			var z0: float = minf(zs, zs - swing * 0.03)
			var z1: float = maxf(zs, zs - swing * 0.03)
			m.box(mat, Vector3(-hw + LINING, 0.0, z0), Vector3(-hw + LINING + STOP, h - LINING, z1), Vector3.UP)
			m.box(mat, Vector3(hw - LINING - STOP, 0.0, z0), Vector3(hw - LINING, h - LINING, z1), Vector3.UP)
			m.box(mat, Vector3(-hw + LINING, h - LINING - STOP, z0), Vector3(hw - LINING, h - LINING, z1), Vector3.RIGHT)
		match threshold:
			&"stone":
				m.box(stone, Vector3(-hw - 0.03, -0.03, -hz - 0.02), Vector3(hw + 0.03, 0.016, hz + 0.04))
				m.box(stone, Vector3(-hw - 0.03, -0.03, hz + 0.04), Vector3(hw + 0.03, 0.006, hz + 0.06))
			&"wood":
				m.box(mat, Vector3(-hw + LINING, 0.0, -hz + 0.015), Vector3(hw - LINING, 0.011, hz - 0.015))
				m.box(mat, Vector3(-hw + LINING, 0.0, -hz), Vector3(hw - LINING, 0.005, -hz + 0.015))
				m.box(mat, Vector3(-hw + LINING, 0.0, hz - 0.015), Vector3(hw - LINING, 0.005, hz))
		return m.commit())


## Encadrement extérieur (repère face) : bande plate saillante autour de l'ouverture, appui à part.
static func surround(w: float, h: float, band: float, mat: Material) -> ArrayMesh:
	var key: String = "surround|%.2f|%.2f|%.3f|%d" % [w, h, band, mat.get_instance_id()]
	return OpeningMesh.cached(key, func() -> ArrayMesh:
		var m := OpeningMesh.new()
		var p := PackedVector2Array([Vector2(-0.004, 0.0), Vector2(-0.004, 0.018), Vector2(0.0, 0.022), Vector2(band - 0.004, 0.022), Vector2(band, 0.016), Vector2(band, 0.0)])
		m.frame_profile(mat, w, h, p, 7)
		# Clé de voûte au milieu de la traverse.
		m.box(mat, Vector3(-0.06, h + 0.0, 0.0), Vector3(0.06, h + band + 0.03, 0.03))
		return m.commit())
