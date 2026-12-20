class_name UndergroundSoundTypes
extends RefCounted
## Registre des sons d'ambiance du souterrain. Ajouter un son : une ligne dans _build() (+ une
## ligne dans docs/CATALOGUE.md, section 6). Un vrai enregistrement remplace un son synthétique en
## mettant son chemin res:// dans `streams` (les deux peuvent cohabiter : tirage au hasard).
## La goutte est aussi accrochée aux flaques (UndergroundDecorTypes, `sound`).


static var _list: Array[UndergroundSoundType] = []


static func list() -> Array[UndergroundSoundType]:
	if _list.is_empty():
		_list = _build()
	return _list


static func by_id(id: StringName) -> UndergroundSoundType:
	for t: UndergroundSoundType in list():
		if t.id == id:
			return t
	return null


static func _build() -> Array[UndergroundSoundType]:
	return [
		UndergroundSoundType.make(&"goutte", UndergroundSoundType.Mode.ONESHOT, UndergroundSoundType.Anchor.CEILING, PackedStringArray(["synth:drip:0", "synth:drip:1", "synth:drip:2"]),
			{&"gallery": 0.15, &"dead_end": 0.3, &"room": 0.25}, Vector2(1.8, 7.0), -12.0, 14.0).tone(Vector2(0.85, 1.25), 2.0),
		UndergroundSoundType.make(&"craquement_bois", UndergroundSoundType.Mode.ONESHOT, UndergroundSoundType.Anchor.CEILING, PackedStringArray(["synth:creak:0", "synth:creak:1", "res://assets/audio/steps/wood02.ogg"]),
			{&"gallery": 0.25, &"junction": 0.3, &"room:depot": 0.9, &"room:chambre": 0.4, &"entrance": 0.3}, Vector2(14.0, 40.0), -9.0, 24.0).tone(Vector2(0.55, 0.95), 3.0, 2500.0),
		UndergroundSoundType.make(&"grondement", UndergroundSoundType.Mode.ONESHOT, UndergroundSoundType.Anchor.CEILING, PackedStringArray(["synth:rumble:0", "synth:rumble:1"]),
			{&"room:effondree": 1.0, &"room:front": 0.5, &"dead_end": 0.2}, Vector2(35.0, 110.0), -3.0, 45.0).tone(Vector2(0.7, 1.0), 8.0, 900.0),
		UndergroundSoundType.make(&"cailloux", UndergroundSoundType.Mode.ONESHOT, UndergroundSoundType.Anchor.WALL, PackedStringArray(["synth:pebbles:0", "synth:pebbles:1", "res://assets/audio/steps/stone01.ogg"]),
			{&"room:effondree": 0.9, &"room:front": 0.6, &"junction": 0.15, &"dead_end": 0.25}, Vector2(18.0, 60.0), -8.0, 22.0).tone(Vector2(0.75, 1.2), 2.5),
		UndergroundSoundType.make(&"vent_galerie", UndergroundSoundType.Mode.LOOP, UndergroundSoundType.Anchor.CENTER, PackedStringArray(["res://assets/audio/wind_loop.wav"]),
			{&"entrance": 1.0, &"junction": 0.25}, Vector2.ZERO, -16.0, 26.0).tone(Vector2(0.55, 0.7), 4.0, 700.0),
		UndergroundSoundType.make(&"plainte_bois", UndergroundSoundType.Mode.ONESHOT, UndergroundSoundType.Anchor.CEILING, PackedStringArray(["synth:groan:0"]),
			{&"room:chambre": 0.5, &"room:depot": 0.4, &"gallery": 0.06}, Vector2(50.0, 140.0), -7.0, 30.0).tone(Vector2(0.8, 1.05), 5.0, 1800.0),
		# Inexpliqués : rares, loin, jamais deux à la fois.
		UndergroundSoundType.make(&"coups_lointains", UndergroundSoundType.Mode.RARE, UndergroundSoundType.Anchor.WALL, PackedStringArray(["synth:knock:0", "synth:knock:1"]),
			{&"dead_end": 0.6, &"room": 0.4}, Vector2.ZERO, -6.0, 40.0).tone(Vector2(0.85, 1.0), 6.0, 1200.0),
		UndergroundSoundType.make(&"souffle", UndergroundSoundType.Mode.RARE, UndergroundSoundType.Anchor.CENTER, PackedStringArray(["synth:breath:0"]),
			{&"dead_end": 0.5, &"room:front": 0.4}, Vector2.ZERO, -10.0, 22.0).tone(Vector2(0.8, 0.95), 3.0, 2200.0),
		UndergroundSoundType.make(&"trainee", UndergroundSoundType.Mode.RARE, UndergroundSoundType.Anchor.CENTER, PackedStringArray(["synth:drag:0"]),
			{&"gallery": 0.15, &"room": 0.3, &"junction": 0.2}, Vector2.ZERO, -8.0, 32.0).tone(Vector2(0.8, 1.0), 4.0, 1600.0),
	]
