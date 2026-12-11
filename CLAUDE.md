# Horreur

Démo d'horreur à la 1re personne, de nuit, dans une ambiance glaciale. Le monde (≈384 m) est
entièrement procédural et dépend d'une graine : relief, biomes, hameaux et villages, routes,
maisons meublées, végétation. Godot 4.7, Forward+.

## Dossiers
- `core/` : le harnais de génération. `GenPipeline` (liste des étapes), `GenStep` (classe de base),
  `GenContext` (données partagées, aléatoire dérivé), `MapGrid` (grille de flottants), `World` (nœud
  qui lance le pipeline), et dans `core/data/` les types partagés : `Lot`, `Settlement`, `RoadNetwork`, `BiomeMap`,
  `GroundHoles` (trous du sol), `NavIsland` (navmesh cuit à part).
- `procgen/<concept>/` : un dossier par concept, chacun avec son `*_step.gd` (terrain, biomes,
  settlements, roads, house, vegetation, navigation, spawn, monster). `procgen/house/` contient
  aussi le générateur de maison, utilisable seul via `ProceduralHouse` (voir « Maisons »).
- `core/archetype.gd` (base des archétypes pondérés), `core/rules/` (règles de placement
  réutilisables `PlacementRule`, aire `PlacementArea`), `core/geom/` (opérations sur rectangles).
- `interaction/` : interaction générique (voir « Interaction »).
- `monsters/` : les monstres. `_base/` : le générique (cerveau `Monster` à états, états de base, perception,
  navigation, audio, attaque, lampe, `MonsterLocomotion` à dériver, `MonsterIK`, `MonsterDef` ; doc dans
  `_base/INTEGRATION.md`). `<nom>/` : un monstre (scène, def `.tres`, modèle, animation, sons, `SPEC.md`).
  `monster_registry.gd` : `MonsterRegistry.DEFS`, les monstres du monde. Seul monstre : `grand_maigre/`.
- `weather/` : météo (`WeatherController`, presets, effets, HUD sur F1). API en tête de `weather_controller.gd` ;
  ajout d'un preset ou d'un effet = 1 fichier + 1 ligne dans `weather_registry.gd`. Matériau mouillé : `weather/shaders/weather_surface.gdshaderinc`.
- `player/` : joueur. `audio/` : bus audio et bascule intérieur/extérieur. `env/` : environnement,
  matériaux `.tres`, eau. `assets/` : fichiers bruts (CC0, sources dans `assets/CREDITS.md`). `tests/` : tests headless.
- `menu/` : menus (scène principale `main_menu.tscn` : héberger, rejoindre, solo, options ; lobby ;
  `pause_menu` sur Échap ; `OptionsPanel` ; `Settings` = réglages dans `user://settings.cfg`).
- `net/` : multijoueur (voir « Réseau »). `addons/godotsteam/` : GodotSteam 4.24 GDExtension (Windows 64 bits).
- `main.tscn` / `main.gd` : la scène de partie (chargée par le menu). G (hôte) régénère le monde avec une nouvelle graine.

## Règles de code
- GDScript typé strict : toute déclaration est typée (`untyped_declaration` = erreur).
- Une étape ne communique avec les autres que par le `GenContext`. Elle crée ses nœuds sous le
  `out` qu'on lui passe et ne cherche jamais les nœuds d'une autre étape.
- Déterminisme : l'aléatoire vient uniquement de `ctx.rng("<clé>")` ou de `ctx.seed_for("<clé>")`.
  Pas de `randi()`/`randf()` globaux, rien qui dépende de l'heure ou d'un ordre non déterministe.
- Coordonnées 2D de la carte : `Vector2(x, z)`, carte centrée sur l'origine.
- Un travail long rend la main avec `await ctx.checkpoint()` (le jeu reste fluide pendant la génération).
- Surfaces des pas : meta `surface` (`mud`, `wood`, `stone`) sur un corps, ou méthode `surface_at(point)`.
- Les commentaires et textes sont en français.

