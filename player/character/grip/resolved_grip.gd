class_name ResolvedGrip
extends RefCounted
## Prise calculée pour une main donnée : place de l'objet sous l'os du poignet et pose des doigts.

var def: GripDef
var shape: GripShape
## Poignet -> objet (origine de son visuel).
var item := Transform3D.IDENTITY
## Objet -> paume posée sur lui (point de prise à la surface, axes de HandFrame.contact).
var palm_on_item := Transform3D.IDENTITY
var fingers: Array[Quaternion] = []


## Prise de shape par la main frame ; support : celle de la seconde main.
static func make(p_def: GripDef, p_shape: GripShape, frame: HandFrame, support: bool = false) -> ResolvedGrip:
	var g := ResolvedGrip.new()
	g.def = p_def
	g.shape = p_shape
	var point: Vector3 = (p_def.support_point if support else p_def.point) * p_def.scale
	var basis: Basis = GripDef.hand_basis(p_def.support_thumb, p_def.support_fingers) if support \
			else GripDef.hand_basis(p_def.thumb, p_def.fingers)
	if p_def.kind == GripDef.Kind.PINCH:
		var r: Array = FingerFit.pinch(frame, minf(p_shape.size.x, minf(p_shape.size.y, p_shape.size.z)))
		g.fingers.assign(r[0] as Array)
		g.item = Transform3D(frame.contact.basis * basis.inverse(), Vector3.ZERO)
		g.item.origin = (r[1] as Vector3) - g.item.basis * point
		g.palm_on_item = g.item.affine_inverse() * frame.contact
		for f: int in [1, 2, 3]:  # Les autres doigts se replient sans traverser l'objet.
			FingerFit.curl(frame, g.fingers, f, p_shape, g.item.affine_inverse())
		return g
	var out: Vector3 = -(basis * frame.palm)
	g.palm_on_item = Transform3D(basis, point + out * p_shape.depth(point, out))
	g.item = frame.contact * g.palm_on_item.affine_inverse()
	g.fingers = FingerFit.palm(frame, p_shape, g.item.affine_inverse())
	return g
