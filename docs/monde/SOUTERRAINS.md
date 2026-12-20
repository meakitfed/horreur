# Souterrains (mines)

Galeries de mine boisées générées depuis la graine (`procgen/underground/`, étape `underground`,
avant les maisons et le terrain). Aucune règle de jeu propre : ce sont des lieux.

## Ce qui est généré
- **Réseaux** : sous la moitié des établissements (`settlement_chance`) et 1 mine isolée (`wild_networks`).
  Grille de cases de 6 m dans le repère du réseau ; une case = un module (`UndergroundModules.LIST`) :
  `couloir`, `virage`, `croisement_t`, `croisement`, `cul_de_sac`, `salle`, `pente` (+1,5 m),
  `tranchee`, `escalier_cave`. Croissance en arbre (tout droit / tourner / embranchement), pentes
  entre 3 niveaux, salles, élagage des moignons, puis boucles (`underground_layout.gd`).
- **Rangs de galerie** : rang 0 (galerie principale, large et haute), rang 1, rang 2 (étroite) ;
  une branche prend le rang suivant. Profil par case (`Cell.hw`, `ceil`, `arch`, `timbered`) tiré
  dans `UndergroundLayout.PROFILES` ; le boisage suit le rang (plus fréquent dans les étroites).
- **Salles** (`underground_room_placer.gd`, archétypes `UndergroundRoomTypes`) : de temps en temps
  un bloc de cases (`Cell.room_id`, `UndergroundNetwork.rooms`) : chambre d'extraction (piliers),
  dépôt (boisé, caisses), salle effondrée (éboulis), front de taille (cul-de-sac). Au moins une
  salle traversante par réseau.
- **Profondeur** : le niveau 0 passe sous le terrain le plus bas du réseau avec `cover` m de terre,
  et sous les sous-sols possibles des lots (`basement_allowance`).
- **Entrées** (`underground_entrances.gd`, archétypes `UndergroundEntranceTypes` dans `entrances/`,
  loin des routes et des lots) :
  - *galerie en paroi* (`galerie_paroi`) : pentes couvertes, puis bouche dès que le terrain devant
    est au niveau du sol (déblai <= `max_cut`) : une seule case de tranchée plate, parvis aplani
    devant (`ctx.height` modifié avant le terrain), murs coupés à terrain + `trench_curb`
    (`UndergroundSurface.clip`). Un réseau sans cave reliée en a toujours une (déblai `deep_cut`,
    talus `max_mound` au-dessus de la descente) : c'est l'entrée des monstres.
  - *puits à échelle* (`puits_echelle`) : case de cul-de-sac (`Cell.shaft`) dont le centre monte en
    puits carré à ciel ouvert jusqu'au terrain (margelle `collar`), échelle `UndergroundLadder`
    (groupe `ladder`, prise par `PlayerLadder` dans `player.gd`). Pas de lien de navigation : les
    monstres ne grimpent pas.
  Le terrain est percé au-dessus (`ctx.ground_holes`), rien n'y pousse. Ajouter une entrée : un
  `.tres` `UndergroundEntranceType` + une ligne dans `UndergroundEntranceTypes.LIST` (+ catalogue).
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

## Géométrie (terre irrégulière)
`UndergroundField` : champ de distance signé du vide (primitives par case, `UndergroundPrims` :
bras, arcs de virage, ronds de croisement, fonds de cul-de-sac, salles en dôme avec piliers et
éboulis) ; un bruit 3D n'agrandit que l'air (parois et voûtes irrégulières, jamais sous le profil
nominal), le sol reste plat au milieu et se relève en éboulis contre les parois.
`UndergroundSurface` maille le champ par surface nets (pas 0,5 m, une case = un morceau de la
grille globale, sans couture) ; la collision (`ConcavePolygonShape3D`) vient des mêmes triangles.
Matériau triplanaire `mine_earth.gdshader` (strates, cailloux, sol plus clair). Les escaliers des
caves gardent leur géométrie en planches. Le plan d'eau du monde est masqué quand la caméra est
dans une galerie (paramètre global `underground_inside`) et, vu de dehors, au-dessus des galeries
sous un terrain sec (`UndergroundWaterMask`, paramètres globaux `underground_water_mask` et
`underground_mask_size`).

