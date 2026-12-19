---
paths:
  - "procgen/house/**"
  - "core/rules/**"
  - "core/catalog/**"
---
# Maisons (`procgen/house/`)

Utilisable seule via `ProceduralHouse`. Une maison = features ordonnées (`HouseFeatures.ORDER`) :
plan -> structure -> mine_hatch (trappe vers la mine, si l’étape underground en pose une) -> openings -> damage -> geometry -> lighting -> furniture -> decor -> loot_spots
(emplacements de butin publiés pour la survie, sans objets) -> finalize.
Chacune : `features/<nom>/<nom>_feature.gd` (`extends HouseFeature`), ne communique que par le
`HouseContext` (plan, style, histoire, palette, catalogue + anti-répétition, murs `HouseWall`, régions
trouables `SurfaceRegion`, portes, réservations, zones mouillées, meubles ; `ctx.publish/data` pour le reste).

Trois passes : `plan(ctx)` (données), `build(ctx, out)` (nœuds permanents, collisions, navmesh cuit une
fois), `build_detail(ctx, out)` (visuel sans collision, streamé par `HouseStreamer` : fonction pure du contexte).
Aléatoire : `ctx.rng("<feature>/<clé>")`. Matériaux : `HouseMaterials` (`weathered()` = mouillable).
Maillages répétés : `HouseMeshCache.draw` (MultiMesh). Plan : `HousePlan` (forme, niveaux, cage) +
`FloorPlan` (pièces, portes, fenêtres, murs).

Archétypes (`archetypes/`, `.tres` + une ligne dans `HouseArchetypes`) : `HouseStyle`, `RoomArchetype`
(+ `FurnitureRule`), `HouseEvent` (facteurs lus par `ctx.history.mod("<clé>")`).

Recettes (1 fichier + 1 ligne) :
- Feature : `features/<nom>/<nom>_feature.gd` + `preload` dans `HouseFeatures.ORDER`.
- Style, pièce, événement : `.tres` dans `archetypes/styles|rooms|events/` + chemin dans `HouseArchetypes`.
- Règle de placement : `core/rules/placement/<nom>.gd` (`extends PlacementRule`, `candidate()`) + `PlacementRules.ALL`.

Éclairage : budget global `LightingBudget` (sources actives, ombres par proximité) ; les modèles de
luminaires ne projettent pas d'ombre ; une source sans ombre a sa portée bornée à sa pièce.
