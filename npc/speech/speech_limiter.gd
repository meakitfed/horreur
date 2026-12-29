class_name SpeechLimiter
extends RefCounted
## Débit de parole par pair : une réserve de phrases qui se remplit avec le temps, et un délai entre
## deux sifflets. L'hôte s'en sert contre l'inondation, le joueur local pour ne pas siffler dans le vide.

var _tuning: SpeechTuning
## Pair -> réserve de phrases, instant du dernier calcul, instant du dernier sifflet (s).
var _tokens: Dictionary[int, float] = {}
var _seen: Dictionary[int, float] = {}
var _whistled: Dictionary[int, float] = {}


func _init(tuning: SpeechTuning) -> void:
	_tuning = tuning


## Vrai si ce pair peut se faire entendre maintenant (compte la demande).
func accept(peer: int, kind: StringName, now: float) -> bool:
	if kind == Utterance.WHISTLE:
		if now - float(_whistled.get(peer, -INF)) < _tuning.whistle_interval:
			return false
		_whistled[peer] = now
		return true
	var tokens: float = float(_tokens.get(peer, float(_tuning.burst)))
	tokens += (now - float(_seen.get(peer, now))) / maxf(_tuning.refill_seconds, 0.01)
	tokens = minf(tokens, float(_tuning.burst))
	_seen[peer] = now
	_tokens[peer] = tokens - 1.0 if tokens >= 1.0 else tokens
	return tokens >= 1.0


func forget(peer: int) -> void:
	_tokens.erase(peer)
	_seen.erase(peer)
	_whistled.erase(peer)
