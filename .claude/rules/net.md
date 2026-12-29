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
- Personnage : autoload `CharacterSync` (choix -> hôte -> liste diffusée) remplit `CharacterChoice` ;
  le corps (`player/character/PlayerAvatar`) suit son état d'animation (`_rpc_state`, dernier argument)
  et ses gestes (`_rpc_gesture`), jamais d'os sur le réseau. Regard : `docs/personnages/REGARD.md`.
- Voix : `VoiceCapture` (micro ouvert ou V) -> `Net.send_voice` -> `VoicePlayback` (bus `Voice`).
- Voix -> texte (`net/voice/text/`, option, écoute permanente) : `VoiceCapture.captured` -> `VoiceText` (sous la racine, garde
  `SpeechEngine` chargé : moteur_voix.exe, Parakeet v3 local, découpe aux pauses) -> `VoiceText.shared(tree).phrase_said`.
  `VoiceTextOverlay` branche le micro et affiche le texte si `Settings.voice_text_shown`. Moteur : `tools/voix/moteur/compiler.ps1` (-> `build/voix`, à lancer une
  fois pour l'éditeur ; la CI le joint au zip). Modèle : `SpeechModel`, téléchargé dans `user://voix`.
- Règle : un état visible par tous est soit déterministe (graine), soit envoyé par l'hôte.

Interaction : un `Interactable` (`prompt`, signal `interacted(by)`) enfant d'un `CollisionObject3D`
(couche 1, ou `Interactable.LAYER` s'il ne bloque pas). `InteractionRay` sous `Head/Camera3D` : 2,5 m, touche E (Area3D sans interaction ignorées) ; `InteractionPrompt` : réticule + « [touche]  texte ».
`Interactable.gesture` (`door`, `switch`, `pickup`… : `HandAction`) : le rayon fait jouer le geste vers le point visé
(`player.begin_gesture(kind, point)`, seuls id et point passent) puis agit au contact. Mains : `docs/personnages/MAINS.md`. Portes : jamais poussées par le joueur, mais le battant qui bouge le traverse (collé contre, E marche) ; l'interaction envoie l'état voulu (`HouseDoor.net_set_open`).
Menus : `main_menu.tscn` (scène principale), lobby, `pause_menu` (Échap), `OptionsPanel`, `Settings` (`user://settings.cfg`).
