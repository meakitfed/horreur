# Le Grand Maigre
> Créature décharnée à quatre membres trop longs qui rôde sur les routes, observe longuement le joueur, puis charge à quatre pattes.

*Spec rétro-écrite à partir de l'implémentation existante (aucun comportement ajouté).*

## Apparence
- Corps décharné, peau grise pâle, extrémités sombres, os saillants, griffes noires, dents jaunies, gencives rouges.
- Quatre membres très longs (bras ≈ 2,2 m, jambes ≈ 1,95 m + pied), dos bossu, cou long, tête qui peut pivoter presque à l'envers.
- Yeux à reflet animal dont la lueur varie selon l'état.
- Modèle, squelette et textures procéduraux (`grand_maigre_rig.gd`), aucun fichier importé.

## Rôle et apparition
- Rôdeur permanent : un exemplaire dans le monde (`grand_maigre.tres`).
- Apparaît sur un point de route (couvert par le navmesh), à 60 m au moins du joueur, tous biomes.
- Placement déterministe pour une graine donnée.

## Mouvement
- Se déplace sur le navmesh, à quatre pattes, avec des appuis posés au sol par raycast (un membre à la fois en rôdant, par paires diagonales en charge).
- Démarche saccadée en rôdant : arrêts nets, puis élans.
- Se dresse sur les pattes arrière pour observer, se ramasse au ras du sol pour ramper, se tord dans les passages étroits (portes), ne se dresse pas sous un plafond bas.
- Vitesses : rôder 1,4 m/s, enquêter 2,2, traquer 1,8, fouiller 2,6, charge 7,2 (le joueur marche à 2,4 et sprinte à 4,2), retraite 3,5.

## Perception
- Vue : cône de 150° qui suit la tête, portée 20 m, 32 m si la lampe du joueur est allumée. Une lampe braquée sur lui le trahit même hors du cône. Murs bloquants.
- Sens de proximité : sent le joueur à moins de 2,2 m, même sans le voir.
- Attention 0..1 : monte tant qu'il voit le joueur (plus vite si la lampe est allumée, braquée sur lui, ou si le joueur bouge), redescend lentement sinon. Détection quand elle atteint 1.
- Ouïe : bruit selon l'allure du joueur (sprint 22 m, marche 11 m, accroupi 3 m), portée réduite à 45 % à travers un mur.

