class_name Utterance
extends RefCounted
## Une parole (ou un sifflet) telle que l'hôte l'a entendue : qui, quoi, d'où, vers quoi. Construite par
## SpeechBus, distribuée aux NpcListener à portée, interprétée par OrderParser.

## Sources possibles (kind).
const VOICE: StringName = &"voice"
const TEXT: StringName = &"text"
const WHISTLE: StringName = &"whistle"
const KINDS: Array[StringName] = [VOICE, TEXT, WHISTLE]

## Texte tel que dit ou tapé ; vide pour un sifflet.
var text: String = ""
## Texte normalisé (TextNormalizer.clean).
var clean: String = ""
var kind: StringName = TEXT
## Pair du joueur qui parle.
var peer: int = 1
var speaker: Node3D
## Position de la bouche (monde).
var position: Vector3 = Vector3.ZERO
## Point visé par le joueur, INF si aucun.
var aim_point: Vector3 = Vector3.INF
## Chemin absolu (chez l'hôte) du corps visé, vide si aucun.
var aim_node_path: NodePath = NodePath()
## Portée (m).
var radius: float = 0.0
## Tapé fort : « ! » ou tout en majuscules. Jamais à la voix : la ponctuation y est inventée par la reconnaissance.
var loud: bool = false
## Dite au PNJ qui vient de l'interpréter (son nom y est, ou c'est un sifflet) ; récrit par OrderParser.parse
## pour chaque PNJ, donc à lire pendant NpcListener.heard.
var addressed: bool = false
## Dite aussi (ou seulement) à un joueur ; même règle.
var with_player: bool = false


static func create(p_text: String, p_kind: StringName = TEXT) -> Utterance:
	var u := Utterance.new()
	u.text = p_text
	u.kind = p_kind
	u.clean = TextNormalizer.clean(p_text)
	u.loud = p_kind == TEXT and is_loud(p_text)
	return u


## Un point d'exclamation, ou au moins trois lettres toutes en majuscules.
static func is_loud(p_text: String) -> bool:
	if p_text.contains("!"):
		return true
	var letters: int = 0
	for c: String in p_text:
		if c.to_lower() != c.to_upper():
			letters += 1
			if c != c.to_upper():
				return false
	return letters >= 3


func has_aim() -> bool:
	return aim_point.is_finite()
