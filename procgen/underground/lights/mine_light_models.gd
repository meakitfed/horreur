class_name MineLightModels
extends RefCounted
## Modèles de l'éclairage des mines : ampoule de chantier en cage, fil, câble de guirlande,
## crochet de paroi, et commandes (boîtier à levier, sectionneur à couteau, groupe électrogène).
## Construits avec les primitives partagées de l'éclairage des maisons (LightingModels : matériaux,
## cylindres, sphères, boîtes, détection des surfaces lumineuses du catalogue).
## Repères : luminaire pendu, origine au point de fixation, il pend vers -Y ; crochet et commande
## murale, Z sort de la paroi ; groupe électrogène, origine au sol, Z vers la galerie.
## Ajouter un modèle procédural : 1 fonction + 1 ligne dans PROCEDURAL ou SWITCHES.


## Modèles procéduraux de luminaire : nom -> hauteur sous la fixation hors fil (m).
const PROCEDURAL: Dictionary = {&"bulb": 0.15}
## Commandes procédurales connues.
const SWITCHES: Array[StringName] = [&"lever_box", &"knife_switch", &"generator"]
## Longueur du crochet de paroi (m).
const HOOK := 0.2

static var _mats: Dictionary = {}
static var _lever_meshes: Dictionary = {}


static func paint() -> StandardMaterial3D:
	if not _mats.has(&"paint"):
		var m := StandardMaterial3D.new()
		m.resource_name = "mine_light_paint"
		m.albedo_color = Color(0.17, 0.22, 0.16)
		m.metallic = 0.4
		m.roughness = 0.7
		_mats[&"paint"] = m
	return _mats[&"paint"]


# --- Mesures (planificateur) ---------------------------------------------------------------

static func is_procedural(fx: MineLightFixture) -> bool:
	return fx.model.begins_with("proc:")


## Hauteur du luminaire sous sa fixation, fil exclu (HANG) ; hauteur de la lanterne (WALL).
static func model_height(fx: MineLightFixture) -> float:
	if is_procedural(fx):
		return float(PROCEDURAL.get(StringName(fx.model.substr(5)), 0.15))
	var h: float = LightingModels.catalog_size(StringName(fx.model)).y
	return h if h > 0.01 else float(PROCEDURAL[&"bulb"])


## Profondeur de la source sous le bas du fil (HANG) ou sous le crochet (WALL).
static func light_depth(fx: MineLightFixture) -> float:
	var h: float = model_height(fx)
	if fx.mount == MineLightFixture.Mount.WALL:
		return h * 0.45 + 0.04
	return 0.09 if is_procedural(fx) else h * 0.62


# --- Luminaires ----------------------------------------------------------------------------

## Ampoule de chantier : douille en bakélite, ampoule dépolie, cage de fil de fer.
static func bulb() -> Array[LightingModels.Piece]:
	var out: Array[LightingModels.Piece] = []
	var iron: Material = LightingModels.mat(&"iron")
	out.append(LightingModels.Piece.new(LightingModels.cyl(LightingModels.mat(&"bakelite"), 0.017, 0.021), LightingModels.y_span(Vector3(0.0, -0.025, 0.0), 0.05)))
	out.append(LightingModels.Piece.new(LightingModels.sphere(LightingModels.mat(&"frosted"), 0.032, false, 12), Transform3D(Basis.from_scale(Vector3(1.0, 1.25, 1.0)), Vector3(0.0, -0.09, 0.0)), 1.0))
	for k: int in 4:
		var a: float = TAU * k / 4.0 + 0.4
		var p := Vector3(cos(a) * 0.043, -0.095, sin(a) * 0.043)
		out.append(LightingModels.Piece.new(LightingModels.cyl(iron, 0.0025, 0.0025, false, 4), LightingModels.y_span(p, 0.1)))
	out.append(LightingModels.Piece.new(LightingModels.sphere(iron, 0.008, false, 6), Transform3D(Basis.IDENTITY, Vector3(0.0, -0.148, 0.0))))
	return out


## Fil ou câble entre deux points (repère quelconque).
static func cord(a: Vector3, b: Vector3, r: float = 0.004) -> LightingModels.Piece:
	return LightingModels.Piece.new(LightingModels.cyl(LightingModels.mat(&"cord"), r, r, false, 5), seg_xf(a, b))


