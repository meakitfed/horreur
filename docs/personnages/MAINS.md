# Mains : prises et actions semi-procédurales

Code : `player/character/grip/` (prises), `player/character/actions/` (actions), `player/character/arms/`
(IK des bras, modificateur `ArmRig`, dernier du squelette après animation, pieds et regard).
Mêmes ressources pour le corps vu par les autres et les bras en vue subjective (`FirstPersonArms`).
Test : `tests/test_hands.gd`.

## Qui tient quoi
- Lampe torche : toujours main droite. Objet à une main : main gauche (barre de fer comprise, la lampe compte).
- Objet à deux mains (`two_handed`, planches, réchaud) : main droite = prise principale, main gauche sur
  `support_point` ; la lampe s'accroche à la poitrine (`ChestClip`) le temps du port.
- L'objet est enfant de l'os de la main (`HandProps`, nœud `HeldItem`) : la paume est posée sur `point`,
  les doigts se referment d'eux-mêmes selon la forme de l'objet (`FingerFit`, forme `GripShape` calculée
  sur le visuel de l'objet).

## Ajouter une prise (1 fichier + 1 ligne)
1. `player/character/grip/defs/<nom>.tres` (`GripDef`) : `items` (ids) ou `tags`, `kind` (paume / pince),
   `point` (repère de l'objet), `thumb` et `fingers` (directions du pouce et des doigts sur l'objet),
   `scale`, éventuellement `two_handed` + `support_*`, `use_point` (ce qui va à la bouche, la pointe…),
   `use_action` / `attack_action` (ids d'action), `carry` (pose de port, `grip/poses/*.tres`).
2. Une ligne dans `GripLibrary.DEFS`.
Sans prise déclarée, `GripLibrary.auto()` en calcule une d'après les dimensions de l'objet
(pincé, une main, deux mains) : un nouvel objet est toujours tenu.

## Ajouter une action (1 fichier + 1 ligne)
1. `player/character/actions/defs/<id>.tres` (`HandAction`) : `hand` (main libre ou main qui tient l'objet),
   `clip` (geste de base de `CharacterAnimator`, facultatif), `duration`, `contact` (instant où l'effet de jeu
   tombe), `keys` : suite de `ActionKey` (instant, `anchor` = repos / cible / regard / bouche / avant-bras,
   `part` = paume / index / objet, `style`, décalage, rotation, `fingers`, courbe d'entrée). La main
   atteint exactement la cible au contact puis revient en douceur. `other_keys` : l'autre main.
2. Une ligne dans `HandActionLibrary.DEFS`.
3. L'utiliser : `Interactable.gesture = &"<id>"` (le rayon passe le point visé), ou `use_action` /
   `attack_action` d'une prise, ou `hand_action` d'une recette.

Point visé : un `GripPoint` (Marker3D) sous l'objet interactif s'il en a un (`GripPoint.add`, portes :
`GripPoint.add_door`), sinon le point touché par le rayon. Si la cible disparaît ou si le joueur
s'éloigne (`max_distance`), la main relâche proprement.

## Réseau
Seuls l'id de l'action et le point visé passent (`player._rpc_gesture(kind, point)`, nœud `Hands` de la
survie : `HandJobs`, diffusion `hands`) ; tout le reste est calculé chez chacun. Un joueur arrivé en cours
de partie reçoit l'objet en main via `HeldItemView`.
