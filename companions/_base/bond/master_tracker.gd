class_name MasterTracker
extends RefCounted
## Choisit le maître : un seul, ou aucun (0). Stable : il faut le dépasser nettement et longtemps.

## 0 : aucun.
signal changed(old: int, new: int)
## Le maître est mort ou parti : le compagnon le pleure.
signal mourning_started(peer: int)
signal mourning_ended(peer: int)

var master: int = 0
## Maître pleuré, 0 s'il n'y en a pas. S'il revient avant la fin du deuil, il redevient maître.
var mourned: int = 0
var mourning_left: float = 0.0

var _def: CompanionDef
var _tuning: BondTuning
## Prétendant en cours et temps depuis lequel il remplit les conditions.
var _rival: int = 0
var _rival_time: float = 0.0
## A perdu son maître : adopte le suivant plus facilement.
var _orphan: bool = false


func _init(def: CompanionDef) -> void:
	_def = def
	_tuning = def.bond


## available : joueurs vivants et présents dans la partie.
func tick(delta: float, book: BondBook, available: PackedInt32Array) -> void:
	if master != 0 and not available.has(master):
		_start_mourning()
	if mourned != 0:
		_mourn(delta, available)
		return
	if master != 0 and book.score(master) < _tuning.master_lose_score:
		_set_master(0)
	# Le prétendant en cours garde sa place tant qu'il convient : deux rivaux proches ne se bloquent pas.
	var candidate: int = _rival
	if not available.has(_rival) or not _can_take_over(book, _rival):
		candidate = _best(book, available, true)
		if candidate != 0 and not _can_take_over(book, candidate):
			candidate = 0
	if candidate != _rival:
		_rival = candidate
		_rival_time = 0.0
	if candidate == 0:
		return
	_rival_time += delta
	if _rival_time >= (_tuning.master_gain_time if master == 0 else _tuning.master_switch_time):
		_set_master(candidate)


## Joueur présent qu'il aime le plus, qu'il puisse être maître ou non (0 : personne).
func favourite(book: BondBook, available: PackedInt32Array) -> int:
	return _best(book, available, false)


func _best(book: BondBook, available: PackedInt32Array, eligible_only: bool) -> int:
	var best: int = 0
	var best_score: float = -INF
	for peer: int in available:
		if peer == master or (eligible_only and not _eligible(book, peer)):
			continue
		var value: float = book.score(peer)
		if value > best_score:
			best = peer
			best_score = value
	if not eligible_only and master != 0 and available.has(master) and book.score(master) >= best_score:
		return master
	return best


func _eligible(book: BondBook, peer: int) -> bool:
	var needed: StringName = _tuning.heir_level if _orphan else _tuning.master_level
	var score: float = _tuning.heir_score if _orphan else _tuning.master_score
	return book.level_index(peer) >= _def.level_index(needed) and book.score(peer) >= score


## Éligible et, s'il y a un maître, assez loin devant lui.
func _can_take_over(book: BondBook, peer: int) -> bool:
	if peer == 0 or not _eligible(book, peer):
		return false
	return master == 0 or book.score(peer) >= book.score(master) + _tuning.master_margin


func _start_mourning() -> void:
	mourned = master
	mourning_left = _tuning.mourning_time
	_set_master(0)
	mourning_started.emit(mourned)


func _mourn(delta: float, available: PackedInt32Array) -> void:
	var peer: int = mourned
	mourning_left -= delta
	if available.has(peer):
		_end_mourning(peer)
		_set_master(peer)
	elif mourning_left <= 0.0:
		_orphan = true
		_end_mourning(peer)


func _end_mourning(peer: int) -> void:
	mourned = 0
	mourning_left = 0.0
	mourning_ended.emit(peer)


func _set_master(peer: int) -> void:
	var old: int = master
	master = peer
	_rival = 0
	_rival_time = 0.0
	if peer != 0:
		_orphan = false
	changed.emit(old, peer)
