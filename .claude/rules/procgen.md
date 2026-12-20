---
paths:
  - "core/**"
  - "procgen/**"
---
# Génération du monde

- `core/` : `GenPipeline` (liste des étapes), `GenStep` (base), `GenContext` (données partagées,
  aléatoire dérivé), `MapGrid`, `World` (lance le pipeline). Types partagés dans `core/data/` :
  `Lot`, `Settlement`, `RoadNetwork`, `BiomeMap`, `GroundHoles`, `NavIsland`.
  `core/archetype.gd` (archétypes pondérés), `core/rules/` (`PlacementRule`, `PlacementArea`), `core/geom/`.
- Une étape ne communique que par le `GenContext`, crée ses nœuds sous son `out` et ne cherche
  jamais les nœuds d'une autre étape.
- Aléatoire : `ctx.rng("<clé>")` / `ctx.seed_for("<clé>")` uniquement. Coordonnées 2D : `Vector2(x, z)`,
  carte centrée. Travail long : `await ctx.checkpoint()`.

## Ajouter un concept
1. `procgen/<concept>/<concept>_step.gd` : `extends GenStep`, `id()` -> `"<concept>"`, `run(ctx, out)`.
2. Résultat utile aux autres : champ typé dans `GenContext` (type dans `core/data/` s'il est nouveau),
   commentaire qui dit qui le remplit.
3. `preload(...)` dans `GenPipeline.STEPS`, à sa place (une étape ne voit que ce que les précédentes ont écrit).
4. Vérifications dans `tests/test_world.gd` ou `tests/test_<concept>.gd`.

## Ordre
heightmap -> biomes -> settlements (lots + aplanissement) -> roads (tracé + creusement) -> underground
(mines : trappes dans `ctx.mine_hatches`, tranchées dans `ctx.ground_holes`, îlots ; `docs/monde/SOUTERRAINS.md`) -> houses
(perrons aplanis, sous-sols dans `ctx.ground_holes`, îlots dans `ctx.nav_islands`, accès aux caves dans `ctx.cellars`) -> terrain (maillage,
splat, collision percés : relief définitif) -> vegetation -> navigation (tuiles autour des routes et
établissements, cuit `ctx.nav_geometry` ; chaque maison = îlot relié par des liens) -> spawn -> monster.
Une étape qui modifie la hauteur passe avant `terrain`.

## Zones souterraines (`ctx.underground_zones`)
Rempli par `underground` (`procgen/underground/underground_zones.gd`), lu par l'éclairage et
l'ambiance. `UndergroundZone` : `id`, `network`, `kind` (`&"room"`, `&"gallery"`, `&"junction"`,
`&"dead_end"`, `&"entrance"`, `&"stair"`), `room_type` (id d'archétype ou `&""`), `cells`
(cases du réseau), `bounds` (AABB monde), `center`, `floor_points`, `ceiling_points`,
`wall_points` + `wall_normals` (monde, normales vers l'air), `height` (sol-voûte), `neighbors`
(ids des zones voisines). Chaque case maillée appartient à une seule zone. Une tranchée n'a pas
de voûte (`ceiling_points` = niveau du terrain).

## Végétation
Une espèce = une ligne de `VegetationSpecies.TABLE` (densité par biome, bosquets, lisière, collision).
Densités précalculées par `VegetationDensity` (grille de 4 m). Feuillage en cartes (`CardBuilder`,
`foliage.gdshader`, atlas de `assets/vegetation/` rendus par `tools/vegetation/` avec Blender).