## Crochet planté dans la paroi (Z vers l'air) : tige, pointe relevée.
static func hook() -> Array[LightingModels.Piece]:
	var iron: Material = LightingModels.mat(&"iron")
	var out: Array[LightingModels.Piece] = []
	out.append(LightingModels.Piece.new(LightingModels.cyl(iron, 0.008, 0.01, true, 6), seg_xf(Vector3(0.0, 0.0, -0.06), Vector3(0.0, 0.0, HOOK))))
	out.append(LightingModels.Piece.new(LightingModels.cyl(iron, 0.007, 0.007, true, 6), seg_xf(Vector3(0.0, -0.01, HOOK), Vector3(0.0, 0.05, HOOK + 0.01))))
	return out


## Cylindre d'axe Y (hauteur 1) étiré de a à b.
static func seg_xf(a: Vector3, b: Vector3) -> Transform3D:
	var d: Vector3 = b - a
	var l: float = maxf(d.length(), 0.0001)
	var y: Vector3 = d / l
	var x: Vector3 = (y.cross(Vector3.FORWARD) if absf(y.z) < 0.9 else y.cross(Vector3.RIGHT)).normalized()
	var z: Vector3 = x.cross(y)
	return Transform3D(Basis(x, y * l, z), (a + b) * 0.5)


# --- Commandes -----------------------------------------------------------------------------

## Parties fixes de la commande (repère de la commande).
static func switch_body(model: StringName) -> Array[LightingModels.Piece]:
	var out: Array[LightingModels.Piece] = []
	var iron: Material = LightingModels.mat(&"iron")
	var wood: Material = LightingModels.mat(&"wood")
	var brass: Material = LightingModels.mat(&"brass")
	match model:
		&"lever_box":
			out.append(LightingModels.Piece.new(LightingModels.box(wood), LightingModels.box_at(Vector3(0.0, 0.0, 0.0), Vector3(0.3, 0.46, 0.05))))
			out.append(LightingModels.Piece.new(LightingModels.box(iron), LightingModels.box_at(Vector3(0.0, 0.02, 0.085), Vector3(0.19, 0.28, 0.12))))
			out.append(LightingModels.Piece.new(LightingModels.cyl(iron, 0.02, 0.02, true, 8), LightingModels.y_span(Vector3(0.0, 0.3, 0.06), 0.28)))
			out.append(LightingModels.Piece.new(LightingModels.cyl(iron, 0.025, 0.025, true, 10), seg_xf(Vector3(0.095, 0.0, 0.1), Vector3(0.125, 0.0, 0.1))))
		&"knife_switch":
			var slate: Material = LightingModels.mat(&"porcelain")
			out.append(LightingModels.Piece.new(LightingModels.box(wood), LightingModels.box_at(Vector3(0.0, 0.0, 0.0), Vector3(0.34, 0.42, 0.05))))
			out.append(LightingModels.Piece.new(LightingModels.box(slate), LightingModels.box_at(Vector3(0.0, 0.0, 0.035), Vector3(0.24, 0.32, 0.02))))
			for sx: float in [-0.06, 0.06]:
				out.append(LightingModels.Piece.new(LightingModels.box(brass), LightingModels.box_at(Vector3(sx, 0.11, 0.06), Vector3(0.025, 0.05, 0.04))))
				out.append(LightingModels.Piece.new(LightingModels.box(brass), LightingModels.box_at(Vector3(sx, -0.1, 0.06), Vector3(0.025, 0.04, 0.04))))
			out.append(LightingModels.Piece.new(LightingModels.cyl(LightingModels.mat(&"cord"), 0.012, 0.012, true, 6), LightingModels.y_span(Vector3(-0.06, 0.32, 0.03), 0.22)))
			out.append(LightingModels.Piece.new(LightingModels.cyl(LightingModels.mat(&"cord"), 0.012, 0.012, true, 6), LightingModels.y_span(Vector3(0.06, 0.32, 0.03), 0.22)))
		&"generator":
			var pt: Material = paint()
			for sz: float in [-0.2, 0.2]:
				out.append(LightingModels.Piece.new(LightingModels.box(wood), LightingModels.box_at(Vector3(0.0, 0.04, sz), Vector3(1.0, 0.08, 0.09))))
			out.append(LightingModels.Piece.new(LightingModels.box(iron), LightingModels.box_at(Vector3(-0.15, 0.3, 0.0), Vector3(0.45, 0.42, 0.42))))
			for k: int in 4:
				out.append(LightingModels.Piece.new(LightingModels.box(iron), LightingModels.box_at(Vector3(-0.15, 0.53 + k * 0.035, 0.0), Vector3(0.36, 0.015, 0.34))))
			out.append(LightingModels.Piece.new(LightingModels.cyl(pt, 0.15, 0.15, true, 14), seg_xf(Vector3(0.05, 0.5, 0.0), Vector3(0.48, 0.5, 0.0))))
			out.append(LightingModels.Piece.new(LightingModels.cyl(brass, 0.03, 0.03, true, 8), LightingModels.y_span(Vector3(0.3, 0.67, 0.0), 0.05)))
			out.append(LightingModels.Piece.new(LightingModels.cyl(iron, 0.2, 0.2, true, 18), seg_xf(Vector3(-0.43, 0.3, 0.0), Vector3(-0.39, 0.3, 0.0))))
			out.append(LightingModels.Piece.new(LightingModels.cyl(iron, 0.03, 0.03, true, 8), LightingModels.y_span(Vector3(-0.2, 0.75, -0.14), 0.5)))
			out.append(LightingModels.Piece.new(LightingModels.box(pt), LightingModels.box_at(Vector3(0.3, 0.27, 0.2), Vector3(0.22, 0.24, 0.06))))
	return out