## Zones (contrat pour l'éclairage et l'ambiance)
`ctx.underground_zones` (`UndergroundZone`, rempli par `underground_zones.gd`) : salles, galeries
(≤ 4 cases), croisements, culs-de-sac, entrées, escaliers ; points de sol, de voûte et de paroi
(avec normales vers l'air) mesurés sur le champ. Champs : voir `.claude/rules/procgen.md`.

## Ajouter une salle (1 fichier + 1 ligne)
Un `.tres` `UndergroundRoomType` dans `rooms/` (taille en cases, voûte, relief, piliers, éboulis,
sorties, cul-de-sac, boisage, chances de caisses / wagonnet) + une ligne dans
`UndergroundRoomTypes.LIST` + une ligne dans `docs/CATALOGUE.md` (section 6).

## Ajouter un module (1 fichier + 1 ligne)
Un `.tres` `UndergroundModule` dans `modules/` (forme, ouvertures de référence, poids, demi-largeur,
plafond, rails, chances de wagonnet / caisses, `scene_path` facultatif) + une ligne dans
`UndergroundModules.LIST` + une ligne dans `docs/CATALOGUE.md` (section 6). Les collisions viennent
toujours du champ (`UndergroundField`), jamais de l'habillage.

## Asset Old Mine (Megascans, Fab)
Importé en local par `tools/assets/import_fab.gd` dans `assets/library/models/mine/` et
`assets/library/textures/mine/` (~23 Mo, textures 2K). Licence Fab : le dépôt doit rester **privé**.
`underground_kit.tres` pointe les morceaux par chemin (chaîne) : voûtes de roche, boisage, rails,
wagonnet, caisses, sol. Un morceau absent est remplacé par sa version provisoire
(`UndergroundPlaceholders`) : un clone sans l'asset (ou un dépôt redevenu public sans ces dossiers)
retombe sur les modules provisoires. Collisions et navigation identiques dans les deux cas. Réimporter :
`godot --headless --path . -s res://tools/assets/import_fab.gd -- <dossier> --type object --category mine --name mine_<id>`.

## Ambiance (`procgen/underground/ambience/`)
Étape `underground_ambience` (après `underground_lights`, `UndergroundAmbience` par réseau), sous un
nœud `Ambience` de la racine du réseau (`ctx.underground_roots`) ; le décor évite les luminaires et
commandes publiés par l'éclairage (`ctx.underground_reserved`) et se pose sur le sol du maillage
rendu (sonde `UndergroundSurface.floor_below`, pas seulement le champ lissé) ; tirée zone par zone (`ctx.rng("underground_decor/<réseau>/<zone>")`).
- **Décor narratif** (`UndergroundDecorTypes`, une ligne par archétype : objets du catalogue,
  inscriptions à la craie, griffures, suie, coulures, flaques, toiles, wagonnet couché) ; chances par
  genre de zone ou `room:<archétype>`. `UndergroundDecorSpots` mesure les emplacements sur le champ :
  au sol contre une paroi (sol peu pentu, empreinte à plat, air au-dessus, enfoncé de 2 cm), sur une
  paroi verticale (décalques), dans l'angle paroi-voûte (toiles) ; hors des chemins de marche (passage
  de case vers ses voisines, voies ferrées, caisses et wagonnets de l'habillage). Sans collision,
  sauf le wagonnet (obstacle hors chemin). Textures procédurales : `UndergroundDecorArt`.
- **Sons** (`UndergroundSoundTypes` : boucle, ponctuel, rare « inexpliqué ») : émetteurs
  `AudioStreamPlayer3D` (bus `SFXIndoor`) posés sous la voûte, contre une paroi ou au milieu ; les
  flaques demandent une goutte au-dessus. `UndergroundSoundscape` les joue seulement caméra sous
  terre. Sons synthétisés (`UndergroundSoundSynth`, `synth:<nom>:<variante>`) à remplacer par de vrais
  enregistrements : mettre leur chemin dans `streams`.
- **Air** (`UndergroundAtmosphere`, enfant du runtime, après lui) : brume volumétrique couleur
  poussière, diffusion vers l'avant (faisceau visible), brouillard de profondeur presque noir ;
  poussière en particules autour de la caméra (éclairée seulement par la lampe) ; poches de
  poussière (`FogVolume`) dans les salles effondrées, fronts et certains culs-de-sac.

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
capsule d'une entrée à l'autre et de chaque cave reliée à une entrée, navigation, temps ; avec le kit
et avec un kit vide). `tests/test_underground_zones.gd` (contrat des zones, sol physique stable sous
chaque point de sol, voûte au-dessus, capsule libre). `tests/test_underground_ambience.gd` (décor posé
sur un vrai sol, hors des chemins, décalques sur une surface, toiles accrochées, sons dans l'air,
registres, déterminisme, brume rendue en sortant, rien sur les emplacements de l'éclairage).
`tests/test_underground_entrances.gd` (registre, bouches plates au-dessus de l'eau avec parvis au
niveau du sol, puits percés avec échelle, montée d'un corps jusqu'à la sortie, masque de l'eau).
Captures (fenêtre, avec accord) : `tools/screenshots/underground_shots.gd`.

## Éclairage allumable (`procgen/underground/lights/`, étape `underground_lights`)
Juste après `underground`, ne lit que `ctx.underground_zones`. `MineLightPlanner` (pur calcul,
graine) choisit des zones de départ (chances par genre dans `mine_light_tuning.tres`, au moins une
salle par réseau, jamais tranchée ni escalier), câble parfois des voisines sur le même circuit
(`MineCircuit`), pose les luminaires (`MineLightRegistry.FIXTURES` : pendus aux points de voûte,
guirlande le long d'une galerie, lanterne au crochet de paroi) et la commande
(`MineLightRegistry.SWITCHES` : levier, sectionneur, groupe électrogène) sur la paroi la plus proche
du passage par où l'on arrive. `MineLightsRuntime` construit tout éteint, anime avec les
comportements des maisons (`LightCircuit` / `LightBehaviour`), limite les sources (10 actives,
3 ombrées, les plus proches de la caméra). Réseau : `net_route_interact` -> `net_set_circuit(id,
état voulu)`, rejoué par `NetInteract` chez tous. Ajouter un luminaire ou une commande : 1 `.tres`
+ 1 ligne de registre (+ modèle procédural dans `MineLightModels` si besoin) + 1 ligne dans
`docs/CATALOGUE.md`. Test : `tests/test_underground_lights.gd`.
