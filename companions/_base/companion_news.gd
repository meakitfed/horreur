class_name CompanionNews
extends RefCounted
## Hôte : messages courts aux grands moments (PRE-2, MAI-6, DAN-7) : l'ami, le maître, le sacrifice, la blessure,
## la mort. Le reste se lit sur son corps. Créer : CompanionNews.new(companion), à garder tant qu'il vit.

const FRIEND := "%s vous fait confiance : il est votre ami."
const MASTER := "%s vous a choisi : vous êtes son maître."
const NOT_MASTER := "%s ne vous suit plus."
const SAVED_YOU := "%s s'est jeté sur le monstre pour vous sauver !"
const SAVED_OTHER := "%s s'est jeté sur le monstre pour sauver %s !"
const DOWNED := "%s est gravement blessé : un bandage, vite !"
const SAVED := "%s est sauvé."
const DIED := "%s est mort."
const DIED_FOR_YOU := "%s est mort. Il vous avait sauvé la vie."
const SOMEONE := "un joueur"

var _companion: Companion
## Joueurs à qui l'amitié a déjà été annoncée.
var _friends: Dictionary[int, bool] = {}


func _init(companion: Companion) -> void:
	_companion = companion
	companion.cared.connect(_on_cared)
	companion.level_changed.connect(_on_level)
	companion.master_changed.connect(_on_master)
	companion.sacrificed.connect(_on_sacrifice)
	companion.downed_changed.connect(_on_downed)
	companion.revived.connect(_on_revived)
	companion.died.connect(_on_died)


func _on_cared(peer: int, event: CareEvent) -> void:
	if not event.message.is_empty():
		_companion.survival.items.tell(peer, event.message)


func _on_level(peer: int, old: BondLevel, new: BondLevel) -> void:
	if new.protects and not old.protects and not _friends.has(peer):
		_friends[peer] = true
		_tell(peer, FRIEND)


func _on_master(old: int, new: int) -> void:
	_tell(old, NOT_MASTER)
	_tell(new, MASTER)


func _on_sacrifice(peer: int, _monster: Node3D) -> void:
	var hero: String = _companion.mind.player_names().get(peer, SOMEONE)
	for other: int in _companion.mind.available():
		if other == peer:
			_tell(other, SAVED_YOU)
		else:
			_companion.survival.items.tell(other, SAVED_OTHER % [_companion.dog_name, hero])


func _on_died() -> void:
	for peer: int in _companion.mind.available():
		_tell(peer, DIED_FOR_YOU if peer == _companion.mind.saved_peer else DIED)


func _on_downed(down: bool) -> void:
	if down:
		for peer: int in _companion.mind.available():
			_tell(peer, DOWNED)


## Celui qui l'a soigné a déjà sa réponse (CompanionCare).
func _on_revived(by_peer: int) -> void:
	for peer: int in _companion.mind.available():
		if peer != by_peer:
			_tell(peer, SAVED)


## Rien à un joueur mort ou parti : son chien le pleure, il n'a pas « changé de maître ».
func _tell(peer: int, text: String) -> void:
	if _companion.mind.available().has(peer):
		_companion.survival.items.tell(peer, text % _companion.dog_name)
