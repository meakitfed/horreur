# Bac à sable — conception

Exigences : `SPEC.md`. Tout est dans `sandbox/`, plus le bouton du menu (`menu/main_menu.gd`).

## Assemblage
- `sandbox.tscn` / `sandbox.gd` (`Sandbox`) monte les mêmes modules que `main.gd` : `NetInteract`, `SandboxSpawner` (un `PMSpawner`), joueur
  `Players/1`, `SurvivalGame`, `CompanionGame`, `SpeechBus`, pause, météo. Aucune copie de règle du jeu. S'ouvre par le menu ou en jouant la scène.
- Le nœud `World` est un `SandboxSite` : il porte `generated` et `ctx`, ce que la survie attend du monde. `ctx` est un `GenContext` plat, sans
  eau ni étape. Il construit terrain clos, hall, salles et maison, puis cuit un seul navmesh ; portes, boutons et toits viennent après la cuisson.
- Différences voulues avec la partie : réglages de survie dupliqués avec `proc_monsters_enabled` ; horloge et directeur arrêtés jusqu'à leur
  levier ; le dernier jour recommence au lieu de finir la partie ; `SandboxCare` rend la santé juste avant que `RunState` ne constate la mort.

## Salles
`SandboxRoom` : `id`, `title`, `side`, `room_size`, `build` (fixe, pris dans le navmesh), `populate` (vivant). Les salles se rangent seules de chaque
côté du hall, qui s'allonge. Ajouter une salle : 1 fichier dans `rooms/` + 1 ligne dans `SandboxRooms.LIST`. Les tailles suivent les registres.
- Commandes : `panel(...)` puis `button(id, texte, action)` ou `lever(id, texte, état, action)`. Id unique (`effet/ivresse`), dans `Sandbox.controls` ;
  `Sandbox.press(id)` l'actionne par code.
- Objets : `SandboxStock.put` diffuse un vrai objet au sol (`dropped`, clé `d:bac_…`) et le repose `respawn_seconds` après sa prise.

## Monstres
- Une cage par `MonsterDef` (`SandboxDefCage`) et une procédurale (`SandboxProcCage`). Un monstre sent le joueur à travers la vitre et saisit à
  1,9 m : une barrière, que seul le joueur heurte (couche 10), le tient à 1,8 m de la vitre, et 2 m de mur séparent les cages. Elle s'efface quand la porte s'ouvre.
- Les procéduraux n'ont pas de collision : `SandboxPMWorld.settle` les borne à la cage tant qu'elle est fermée sur eux.

## Chien
L'enclos est au bout opposé aux cages et à l'atelier (odorat, alerte). Un palier place la relation au milieu de ses seuils. `SandboxDogBoard`
écoute `listener.heard` et `order_answered`.

## Tests
`test_sandbox` (menu, registres, objets, états, ciel, retour au menu, erreurs de script), `test_sandbox_creatures` (cages, chien).
