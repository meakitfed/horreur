# Locomotion des personnages

Corps vu par les autres joueurs : `player/character/character_animator.gd` (arbre d'animation) et
`player/character/locomotion/`. Clips cuits par `tools/bake_character_anims.gd`
(`godot --headless --path . -s res://tools/bake_character_anims.gd`).

## Comment ça marche
- **Cuisson** (`tools/character_bake/`) : tout part de la pose de liaison des modèles (T-pose du Skin),
  jamais de leur « repos », qui est une pose tordue (pied gauche tourné de 58°). Les clips UAL sont
  reciblés par rotations globales, pieds posés au sol par IK. Chaque allure (`GAITS`) sort en
  8 directions (`walk`, `walk_fl`, `walk_l`, `walk_bl`, `walk_b`, `walk_br`, `walk_r`, `walk_fr`) :
  bassin et jambes tournés vers le trajet, buste redressé, pieds sur l'axe du trajet, arrière lu à
  l'envers. Appui nettoyé (le pied posé recule en ligne droite, semelle au sol). Cycle d'une seconde,
  pied gauche posé à la phase 0, droit à 0,5 ; metas `stride` (m/cycle) et `stance`.
- **GaitMotor** : poids des états (ressorts, jamais de saut même interrompu) et phase des pas commune,
  avancée de la distance parcourue / foulée du mélange : pas de patinage, quelle que soit la vitesse.
  Deux directions voisines sont dosées pour que les pieds reculent exactement dans l'axe du trajet.
- **LegModifier** (premier modificateur du squelette, avant le regard et les bras) : `BodyMotor` (élan
  aux départs, arrêts et virages, réception proportionnelle à la chute, respiration plus forte après
  une course, report de poids au repos), `FootPlant` (pied posé gardé en place dans le monde ; petits
  pas de replacement à l'arrêt et en tournant sur place), `GroundProbe` (2 rayons par pied : pente,
  marches, meta `steps` des escaliers des maisons dont la collision est une rampe), bassin abaissé
  pour que les deux pieds touchent, IK deux os. Coupé en l'air. Rayons : rares pour le joueur local
  (on ne voit que son ombre), espacés au loin, aucun hors champ.
- Bruits de pas et balancement de la vue suivent la pose des pieds : `consume_step()`, `bob_phase()`.

## API (CharacterAnimator)
`set_state(STATE_*, vitesse, dt)`, `gesture(nom)`, `current_state()`, `is_gesture_playing()`,
`local_velocity` (x gauche, y avant), `set_velocity(monde)` (sinon : vitesse du CharacterBody3D parent),
`consume_step()`, `bob_phase()`, `motor` (phase, `planted(côté)`), `body.exertion` (essoufflement 0..1),
`body.offset` (décalage du bassin, ex. ramassage). Gestes : wave, door, switch, strike, pickup (UAL `PickUp_Table`).

## Recettes
- **Nouveau clip ponctuel** (geste, réaction) : une ligne dans `RECIPES` de `tools/bake_character_anims.gd`
  + son nom dans `CharacterRoster.ANIMS`, puis relancer la cuisson.
- **Nouvelle allure** (8 directions) : une ligne dans `GAITS` + son nom dans `gaits` d'un état.
- **Nouvel état** : un `.tres` dans `player/character/locomotion/states/` (`LocoState` : clip,
  boucle, fondu, allures, au sol ou non) + une ligne dans `locomotion_default.tres` ; il se joue avec
  `motor.step(dt, &"id", vitesse_locale)` ou en l'ajoutant à `STATE_NAMES`.
- Réglages (seuils des pas, raideurs, inclinaisons, respiration, budget de rayons) :
  `player/character/locomotion/locomotion_default.tres` (`LocomotionSettings`).

## Clips de la source UAL encore inutilisés
`Idle_Torch` (repos lampe en main), `Push`, `Fixing_Kneeling`, `Sitting_*`, `Hit_*`,
`Death01`, `Roll`, `Jog_Fwd`, `Sprint`, `Walk_Formal`, `Pistol_*`, `Punch_*`, `Sword_*`, `Spell_*`,
`Swim_*`, `Dance`, `Driving`. Natifs Quaternius : `Run_Back/Left/Right`, `HitRecieve`, `Death`, `Roll`,
`Kick_*`, `Idle_Gun*`, `Interact`, `Punch_Right`, `Sword_Slash`.

## Tests
`tests/test_locomotion.gd` (mesures : boucles, glissement d'appui en 8 directions × 3 allures × 4
personnages, sauts de pose, rotation sur place, réception, pente et escalier).
Planches visuelles (fenêtre, sur accord) : `tools/screenshots/locomotion_shots.gd`.

## Points faibles connus (mesurés, non vus à l'écran)
- Escaliers : en montée le pied en vol accroche encore le nez de marche (jusqu'à 13 cm), en descente
  il se pose parfois sur la marche quittée puis glisse (jusqu'à 17 cm en l'air, 20 cm de glissement).
  Mesuré par le test, pas exigé.
- Marche de côté / en arrière et accroupi de côté : 2,0 à 2,8 cm de glissement par appui (objectif 2).
- Sauts de pose aux changements d'état : 17 à 21° en une image (avant : 75°).
