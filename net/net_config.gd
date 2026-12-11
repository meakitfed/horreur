class_name NetConfig
extends RefCounted
## Réglages du réseau. Pour passer à un vrai App ID Steam : changer APP_ID (et rien d'autre).

## 480 = « Spacewar », l'App ID de test de Valve (gratuit, partagé par tous les développeurs).
const APP_ID: int = 480
const MAX_PLAYERS: int = 4
## Clé posée sur nos lobbies : les autres jeux sous l'App ID 480 n'ont pas cette clé.
const LOBBY_KEY: String = "horreur"
const ENET_PORT: int = 24480
## Envoi de l'état des joueurs et des monstres (par seconde).
const STATE_RATE: float = 20.0


## Version du build (project.godot, application/config/version). Deux builds différents ne génèrent
## pas forcément le même monde : on refuse de mélanger les versions.
static func version() -> String:
	return str(ProjectSettings.get_setting("application/config/version", "0.0.0"))
