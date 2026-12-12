class_name NetConfig
extends RefCounted
## Réglages du réseau. Pour passer à un vrai App ID Steam : changer APP_ID (et rien d'autre).

## 480 = « Spacewar », l'App ID de test de Valve (gratuit, partagé par tous les développeurs).
const APP_ID: int = 480
const MAX_PLAYERS: int = 4
## Clé posée sur nos lobbies : les autres jeux sous l'App ID 480 n'ont pas cette clé.
const LOBBY_KEY: String = "horreur"
const ENET_PORT: int = 24480
## Délai avant de déclarer un pair ENet perdu (ms, min et max d'ENet). Par défaut ENet coupe après
## ~5 s sans réponse : une génération de monde qui bloque le fil principal quelques secondes
## (étapes lourdes, machine chargée) faisait tomber le client. Steam tolère aussi de tels creux.
const ENET_TIMEOUT_MIN_MS: int = 20000
const ENET_TIMEOUT_MAX_MS: int = 60000
## Envoi de l'état des joueurs et des monstres (par seconde).
const STATE_RATE: float = 20.0


## Version du build (project.godot, application/config/version). Deux builds différents ne génèrent
## pas forcément le même monde : on refuse de mélanger les versions.
static func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0.0.0"))


## Pair ENet id tout juste connecté : délai de déconnexion allongé (ENET_TIMEOUT_*). Rien hors ENet.
static func tune_enet(mp: MultiplayerPeer, id: int) -> void:
	var enet: ENetMultiplayerPeer = mp as ENetMultiplayerPeer
	if enet != null and enet.get_peer(id) != null:
		enet.get_peer(id).set_timeout(32, ENET_TIMEOUT_MIN_MS, ENET_TIMEOUT_MAX_MS)
