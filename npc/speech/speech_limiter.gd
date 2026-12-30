class_name SpeechLimiter
extends RefCounted
## Débit de parole par pair : une réserve de phrases qui se remplit avec le temps, et un délai entre
## deux sifflets. Un peu plus large chez l'hôte (host) que chez le joueur : ce que l'un accepte, l'autre l'accepte. L'hôte s'en sert contre l'inondation, le joueur local pour ne pas siffler dans le vide.

var _tuning: SpeechTuning
var _slack: float = 1.0
var _extra: int = 0
## Pair -> réserve de phrases, instant du dernier calcul, instant du dernier sifflet (s).
var _tokens: Dictionary[int, float] = {}
var _seen: Dictionary[int, float] = {}
var _whistled: Dictionary[int, float] = {}


func _init(tuning: SpeechTuning, host: bool = false) -> void:
	_tuning = tuning
	if host:
		_slack = tuning.host_slack
		_extra = tuning.host_extra_burst


## Vrai si ce pair peut se faire entendre maintenant (compte la demande).
func accept(peer: int, kind: StringName, now: float) -> bool:
	if kind == Utterance.WHISTLE:
		if now - float(_whistled.get(peer, -INF)) < _tuning.whistle_interval * _slack:
			return false
		_whistled[peer] = now
		return true
	var full: float = float(_tuning.burst + _extra)
	var tokens: float = float(_tokens.get(peer, full))
	tokens += (now - float(_seen.get(peer, now))) / maxf(_tuning.refill_seconds * _slack, 0.01)
	tokens = minf(tokens, full)
	_seen[peer] = now
	_tokens[peer] = tokens - 1.0 if tokens >= 1.0 else tokens
	return tokens >= 1.0


func forget(peer: int) -> void:
	_tokens.erase(peer)
	_seen.erase(peer)
	_whistled.erase(peer)