## Réseau (`net/`)
Coop P2P Steam (App ID de test 480, `NetConfig`), jusqu'à 4 joueurs, vocal de proximité.
- Autoload `Net` (`net/net.gd`) : lobby Steam amis seulement + `SteamMultiplayerPeer`, invitations (overlay),
  liste des joueurs (`roster`), version (un client d'une autre version est refusé), lancement (`session_seed`).
  ENet local pour le dev : lancer avec `--net-enet` (boutons [dev] du menu).
- Le monde n'est jamais envoyé : chaque machine le génère avec la graine de l'hôte (d'où le déterminisme
  strict et le refus des versions différentes). `NetPeers.loaded` / `world_ready` : à qui envoyer.
- Hôte = autorité du monde : cerveau des monstres (`MonsterNetSync` ailleurs), graine, météo (preset).
  Chaque joueur (`Players/<id>`) est piloté par sa machine (`_rpc_state`), interpolé ailleurs.
- Interactions : `Interactable.request()` passe par `NetInteract`, qui les rejoue chez tous. Un objet dont
  l'Interactable n'existe pas partout (détail streamé) fournit une adresse stable via un ancêtre
  `net_route_interact(it) -> [nœud, &"net_méthode", args]` (ex. interrupteurs : `ProceduralHouse`).
- Voix : `VoiceCapture` (micro ouvert ou push-to-talk V) -> `Net.send_voice` -> `VoicePlayback`
  (AudioStreamPlayer3D sous la tête du joueur distant, bus `Voice`).
- Règle : un nouvel état visible par tous doit être soit déterministe (graine), soit envoyé par l'hôte.

## Publier une version
`powershell -ExecutionPolicy Bypass -File tools/release.ps1 X.Y.Z` : version dans `project.godot`, commit,
tag, export Windows, zip, GitHub Release (dépôt privé `meakitfed/horreur`). Les joueurs doivent avoir la même version.

## Ajouter un concept procédural
1. Créer `procgen/<concept>/<concept>_step.gd` : `extends GenStep`, `id()` renvoie `"<concept>"`,
   `run(ctx, out)` fait le travail.
2. Si d'autres étapes ont besoin du résultat : ajouter un champ typé dans `GenContext`
   (et son type dans `core/data/` s'il est nouveau), avec un commentaire qui dit qui le remplit.
3. Ajouter une ligne `preload(...)` dans `GenPipeline.STEPS`, à sa place dans l'ordre
   (une étape ne voit que ce que les précédentes ont écrit).
4. Ajouter ses vérifications dans `tests/test_world.gd` ou dans un nouveau `tests/test_<concept>.gd`.

Ordre actuel : heightmap -> biomes -> settlements (lots + aplanissement) -> roads (tracé + creusement)
-> houses (sol des perrons aplani, emprises des sous-sols dans `ctx.ground_holes`, îlots de navigation
dans `ctx.nav_islands`) -> terrain (maillage, splat, collision percés par `ctx.ground_holes` : relief
définitif) -> vegetation
-> navigation (navmesh par tuiles autour des routes et établissements ; cuit le relief et les
collisions des nœuds listés dans `ctx.nav_geometry`, remplie par vegetation ; chaque maison est un
îlot cuit dans son repère, relié au terrain par des liens)
-> spawn -> monster (chaque monstre de `MonsterRegistry.DEFS` sur une route, selon sa def ; `ctx.monsters`).
Une étape qui modifie la hauteur doit donc passer avant `terrain`.

## Maisons (`procgen/house/`)
Une maison = une liste ordonnée de features (`HouseFeatures.ORDER`) : plan -> structure -> openings
-> damage -> geometry -> lighting -> furniture -> decor -> finalize. Chacune est
`features/<nom>/<nom>_feature.gd` (`extends HouseFeature`) et ne communique que par le `HouseContext`
(`house_context.gd` : plan, style, histoire, palette, catalogue + usage anti-répétition, murs et
segments `HouseWall`, régions de sol/plafond/toit trouables `SurfaceRegion`, portes avec gonds et
poignée, réservations, zones mouillées, meubles ; `ctx.publish/data` pour le reste).
Trois passes : `plan(ctx)` (données seulement), `build(ctx, out)` (nœuds permanents : structure,
collisions, toujours présents, le navmesh est cuit une fois), `build_detail(ctx, out)` (visuel sans
collision, streamé par `HouseStreamer` à l'approche : fonction pure du contexte). Aléatoire :
`ctx.rng("<feature>/<clé>")`. Matériaux : `HouseMaterials` (cache partagé ; `weathered()` = version
mouillable par la météo). Maillages répétés : `HouseMeshCache.draw` (MultiMesh).
Archétypes (`archetypes/`, `.tres` + une ligne dans `HouseArchetypes`) : `HouseStyle` (époque,
palette, probabilités de sous-sol, d'étages, délabrement, richesse), `RoomArchetype` (type de pièce,
aire, niveaux, mobilier `FurnitureRule` avec règles de placement), `HouseEvent` (histoire tirée une
fois : abandonnée, pillée, inondée ; facteurs lus par `ctx.history.mod("<clé>")`).

Recettes (1 fichier + 1 ligne) :
- Feature : `features/<nom>/<nom>_feature.gd` + `preload` à sa place dans `HouseFeatures.ORDER`.
- Style, pièce ou événement : un `.tres` dans `archetypes/styles|rooms|events/` + son chemin dans
  `HouseArchetypes.STYLES|ROOMS|EVENTS`.
- Règle de placement : `core/rules/placement/<nom>.gd` (`extends PlacementRule`, surcharger
  `candidate()`) + `preload` dans `PlacementRules.ALL`.

## Interaction (`interaction/`)
Rendre un objet interactif : ajouter un `Interactable` (texte `prompt`, signal `interacted(by)`)
comme enfant d'un `CollisionObject3D` (couche 1, ou `Interactable.LAYER` s'il ne doit pas bloquer).
Le joueur porte `InteractionRay` sous `Head/Camera3D` : rayon de 2,2 m, invite discrète, action
`interact` (touche E physique).

## Ajouter un monstre
1. Lancer le skill `monster-spec` pour écrire la spec (`monsters/<nom>/SPEC.md`), et coder seulement après accord.
2. Créer `monsters/<nom>/<nom>.tscn` : racine `Monster` (ou un script qui l'étend et surcharge `_state_scripts()`
   pour remplacer ou ajouter des états) + collision ; ajouter `Locomotion` (classe dérivée de `MonsterLocomotion`),
   `Audio` (sons) et les autres nœuds de base seulement s'ils sont à régler (sinon créés automatiquement).
3. Créer sa def `monsters/<nom>/<nom>.tres` (`MonsterDef` : scène, nombre, distance au joueur, biomes, réglages)
   et ajouter une ligne `preload(...)` dans `MonsterRegistry.DEFS`.
4. Tests dans `tests/test_<nom>.gd` ; `test_monster_registry` vérifie déjà l'apparition.

## Tests (headless uniquement)
```
godot --headless --path . --import
godot --headless --path . --fixed-fps 120 -s res://tests/run_all.gd            # tous les tests
godot --headless --path . --fixed-fps 120 -s res://tests/run_all.gd -- world   # ceux dont le nom contient « world »
```
`test_net_e2e` lance un second processus Godot (client ENet local, `tests/net_client.gd`).
Un test : `tests/test_<nom>.gd`, `extends TestCase`, surcharger `run(tree)` et appeler `check(cond, message)`.
Code de sortie 1 en cas d'échec. `--fixed-fps 120` fait avancer le temps simulé aussi vite que possible. Le message « ObjectDB instances were leaked » en fin de sortie est connu et sans effet.
