class_name UndergroundSpotsMemo
extends UndergroundDecorSpots
## UndergroundDecorSpots dont les réponses sont notées dans l'ordre des appels (WorldMemo), puis
## relues dans ce même ordre : la génération étant déterministe, elle repose les mêmes questions.
## Chercher un emplacement dans le champ de terre est le plus gros du temps de l'étape. Une réponse
## tirée au hasard garde aussi l'état du générateur, pour que la suite du tirage soit la même.

var _memo: WorldMemo
var _key: String = ""
var _replay: bool = false
var _log: Array = []
var _at: int = 0
## > 0 : appel interne d'une question déjà en cours (seule la question extérieure est notée).
var _depth: int = 0


func attach(memo: WorldMemo) -> void:
	_memo = memo
	_key = "mine/%d/ambiance" % net.id
	_replay = memo.has(_key)
	if _replay:
		_log = memo.fetch(_key)


func save() -> void:
	if _replay:
		assert(_at == _log.size(), "UndergroundSpotsMemo : %d réponses lues sur %d" % [_at, _log.size()])
	else:
		_memo.put(_key, _log)
	_log = []


func _next(rng: RandomNumberGenerator = null) -> Variant:
	var r: Array = _log[_at]
	_at += 1
	if rng != null:
		rng.state = r[1]
	return r[0]


func _note(v: Variant, rng: RandomNumberGenerator = null) -> void:
	_depth -= 1
	if _depth == 0 and _memo != null and _memo.recording:
		_log.append([v, rng.state] if rng != null else [v])


func walk(c: UndergroundNetwork.Cell) -> Vector3:
	if _replay:
		return _next()
	_depth += 1
	var v: Vector3 = super.walk(c)
	_note(v)
	return v


func march(p: Vector3, d: Vector3, reach: float = REACH) -> Vector3:
	if _replay:
		return _next()
	_depth += 1
	var v: Vector3 = super.march(p, d, reach)
	_note(v)
	return v


func value(p: Vector3) -> float:
	if _replay:
		return _next()
	_depth += 1
	var v: float = super.value(p)
	_note(v)
	return v


func mesh_floor(x: float, z: float, y: float) -> float:
	if _replay:
		return _next()
	_depth += 1
	var v: float = super.mesh_floor(x, z, y)
	_note(v)
	return v


func floor_below(x: float, z: float, y_from: float) -> float:
	if _replay:
		return _next()
	_depth += 1
	var v: float = super.floor_below(x, z, y_from)
	_note(v)
	return v


func floor_by_wall(c: UndergroundNetwork.Cell, rng: RandomNumberGenerator, r: float, h: float) -> Array:
	if _replay:
		return _next(rng)
	_depth += 1
	var v: Array = super.floor_by_wall(c, rng, r, h)
	_note(v, rng)
	return v


func on_wall(c: UndergroundNetwork.Cell, rng: RandomNumberGenerator, hy: float) -> Array:
	if _replay:
		return _next(rng)
	_depth += 1
	var v: Array = super.on_wall(c, rng, hy)
	_note(v, rng)
	return v


func corner(c: UndergroundNetwork.Cell, rng: RandomNumberGenerator, size: float) -> PackedVector3Array:
	if _replay:
		return _next(rng)
	_depth += 1
	var v: PackedVector3Array = super.corner(c, rng, size)
	_note(v, rng)
	return v
