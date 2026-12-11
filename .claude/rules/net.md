---
paths:
  - "net/**"
  - "menu/**"
  - "player/**"
  - "main.gd"
  - "interaction/**"
  - "monsters/_base/monster_net_sync.gd"
---
# Réseau (`net/`) et interaction

Coop P2P Steam (App ID de test 480, `NetConfig`), 4 joueurs max, vocal de proximité.
- Autoload `Net` : lobby Steam amis seulement + `SteamMultiplayerPeer`, invitations, `roster`, version
  (un client d'une autre version est refusé), `session_seed`. ENet local pour le dev : `--net-enet`.
- Le monde n'est jamais envoyé : chaque machine le génère avec la graine de l'hôte.
  `NetPeers.loaded` / `world_ready` : à qui envoyer.
- Hôte = autorité : cerveau des monstres (`MonsterNetSync` ailleurs), graine, météo. Chaque joueur
  (`Players/<id>`) est piloté par sa machine (`_rpc_state`), interpolé ailleurs.
- Interactions : `Interactable.request()` passe par `NetInteract`, rejouée chez tous. Objet streamé :
  adresse stable via un ancêtre `net_route_interact(it) -> [nœud, &"net_méthode", args]`.
- Voix : `VoiceCapture` (micro ouvert ou V) -> `Net.send_voice` -> `VoicePlayback` (bus `Voice`).
- Règle : un état visible par tous est soit déterministe (graine), soit envoyé par l'hôte.

Interaction : un `Interactable` (`prompt`, signal `interacted(by)`) enfant d'un `CollisionObject3D`
(couche 1, ou `Interactable.LAYER` s'il ne bloque pas). `InteractionRay` sous `Head/Camera3D` : 2,2 m, touche E.
Menus : `main_menu.tscn` (scène principale), lobby, `pause_menu` (Échap), `OptionsPanel`, `Settings` (`user://settings.cfg`).
