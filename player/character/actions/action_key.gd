class_name ActionKey
extends Resource
## Étape d'une action (HandAction) : à l'instant time, telle partie de la main est à tel endroit.
## Entre deux étapes la main est mélangée selon ease_curve ; avant la première et après la dernière,
## elle part de sa pose normale (animation ou port de l'objet) et y revient.

## Repère de l'étape.
enum Anchor {
	## Pose normale de la main (animation + port de l'objet).
	BASE,
	## Point visé de l'objet (ActionTarget) : -z entre dans la surface, y vers le haut.
	TARGET,
	## Depuis l'épaule, dans le repère du regard (tourné vers la cible s'il y en a une).
	LOOK,
	## Bouche du personnage, repère du regard.
	MOUTH,
	## Milieu de l'avant-bras opposé, repère du regard.
	FOREARM,
}
## Partie qui atteint le repère.
enum Part { PALM, INDEX, ITEM }
## Orientation de la main : NEUTRAL pouce en haut, doigts vers -z ; PUSH paume à plat contre la
## surface ; GRASP par-dessus une poignée ; PRESS index tendu, paume en bas.
enum Style { NEUTRAL, PUSH, GRASP, PRESS }
## Doigts (gardent leur prise si la main tient déjà un objet).
enum Fingers { KEEP, OPEN, FLAT, GRASP, POINT, FIST }

@export var time: float = 0.2
@export var anchor: Anchor = Anchor.TARGET
@export var part: Part = Part.PALM
@export var style: Style = Style.NEUTRAL
## Décalage (m) ; x vers l'extérieur du corps (miroir pour la main gauche), sauf pour TARGET.
@export var offset := Vector3.ZERO
## Rotation ajoutée (degrés, X puis Y puis Z, écrite pour la main droite) ; avec la partie ITEM,
## c'est l'orientation de l'objet.
@export var rotation_degrees := Vector3.ZERO
@export var fingers: Fingers = Fingers.KEEP
## Mélange depuis l'étape précédente (0..1 -> 0..1) ; vide : départ et arrivée en douceur.
@export var ease_curve: Curve


func weight(u: float) -> float:
	u = clampf(u, 0.0, 1.0)
	return ease_curve.sample_baked(u) if ease_curve != null else u * u * (3.0 - 2.0 * u)


## Axes de la main pour un style, dans le repère de l'étape.
static func style_basis(p_style: Style, sign_x: float) -> Basis:
	match p_style:
		Style.PUSH:
			return _hand(Vector3(0.0, 0.0, -1.0), Vector3(0.0, 1.0, 0.0), sign_x)
		Style.GRASP:
			return _hand(Vector3(0.0, -0.9, 0.44), Vector3(0.0, -0.44, -0.9), sign_x)
		Style.PRESS:
			return _hand(Vector3(0.0, -1.0, 0.0), Vector3(0.0, 0.0, -1.0), sign_x)
	return Basis.IDENTITY


## Axes HandFrame.contact d'une main dont la paume regarde palm et les doigts pointent vers fingers.
static func _hand(palm: Vector3, fingers_dir: Vector3, sign_x: float) -> Basis:
	var x: Vector3 = (palm * sign_x).normalized()
	var z: Vector3 = -fingers_dir.normalized()
	return Basis(x, z.cross(x), z).orthonormalized()
