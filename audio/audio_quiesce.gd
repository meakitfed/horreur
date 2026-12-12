class_name AudioQuiesce
extends RefCounted
## Fin d'un lecteur à flux généré (AudioStreamGenerator : voix des joueurs, sifflement d'oreille).
## La lecture d'un générateur ne tient qu'un pointeur brut vers sa ressource (Godot 4.7,
## AudioStreamGeneratorPlayback::generator) et le fil de mixage l'appelle encore pendant le fondu
## de sortie qui suit l'arrêt. Libérer le lecteur libérait aussi la ressource : le fil audio lisait
## alors de la mémoire libérée (violation d'accès au retour au menu quand l'hôte quitte, ou à la
## fermeture). On arrête donc la lecture et on garde la ressource en vie un moment.
## Garde dans les métadonnées d'Engine, pas dans une variable statique : à la fermeture, les
## variables statiques des scripts sont libérées avant l'arrêt du serveur audio, Engine après.

## Durée de garde (ms) : bien plus que quelques tampons de mixage.
const KEEP_MS: int = 2000
const META: StringName = &"audio_quiesce_kept"


## À appeler à la sortie de l'arbre d'un lecteur qui joue un générateur.
static func retire(player: Node) -> void:
	var stream: AudioStream = player.get(&"stream")
	player.call(&"stop")
	if stream == null:
		return
	if not Engine.has_meta(META):
		Engine.set_meta(META, [])
	var kept: Array = Engine.get_meta(META)
	var now: int = Time.get_ticks_msec()
	while not kept.is_empty() and now - int((kept[0] as Array)[1]) > KEEP_MS:
		kept.pop_front()
	kept.append([stream, now])
