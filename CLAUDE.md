# Horreur

Démo d'horreur à la 1re personne, de nuit, glaciale, en coop Steam (4 joueurs). Monde procédural
(≈384 m) entièrement déterminé par une graine. Godot 4.7, Forward+, GDScript.

## Carte
`core/` harnais de génération · `procgen/<concept>/` une étape par concept (`house/` : maisons) ·
`monsters/` (`_base/` générique, `<nom>/`) · `net/` multijoueur · `weather/` · `player/` · `menu/` ·
`main.tscn` scène de partie (G : nouvelle graine ; F6, debug : téléporte de cave en cave, `debug/`) · `intro/van/` camionnette d'attente du début de partie
(message radio facultatif : `assets/audio/radio/mission.ogg`) · `interaction/` · `survival/` boucle de survie (ajouter objet, aliment, maladie, arme, événement… :
`survival/AJOUTER.md`) · `companions/` chien et relation, `npc/` parole et ordres aux PNJ · `sandbox/` bac à sable (menu : tout le contenu à essayer, `docs/sandbox/`) · `audio/` · `env/` · `assets/` (CC0, sources dans `assets/CREDITS.md`) · `tests/` · `tools/`.
Le détail d'un domaine est dans `.claude/rules/<domaine>.md`, chargé quand on touche ses fichiers.

## Règles de code
- GDScript typé strict (`untyped_declaration` = erreur). Commentaires et textes en français.
- Déterminisme absolu (le monde n'est jamais envoyé sur le réseau) : aléatoire seulement via
  `ctx.rng("<clé>")` / `ctx.seed_for(...)`, jamais `randi()`/`randf()` globaux ni l'heure.
- Monde solo réutilisé d'un lancement à l'autre (debug) : `WorldCache` garde la graine avec une empreinte
  auto de `core/` + `procgen/` (toute modif y régénère le monde). Génération changée ailleurs (assets,
  monstres…) : incrémenter `WorldCache.GEN_VERSION`. À la main : supprimer
  `%APPDATA%\Godot\app_userdata\Horreur\world_cache.cfg`.
- 50 mondes livrés, précalculés au build (`core/worlds/`, `tools/mondes/calculer.gd`, refaits seulement si la
  génération change) : détail dans `.claude/rules/procgen.md`.
- Surfaces des pas : meta `surface` (`mud`, `wood`, `stone`) ou méthode `surface_at(point)`.

## Organisation
- Un fichier = une responsabilité. Au-delà de 400 lignes, on découpe (helper, sous-module, données à part).
  Les fichiers déjà plus longs ont un plafond dans `tools/code_limits.json` : ils ne grossissent pas.
  Un hook le signale à l'écriture, `test_code_size` le vérifie. Après un découpage :
  `python tools/update_code_limits.py`.
- Modules reliés par un contexte (`GenContext`, `HouseContext`), jamais d'accès croisé entre étapes.
- Nouveau concept, monstre, preset, archétype : 1 fichier + 1 ligne de registre.
- Contenu ajouté, changé ou retiré (objet, effet, arme, interaction, monstre, archétype…) : mettre à jour
  `docs/CATALOGUE.md` / `docs/CATALOGUE_MONSTRES.md` (vérifié par `test_catalogue`). « Applique le
  catalogue » = lire leur diff git et implémenter les lignes `🆕` / `✏️` / `❌`.

## Contexte
- Lire par plages (offset/limit) une fois la zone trouvée ; les recherches ignorent assets, addons et
  `.import` (`.ignore`). Filtrer les sorties de test (`grep -E "ÉCHEC|ERROR|RÉSULTAT"`).
- Travail lourd (beaucoup de lecture, boucle de tests) : le confier à un agent, compte rendu court.

## Tests (headless uniquement, ne pas lancer le jeu en fenêtre)
```
godot --headless --path . --import
godot --headless --path . --fixed-fps 120 -s res://tests/run_all.gd [-- filtre]
```
Un test : `tests/test_<nom>.gd`, `extends TestCase`, `run(tree)`, `check(cond, msg)`. « ObjectDB instances
were leaked » en fin de sortie est connu et sans effet.

## Fin d'un travail
Tests concernés verts -> commit (message en français) -> `git push` sur `main`. La CI
(`.github/workflows/release.yml`) ne lance PAS les tests (on les passe en local avant), exporte Windows et publie une GitHub Release
(version : dernier tag + 1, ou celle de `project.godot` si elle est plus haute). `[skip ci]` dans le
message pour pousser sans publier. Les joueurs doivent avoir la même version.
Secours local : `powershell -ExecutionPolicy Bypass -File tools/release.ps1 X.Y.Z`.
