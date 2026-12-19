# Souterrains (mines)

Galeries de mine boisées générées depuis la graine (`procgen/underground/`, étape `underground`,
avant les maisons et le terrain). Aucune règle de jeu propre : ce sont des lieux.

## Ce qui est généré
- **Réseaux** : sous la moitié des établissements (`settlement_chance`) et 1 mine isolée (`wild_networks`).
  Grille de cases de 6 m dans le repère du réseau ; une case = un module (`UndergroundModules.LIST`) :
  `couloir`, `virage`, `croisement_t`, `croisement`, `cul_de_sac`, `salle`, `pente` (+1,5 m),
  `tranchee`, `escalier_cave`. Croissance en arbre (tout droit / tourner / embranchement), pentes
  entre 3 niveaux, salles, puis boucles (`underground_layout.gd`).
- **Profondeur** : le niveau 0 passe sous le terrain le plus bas du réseau avec `cover` m de terre,
  et sous les sous-sols possibles des lots (`basement_allowance`).
- **Entrées** (`underground_entrances.gd`) : depuis un bout de galerie, pentes couvertes puis
  tranchée à ciel ouvert jusqu'au terrain, loin des routes et des lots. Le terrain est percé au-dessus
  de la tranchée (`ctx.ground_holes`), ses murs dépassent du sol, rien n'y pousse.
- **Caves reliées** (`underground_links.gd`) : le plan de la maison est recalculé à l'identique
  (`HousePlan.new(graine, profondeur)`), une trappe est placée dans une pièce du sous-sol, l'escalier
  (34°) suit un axe du réseau et descend sous la dalle jusqu'à un niveau de galerie, puis un passage
  rejoint le réseau. La maison perce son sol par la feature `mine_hatch` (`ctx.mine_hatches`). Le réseau
  du premier lot est calé sur sa trappe ; les autres maisons ne sont reliables que si elles sont
  tournées comme le réseau (à un quart de tour près), avec `cellar_link_chance`.

## Réglages
`procgen/underground/underground_tuning.tres` : chances, longueur (`cells_range`), densité
(`straight_chance`, `branch_chance`, `loop_chance`, `room_chance`, `slope_chance`), profondeur,
entrées, part des caves reliées, trappe et escalier.

## Ajouter un module (1 fichier + 1 ligne)
Un `.tres` `UndergroundModule` dans `modules/` (forme, ouvertures de référence, poids, demi-largeur,
plafond, rails, chances de wagonnet / caisses, `scene_path` facultatif) + une ligne dans
`UndergroundModules.LIST` + une ligne dans `docs/CATALOGUE.md` (section 6). Les collisions viennent
toujours du profil (`UndergroundShapes`), jamais de l'habillage.

## Asset Old Mine (Megascans, Fab)
Importé en local par `tools/assets/import_fab.gd` dans `assets/library/models/mine/` et
`assets/library/textures/mine/` (~23 Mo, textures 2K). Licence Fab : le dépôt doit rester **privé**.
`underground_kit.tres` pointe les morceaux par chemin (chaîne) : voûtes de roche, boisage, rails,
wagonnet, caisses, sol. Un morceau absent est remplacé par sa version provisoire
(`UndergroundPlaceholders`) : un clone sans l'asset (ou un dépôt redevenu public sans ces dossiers)
retombe sur les modules provisoires. Collisions et navigation identiques dans les deux cas. Réimporter :
`godot --headless --path . -s res://tools/assets/import_fab.gd -- <dossier> --type object --category mine --name mine_<id>`.

## Systèmes existants sous terre
- **Lumière** : `UndergroundRuntime` (après la météo et DayLight) éteint l'ambiance, le ciel et le
  brouillard éclairé quand la caméra locale est dans une galerie : seule la lampe éclaire. Aucune
  lumière par module.
- **Rendu** : tronçons de 4 x 4 cases, maillage fusionné par matériau, habillage en MultiMesh, portée
  de visibilité 55 m ; un réseau est masqué quand la caméra est dehors, à plus de 30 m d'une entrée ou
  d'une trappe (le terrain n'occulte pas, l'occlusion du projet est coupée).
- **Son** : zone intérieure (pas sur le bus intérieur, vent filtré) comme les maisons ; surfaces des
  pas `stone` (galeries) et `wood` (escaliers).
- **Monstres** : chaque réseau est un îlot de navigation (`ctx.nav_islands`) relié au terrain par ses
  entrées et aux caves par les trappes : les monstres y naviguent (test : toutes les cases atteintes).
  Le directeur et l'apparition des monstres procéduraux travaillent sur le navmesh : rien de propre.
- **Réseau** : rien n'est envoyé, tout vient de la graine (habillage compris, tiré par case).
- **Survie** : une galerie n'est pas une maison (pas d'abri sûr, pas de toit au sens du soleil).

## Tests
`tests/test_underground.gd` (déterminisme, graphe relié, caves, étanchéité par rayons, marche d'une
capsule d'une entrée à l'autre, navigation, temps ; avec le kit et avec un kit vide).
Captures (fenêtre, avec accord) : `tools/screenshots/underground_shots.gd`.
