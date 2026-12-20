class_name UndergroundSoundType
extends RefCounted
## Archétype de son d'ambiance du souterrain, joué par des émetteurs spatialisés posés dans les
## zones (UndergroundSoundPlacer) et animés par UndergroundSoundscape. Une ligne de
## UndergroundSoundTypes.list() par archétype.

## LOOP : boucle tant que l'auditeur est à portée (vent). ONESHOT : rejoué à intervalle irrégulier
## (gouttes, craquements). RARE : bruit inexpliqué, au plus un à la fois dans tout le souterrain,
## loin de l'auditeur (UndergroundSoundscape.RARE_EVERY).
enum Mode { LOOP, ONESHOT, RARE }
## Où poser l'émetteur dans la zone : sous la voûte, contre une paroi, au milieu du passage.
enum Anchor { CEILING, WALL, CENTER }

var id: StringName
var mode: int = Mode.ONESHOT
var anchor: int = Anchor.CEILING
## Sons : chemins res:// (assets existants) ou « synth:<nom>[:variante] » (UndergroundSoundSynth).
var streams: PackedStringArray = PackedStringArray()
## Chance d'un émetteur par zone (mêmes clés que UndergroundDecorType.chances).
var chances: Dictionary[StringName, float] = {}
## Intervalle entre deux déclenchements (s) pour ONESHOT.
var interval := Vector2(6.0, 15.0)
var volume_db: float = -8.0
var pitch := Vector2(0.9, 1.1)
## Portée (m) et taille de la source (AudioStreamPlayer3D.unit_size).
var max_distance: float = 20.0
var unit_size: float = 3.0
## Filtre passe-bas d'éloignement (Hz) : sons étouffés par la terre.
var filter_hz: float = 5000.0


static func make(p_id: StringName, p_mode: int, p_anchor: int, p_streams: PackedStringArray, p_chances: Dictionary,
		p_interval := Vector2(6.0, 15.0), p_volume_db: float = -8.0, p_max_distance: float = 20.0) -> UndergroundSoundType:
	var t := UndergroundSoundType.new()
	t.id = p_id
	t.mode = p_mode
	t.anchor = p_anchor
	t.streams = p_streams
	for k: Variant in p_chances:
		t.chances[StringName(k)] = float(p_chances[k])
	t.interval = p_interval
	t.volume_db = p_volume_db
	t.max_distance = p_max_distance
	return t


## Réglages optionnels chaînables.
func tone(p_pitch: Vector2, p_unit_size: float = 3.0, p_filter_hz: float = 5000.0) -> UndergroundSoundType:
	pitch = p_pitch
	unit_size = p_unit_size
	filter_hz = p_filter_hz
	return self


func chance_in(z: UndergroundZone) -> float:
	if z.kind == &"room":
		var k := StringName("room:%s" % z.room_type)
		if chances.has(k):
			return chances[k]
	return chances.get(z.kind, 0.0)