## Comportement (états → transitions)
- **WANDER** (rôder) : marche lente vers un point au hasard (rayon 22 m), tête basse. → LISTEN à l'arrivée, si bloqué, ou au hasard (5 %/s) ; → INVESTIGATE sur un bruit ou un joueur entrevu ; → STALK / CHASE à la détection.
- **LISTEN** (écouter) : se fige à demi dressé 2 à 5 s, tête qui claque d'une direction à l'autre, cliquetis. → INVESTIGATE sur un bruit ou un joueur entrevu ; → WANDER ensuite.
- **INVESTIGATE** (enquêter) : avance prudemment vers le bruit ou la silhouette. → LISTEN à l'arrivée ; → STALK / CHASE à la détection.
- **STALK** (traquer) : alterne OBSERVER (dressé, immobile, tête penchée verrouillée sur le joueur, râle) et RAMPER (se rapproche en arc, au ras du sol). La tension monte tant qu'il voit le joueur. → CHASE quand la tension atteint un seuil tiré entre 6 et 14 s (raccourci si la lampe le fixe ou si le joueur est près), si le joueur s'approche à moins de 6,5 m, ou s'il s'enfuit en sprintant ; → SEARCH après 6 s sans le voir.
- **CHASE** (charger) : armement de 0,6 s (se dresse, se tord, hurle), puis charge à quatre pattes. Suit la vraie position tant qu'il voit le joueur (et 1 s après), sinon la dernière position connue. → ATTACK à 1,9 m ; → SEARCH après 3,5 s sans le voir ; → STALK si le joueur est hors d'atteinte.
- **ATTACK** (saisir) : voir Attaque. → RECOVER quand la vue est rendue.
- **SEARCH** (fouiller) : va à la dernière position connue, puis inspecte 4 points dans un rayon de 9 m en s'arrêtant pour écouter, 22 s au plus. → CHASE / STALK s'il retrouve le joueur ; → WANDER ensuite.
- **RECOVER** (après l'attaque) : s'éloigne du joueur, sens coupés, pendant 12 s. → WANDER.

## Signaux au joueur
- Lampe torche du joueur qui vacille et se coupe de plus en plus quand il approche (de 14 m à 3 m).
- Respiration rauque (calme ou haletante), cliquetis de gorge plus fréquents quand il écoute ou fouille, pas lourds à griffes.
- Râle continu pendant l'observation, cri à la charge.
- Lueur des yeux de plus en plus forte : rôder 0,6, traquer 2,2, charger 4, saisir 5.

## Attaque et conséquence
- Déroulé : la vue bascule sur une caméra placée aux yeux du joueur, arrachée vers la créature ; la tête se projette jusqu'à remplir l'écran, mâchoire désarticulée, les doigts entrent dans le cadre ; secousse, cri, éclairs rouges, fondu au noir (≈ 1,75 s). Le joueur est figé.
- Conséquence actuelle : écran noir 2,5 s, puis la vue et le contrôle sont rendus au joueur et la créature s'éloigne (RECOVER).

## Contre-jeu
- Rester accroupi et immobile, lampe éteinte : moins visible, presque inaudible.
- Se cacher derrière un mur : bloque la vue, étouffe les bruits ; il fouille puis abandonne.
- Pendant la traque : ne pas le fixer à la lampe, ne pas s'approcher, ne pas fuir en sprintant (tout cela déclenche la charge).
- Le rendre hors d'atteinte (navmesh coupé) : il s'arrête et le fixe.

## Son
- Respiration en boucle, 4 cliquetis, 4 pas, râle d'observation, cri, son d'attaque (non spatialisé). Sons synthétisés (`tools/gen_monster_audio.py`), bus SFX.

## Paramètres (valeurs réglables, avec unités)
| Paramètre | Valeur |
|---|---|
| `prowl_speed` / `investigate_speed` / `stalk_speed` / `search_speed` | 1,4 / 2,2 / 1,8 / 2,6 m/s |
| `chase_speed` / `retreat_speed` | 7,2 / 3,5 m/s |
| `stutter` | 0,6 (0..1) |
| `wander_radius` | 22 m |
| `listen_time_min` / `max` | 2 / 5 s |
| `random_stop_chance` | 0,05 /s |
| `stalk_distance` / `charge_distance` | 13 / 6,5 m |
| `stalk_time_min` / `max` | 6 / 14 s |
| `stare_flashlight_multiplier` | 2 |
| `stalk_lose_time` / `lose_sight_time` / `chase_memory` | 6 / 3,5 / 1 s |
| `grab_range` | 1,9 m |
| `search_radius` / `search_duration` / `search_points` | 9 m / 22 s / 4 |
| `recover_time` | 12 s |
| Perception : `sight_range` / `sight_range_flashlight` / `sight_fov_degrees` | 20 m / 32 m / 150° |
| Perception : `proximity_sense` | 2,2 m |
| Perception : `hearing_sprint` / `walk` / `crouch` / `wall_muffle` | 22 / 11 / 3 m / 0,45 |
| LampFx : `far_distance` / `near_distance` | 14 / 3 m |
| Attack : `release_delay` | 2,5 s |
| Apparition : nombre / distance au joueur | 1 / 60 m |

## Hors périmètre
- Pas de mort ni de game over : la conséquence de la capture est laissée au jeu.

## Questions ouvertes
- Conséquence réelle de la capture (pour l'instant : vue rendue, la créature s'éloigne).
