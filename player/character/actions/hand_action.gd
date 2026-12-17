class_name HandAction
extends Resource
## Action semi-procédurale : le corps joue un clip pendant que la main rejoint un point précis
## (poignée, interrupteur, objet, bouche…) par IK, puis revient. Ajouter : actions/defs/<id>.tres
## + 1 ligne dans HandActionLibrary.DEFS ; un Interactable la lance avec gesture = <id>.

enum Hand {
	## Main gauche (la droite tient la lampe) ; si elle tient un objet, elle le garde.
	FREE,
	## Main qui tient l'objet (la droite s'il est porté à deux mains).
	ITEM,
}

@export var id: StringName = &""
@export var hand: Hand = Hand.FREE
## Geste du corps (CharacterAnimator.GESTURES), vide : aucun.
@export var clip: StringName = &""
## Corps vu par les autres : laisse le bras au clip seul (salut) ; la vue subjective suit les étapes.
@export var body_clip_only: bool = false
## Durée totale (s), retour compris.
@export var duration: float = 0.7
## Instant où la main touche : l'effet du jeu tombe là.
@export var contact: float = 0.25
## Boucle [loop_from, loop_to] jusqu'à l'arrêt (travail long) ; loop_to = 0 : pas de boucle. Les
## étapes à ces deux instants doivent être identiques.
@export var loop_from: float = 0.0
@export var loop_to: float = 0.0
## Le buste se penche pour atteindre un point trop loin (degrés au plus).
@export var max_lean: float = 35.0
## Et les genoux plient jusqu'à abaisser le bassin de max_drop (m) vers un point trop bas.
@export var max_drop: float = 0.0
## Au-delà (m, depuis les épaules), la main lâche prise et revient.
@export var max_distance: float = 3.6
## L'objet tenu quitte la main au contact (lancer) : masqué pendant cette durée (s).
@export var release_item: float = 0.0
@export var keys: Array[ActionKey] = []
## Étapes de l'autre main (facultatif).
@export var other_keys: Array[ActionKey] = []


func uses_target() -> bool:
	for k: ActionKey in keys + other_keys:
		if k.anchor == ActionKey.Anchor.TARGET:
			return true
	return false