## Partie mobile (levier, couteau) dans son propre repère, à placer par lever_xf.
static func switch_lever(model: StringName) -> Array[LightingModels.Piece]:
	var out: Array[LightingModels.Piece] = []
	var iron: Material = LightingModels.mat(&"iron")
	var wood: Material = LightingModels.mat(&"wood")
	var brass: Material = LightingModels.mat(&"brass")
	match model:
		&"lever_box":
			out.append(LightingModels.Piece.new(LightingModels.cyl(iron, 0.011, 0.013, true, 6), LightingModels.y_span(Vector3(0.0, 0.11, 0.0), 0.22)))
			out.append(LightingModels.Piece.new(LightingModels.cyl(wood, 0.02, 0.02, true, 8), LightingModels.y_span(Vector3(0.0, 0.25, 0.0), 0.08)))
		&"knife_switch":
			for sx: float in [-0.06, 0.06]:
				out.append(LightingModels.Piece.new(LightingModels.box(brass), LightingModels.box_at(Vector3(sx, 0.105, 0.0), Vector3(0.008, 0.22, 0.025))))
			out.append(LightingModels.Piece.new(LightingModels.box(iron), LightingModels.box_at(Vector3(0.0, 0.2, 0.0), Vector3(0.14, 0.012, 0.012))))
			out.append(LightingModels.Piece.new(LightingModels.cyl(wood, 0.016, 0.018, true, 8), seg_xf(Vector3(0.0, 0.2, 0.0), Vector3(0.0, 0.2, 0.08))))
		&"generator":
			out.append(LightingModels.Piece.new(LightingModels.cyl(iron, 0.007, 0.008, true, 6), LightingModels.y_span(Vector3(0.0, 0.05, 0.0), 0.1)))
			out.append(LightingModels.Piece.new(LightingModels.sphere(LightingModels.mat(&"bakelite"), 0.016, false, 8), Transform3D(Basis.IDENTITY, Vector3(0.0, 0.1, 0.0))))
	return out


## Maillage fusionné de la partie mobile (partagé par toutes les commandes du même modèle).
static func lever_mesh(model: StringName) -> Mesh:
	if not _lever_meshes.has(model):
		var m := LightingModels.Merge.new()
		for p: LightingModels.Piece in switch_lever(model):
			m.add(p.mesh, p.xf)
		_lever_meshes[model] = m.commit()
	return _lever_meshes[model]


## Repère de la partie mobile selon l'état (repère de la commande).
static func lever_xf(model: StringName, on: bool) -> Transform3D:
	match model:
		&"lever_box":
			return Transform3D(Basis(Vector3.RIGHT, PI - 0.4 if on else 0.4), Vector3(0.14, 0.0, 0.1))
		&"knife_switch":
			return Transform3D(Basis(Vector3.RIGHT, 0.0 if on else 1.0), Vector3(0.0, -0.1, 0.06))
		&"generator":
			return Transform3D(Basis(Vector3.BACK, -0.7 if on else 0.7), Vector3(0.3, 0.27, 0.24))
	return Transform3D.IDENTITY
