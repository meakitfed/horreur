# Module de base des monstres

## Dans le monde généré
L'étape `procgen/monster` fait apparaître chaque monstre de `MonsterRegistry.DEFS` selon sa `MonsterDef`
(`count`, `min_player_distance`, `min_spacing`, `biomes`, `settings`), sur un point de route, de façon
déterministe. Résultat dans `ctx.monsters`. `main.gd` y prend les monstres pour rendre la vue au joueur
si G est pressé pendant une capture.

## Hors du monde généré
Instancier la scène du monstre (ex. `monsters/grand_maigre/grand_maigre.tscn`) posée sur le sol,
**dans la zone couverte par un navmesh**.

## Composition d'un monstre
Racine `Monster` (cerveau : machine à états, pilotage du `NavigationAgent3D`). Enfants : `NavAgent`,
`Locomotion` (`MonsterLocomotion`, à dériver pour animer un modèle), `Perception`, `Audio`, `Attack`, `LampFx`.
Un enfant absent de la scène est créé avec son comportement de base. États de base (`states/`) :
`Monster.WANDER`, `LISTEN`, `INVESTIGATE`, `STALK`, `CHASE`, `ATTACK`, `SEARCH`, `RECOVER`, `HIT` ; un monstre les
remplace ou en ajoute en surchargeant `_state_scripts()`.

## Prérequis
- **Navmesh** : un `NavigationRegion3D` cuit (carte de navigation par défaut du monde). Rayon d'agent
  0,25 à 0,3 m pour passer les portes. Sans navmesh, le monstre reste sur place.
- **Joueur** : groupe `"player"` (ou export `player`). Sa lampe = premier `SpotLight3D` trouvé sous lui,
  ses yeux = premier `Camera3D`. Plusieurs joueurs : la `Perception` choisit la cible (`player`) = le joueur
  vu le plus proche, verrouillée pendant `STALK`/`CHASE`/`ATTACK` ; l'ouïe écoute tous les joueurs. Un joueur
  peut exposer `is_local_player()` : seule la lampe du joueur local vacille, et la séquence de capture
  (caméra, écran noir, gel) ne se joue que sur la machine de la victime.
- **Réseau** : le cerveau ne tourne que si `multiplayer.is_server()` (vrai en solo). Ailleurs, le monstre est
  une marionnette (`is_puppet()`) recopiée par le composant `NetSync` (`MonsterNetSync`) : position,
  vitesse, état, cibles publiques de la `Locomotion`, respiration, cliquetis, regard fixe, lueur, cris.
  Un nouveau réglage public de `Locomotion` ou d'`Audio` à voir chez les autres : l'ajouter à
  `MonsterNetSync._snapshot()` / `_rpc_state()`.
- **Collisions** : couche 1 pour le sol et les murs (`Perception.occlusion_mask`, `ground_mask` de la locomotion).
- **Audio** : bus `"SFX"` (repli sur `"Master"`).

## Signaux (sur la racine `Monster`)
| Signal | Quand |
|---|---|
| `player_caught(player)` | fin de la séquence d'attaque, écran noir |
| `player_detected(player)` | début de la traque |
| `chase_started` | il charge |
| `lost_player(last_known_position)` | trace perdue, il fouille |
| `state_changed(old, new)` | tout changement d'état (identifiants `StringName`) |
| `presence_changed(intensity)` | proximité ressentie 0..1 |

Méthodes utiles : `alert_to(position, loudness)` (un bruit du monde l'attire), `get_presence()`,
`get_state_name()`, `change_state(Monster.CHASE)`.

## Coups (armes)
`apply_hit(MonsterHit)` (hôte) : étourdi `stun` s avec recul `knockback`, puis fuit loin d'`origin`
pendant `flee` s (état `HIT`), puis reprend sa ronde ; ignoré pendant une saisie. Commun aux monstres
procéduraux (`ProcMonster.apply_hit`) ; tous sont dans le groupe `MonsterHit.GROUP` (« monster »).

## Conséquence de la capture (laissée au jeu)
La séquence fige le joueur, bascule sur la caméra du monstre puis fond au noir. Avec `Attack.auto_release`
(par défaut), la vue est rendue après `Attack.release_delay` s et le monstre s'éloigne (`RECOVER`).
Sinon, sur `player_caught`, faire ce que le jeu décide puis appeler `monster.attack.release()`.

## Lampe qui vacille
`LampFx` module `light_energy` de la lampe du joueur quand le monstre est proche (énergie d'origine gardée dans
la meta `monster_base_energy`). Désactiver : export `affect_player_flashlight = false` sur `Monster`.

## Réglages
Exports de `Monster` : vitesses (`prowl_speed`, `chase_speed`...), `stutter`, `wander_radius`, `stalk_distance`,
`charge_distance`, `stalk_time_min/max`, `stare_flashlight_multiplier`, `lose_sight_time`, `grab_range`,
`search_radius/duration`, `recover_time`. Sens : exports de `Perception`. Par monstre dans le monde :
`MonsterDef.settings` (`"chase_speed"`, `"Perception:sight_range"`...).

## Tester
- Tests headless : `tests/test_grand_maigre.gd`, `tests/test_monster_registry.gd` (via `tests/run_all.gd`).
- Bac à sable du Grand Maigre : `monsters/grand_maigre/sandbox/monster_sandbox.tscn` (F3 : infos).
