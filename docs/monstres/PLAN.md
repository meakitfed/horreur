# Monstres procéduraux : plan « haute qualité »

Cahier des charges : le retour de l'utilisateur, mot pour mot.
> « Les monstres générés, il y a un concept sympa de temps en temps mais c'est super rare. Ils sont
> trop particuliers, l'animation n'est pas assez clean de temps en temps, de très mauvaise qualité en
> termes de formes et matériaux, et ils envoient des espèces de flashs de lumière étranges, et les
> bruits sont trop souvent les mêmes. J'aime vraiment le concept mais là il est trop mal réalisé. […]
> une génération vraiment très haute qualité avec vraiment des monstres qui auront de la gueule, des
> détails beaucoup plus intéressants que des formes simples, etc. »

Ce plan ne rajoute pas de besoin : chaque phase répond à une phrase ci-dessus. Le reste
(graine → génome, réseau = la graine seule, visionneuse, spawner/directeur, `MonsterHit`) est gardé.

> Les captures d'audit n'ont pas pu être faites pendant l'écriture de ce plan (l'utilisateur jouait,
> aucun Godot ne devait être lancé). L'audit ci-dessous vient de la lecture du code ; les captures
> « avant » sont la **phase 0**.

---

## 1. Audit : d'où vient chaque défaut (code lu le 13/12/2026)

### « Concept sympa super rare », « trop particuliers »
- `genome/pm_genome.gd` : 60 gènes tirés **uniformes et indépendants** (`rng.randf()`). Chaque monstre
  est un mélange au hasard de toutes les options : plan, 0-3 têtes, 0-16 yeux, cornes, épines,
  excroissances, tentacules, bouches, lambeaux, 8 peaux, 7 couleurs d'yeux… Aucun thème, aucun
  budget de détails : un monstre « bon » n'arrive que si les dés tombent par hasard sur un ensemble cohérent.
- `genome/pm_traits.gd` : la « rareté » **récompense l'aberration** (points pour têtes, yeux, membres,
  combos) ; rien ne mesure la lisibilité ou la cohérence. Aucun filtre : toutes les graines sortent.
- `genome/pm_combos.gd` (30 combos) : ce sont les combos qui donnent les concepts sympas, mais ce sont
  des prédicats rares sur des gènes aléatoires, donc ils restent l'exception.

### « Formes de très mauvaise qualité », « formes simples »
- `body/pm_mesh_builder.gd` : le corps est une **pile de primitives qui se chevauchent** (tubes
  Catmull-Rom de 9-14 côtés, ellipsoïdes 8×14), sans soudure : jonctions visibles, interpénétrations,
  bouts de tubes fermés par un **cône en éventail** (`cap_end`, pointe à 0,6 r).
- `body/pm_planner_limbs.gd` (`_limb_mesh`) : un membre = 1 tube à 4 points, rayon décroissant
  **linéaire** (t, 0,72t, 0,48t, 0,32t), boule au genou, pas de muscle, de tendon, de main ni de pied
  (1 à 3 « griffes » coniques). `body/pm_planner_heads.gd` : crâne = tube à profil de 5-6 rayons, sans
  orbites, arcade, pommettes ni dents crédibles.
- Peau à 2 os maximum avec un mélange grossier (`w = 0.5 * …` aux extrémités de segment) :
  pincements aux articulations quand ça plie.
- Aucun relief : pas de carte de normales, pas de déplacement, pas d'occlusion ; toutes les formes
  sont lisses, donc « plastique ».

### « Matériaux de très mauvaise qualité »
- `body/pm_skin.gdshader` : uniquement l'albédo varie (bruit de valeur 4 octaves sur une
  graine de hachage) ; 8 matières codées en dur dans des `if` ; **pas de `NORMAL_MAP`**, pas
  d'occlusion de cavité ; `RIM = 0.35` partout (aspect « plastique éclairé ») ; `cull_disabled`
  (faces internes des primitives qui se chevauchent visibles au travers) ; humidité → `ROUGHNESS 0.12`
  + `SPECULAR 0.7` sur des maillages grossiers : reflets qui scintillent.
- Couleurs de sommet en dégradé linéaire par primitive (`color_a → color_b`) : chaque pièce a sa teinte, pas de cohérence.

### « Flashs de lumière étranges » : sources exactes
1. **Yeux** (`pm_monster.gd` l.193) : `emission_energy_multiplier = eye_glow × (1 + 2,5·light_exposure
   + 1,5·excitement)`, avec `eye_glow` jusqu'à 3,0 (`pm_phenotype_builder.gd` l.154), donc jusqu'à **×5 ≈ 15**,
   **sans lissage**. `light_exposure` (`game/pm_game_world.gd` `_exposure`) passe de 0 au maximum
   dès que le cône de la lampe (×1,3, bord franc) touche la tête : à chaque balayage ou balancement de
   lampe, les yeux s'allument et s'éteignent d'un coup. Chez les clients, `light_exposure` vient d'un
   instantané réseau `unreliable_ordered` (`game/pm_spawn_sync.gd` l.87) : sauts en escalier.
2. **Bloom** du jeu (`env/environment.tres` : `glow_enabled`, `glow_strength 0.9`) et de la visionneuse
   (`viewer_room.gd`) : une émission de 15 la nuit produit un halo plein écran.
3. Matériau des yeux (`body/pm_materials.gd`) : `roughness 0.08`, `metallic_specular 0.9` → reflets
   de la lampe très intenses, qui clignotent quand la tête bouge (tics, saccades).
4. Peau humide/plastique/noyé (rugosité 0,12-0,25) + `RIM` sur des maillages à 9 côtés : reflets
   spéculaires qui scintillent d'une image à l'autre (aliasing spéculaire).
5. Émissions secondaires : craquelures de **cendre** (`emit` 0,8) et combo **Lanterne** (`inner_glow`) sous bloom.
6. Combo **Pantin** (`stop_motion`, `pm_animator.gd` l.96) : la pose (et donc les reflets) saute
   N fois par seconde, ce qui ressemble à un clignotement.

### « Animation pas assez clean »
- `anim/pm_pose_limbs.gd` (`_leg`) : le genou est calculé par l'IK **avant** de raccourcir la cheville
  hors de portée (l.39 puis l.41) → jambe tendue, pied qui ne touche plus l'appui : **glissement / pied
  qui flotte**. Même chose pour les bras.
- `anim/pm_gait.gd` : un pas part **en dehors du tour du groupe** dès que `err > stride·1,1` (déphasage) ;
  `step_time` borné à 0,09 s mais la vitesse du corps n'est pas bornée par ce que la démarche peut
  suivre → pieds qui traînent puis rattrapent d'un coup ; `_too_far` **téléporte** tous les appuis ;
  saccades `jerk > 0.5` : `x·1,6`, le pied claque en un tiers de pas.
- `anim/pm_animator.gd` (`_body_pose`) : le rebond du corps suit `walk_phase` (horloge virtuelle), **pas
  les vrais posés de pieds** ; la hauteur du bassin ignore les appuis (sur pente : jambes tendues ou
  écrasées) ; 6 couches de bruit additionnées (tremblement, balancement, titube, asymétrie, échasses,
  tics) → « gigote » en permanence.
- `pm_monster.gd` : accélération `6 + 10·excitation` et vitesse voulue venant du cerveau toutes les
  0,25 s : à-coups de vitesse que la démarche ne suit pas.

### « Les bruits sont trop souvent les mêmes »
- `audio/pm_voice.gd` : une banque **fixe** par monstre : 1 souffle en boucle, 2 grognements (le même
  avec ×1,25), 1 cri, 1 cliquetis, 2 pas. Tous les monstres utilisent les mêmes recettes (bruit
  filtré + 5 voyelles), en 16 kHz.
- `audio/pm_audio.gd` (`_process`) : toutes les 2,5-7 s on rejoue **le même tampon** à ±8 % de hauteur ;
  sans chuchotement/rire/stridulation, **80 % des vocalisations sont le même `click`** (`roll < 0.8`).
  Les pas alternent 2 échantillons. Rien ne dépend de l'état (calme, chasse, attaque) sauf le rythme.

---

## 2. Recherche : ce qui marche ailleurs, et ce qu'on en garde

| Référence | Idée | Pour nous |
|---|---|---|
| Spore (Hecker, Willmott, SIGGRAPH 2007) | Peau **métaballes** autour du squelette + « rigblocks » : pièces modélisées à la main, paramétrées, posées dessus | Corps en **SDF lissée** (union douce) + **pièces de détail** paramétriques (une pièce = un fichier) |
| No Man's Sky | Peu de **gabarits (blueprints)** très travaillés, variés par la graine | **Archétypes** : la graine choisit d'abord un gabarit dirigé, puis varie dedans |
| Surface Nets / dual contouring | Maillage lisse d'une SDF, moins de triangles que marching cubes, normales propres | Mailleur **Surface Nets** sur fil de travail (déjà `WorkerThreadPool` dans `PMSpawner`) |
| D. Rosen, GDC 2014 « An Indie Approach to Procedural Animation » | Peu de poses + ressorts amortis + pas synchronisés à la vitesse | Démarche **pilotée par phase**, bassin sur les appuis, **ressorts** pour tête/queue/tentacules |
| Godot 4.7 spatial shader | `sss_mode_skin`, `NORMAL_MAP`, triplanaire sans UV | Shader peau : détail normal **triplanaire** (textures CC0), cavité, SSS, AA spéculaire |
| Son de créature (archétype + variantes, couches, granulaire) | Un son d'archétype, variantes générées, recombinées en couches | Banque à **variantes**, vocalise = **2-3 couches** tirées sans répétition, profils par archétype |

Sources : [Hecker, liner notes Spore](https://www.chrishecker.com/My_Liner_Notes_for_Spore),
[SIGGRAPH 2007 Maxis sketches](https://www.cs.cmu.edu/~ajw/s2007/),
[Game Informer, créatures de NMS](https://gameinformer.com/b/features/archive/2014/12/24/a-look-at-no-mans-skys-creature-features),
[Surface nets (voxel planets)](https://jorisar.github.io/portfolio/posts/voxelplanets),
[fast-surface-nets](https://docs.rs/fast-surface-nets/0.2.1/src/fast_surface_nets/lib.rs.html),
[sdf-csg (smooth union)](https://uithub.com/wwwtyro/sdf-csg),
[GDC Vault, Rosen 2014](https://gdcvault.com/play/1020049/Animation-Bootcamp-An-Indie-Approach),
[Godot 4.7 spatial shaders](https://docs.godotengine.org/en/4.7/tutorials/shaders/shader_reference/spatial_shader.html),
[Triplanar normal + détail (Godot Shaders)](https://godotshaders.com/shader/triplanar-normal-mix-shader-detail-option/),
[A modular creature design system](https://designingsound.org/2014/02/27/a-modular-creature-design-system/),
[Revue de l'audio procédural (QMUL)](https://www.eecs.qmul.ac.uk/~josh/documents/2023/Procedural%20audio%20review.pdf),
[80 CC0 creature SFX (OpenGameArt)](https://opengameart.org/content/80-cc0-creature-sfx).

Choix écartés : GDExtension/C++ (le projet est en GDScript pur ; on n'y passe que si le banc de la
phase 3 échoue), marching cubes (plus de triangles, normales moins nettes que Surface Nets), réseaux
de neurones ou sculpt hors ligne (pas déterministe en jeu, lourd), sons payants.

---

## 3. Direction artistique : « avoir de la gueule »

1. **Silhouette d'abord.** Un monstre doit se reconnaître en ombre chinoise à 20 m, de nuit, à la
   lampe : une masse principale, une ou deux formes secondaires, peu de petits détails
   (règle grand / moyen / petit ≈ 60 / 30 / 10 %). On évite la « pelote de pièces ».
2. **Un archétype fort par monstre**, avec une idée unique (« le très grand maigre qui se penche »,
   « l'écorché à quatre pattes à la gueule trop grande », « la grappe de chair qui roule »).
   Les combos actuels deviennent des **signatures** d'archétype, plus des accidents rares.
3. **Proportions anatomiques déformées, pas aléatoires** : on part d'une anatomie crédible
   (épaules, bassin, côtes, articulations) et on pousse un ou deux curseurs (membres trop longs, tête
   trop petite, mâchoire trop grande). L'étrange vient de l'écart à une base familière.
4. **Budget de détails** : 1 détail signature + au plus 2 secondaires (cornes OU épines OU
   excroissances, pas tout). Les yeux sont nombreux seulement si c'est la signature.
5. **Matières lisibles** : 1 matière principale + 1 secondaire (kératine/os), palette d'archétype
   désaturée, contraste porté par la cavité (creux sombres) et l'humidité locale (bouche, yeux, plaies).
6. **Les yeux reflètent, ils ne brillent pas** : reflet de type tapetum quand la lampe d'un joueur les
   éclaire, doux et borné. C'est plus effrayant qu'une ampoule et ça ne fait pas de flash.
7. **Bouger lourd et intentionnel** : poids, anticipation, immobilité inquiétante plutôt que
   tremblement permanent. Les saccades « pantin » restent réservées à l'archétype qui en vit.

---

## 4. Architecture cible

```
graine ─► PMArchetypeRegistry.pick(graine) ─► PMArchetype (.tres : plages de gènes, plans permis,
          pièces permises/signature, matières, profil de voix, réglages de démarche)
       ─► PMGenome (tiré DANS les plages de l'archétype) ─► PMPhenotype (+ combos, budget de détails)
       ─► PMBodySpec (squelette + primitives SDF + pièces) ─► PMSdfBody (champ) ─► PMSurfaceNets
          (maillage soudé, poids de peau 4 os, cavité/AO en couleur de sommet) + pièces maillées
       ─► PMQuality.score() ──(< seuil)──► sous-graine suivante (déterministe, ≤ 8 essais)
```
Gardé tel quel : réseau = graine seule (la relance est déterministe, donc pas de nouveau message) ;
`ProcMonster.prebuild` sur fil de travail ; `PMSpawner`/`Director` ; `apply_hit(MonsterHit)` ;
`PMBrain` ; visionneuse (on y ajoute l'archétype et le score affichés).

Points d'extension (1 fichier + 1 ligne) :
- Archétype : `monsters/procedural/archetypes/<nom>.tres` + 1 ligne dans `PMArchetypeRegistry.LIST`.
- Pièce de détail : `monsters/procedural/parts/pm_part_<nom>.gd` (dérive `PMPart`) + 1 ligne dans `PMPartRegistry`.
- Matière : `monsters/procedural/materials/<nom>.tres` (`PMSkinPreset`) + 1 ligne dans `PMSkinRegistry`.
- Couche de voix : `monsters/procedural/audio/layers/pm_layer_<nom>.gd` + 1 ligne dans `PMVoiceRegistry`.
- Réglages (seuils, budgets, constantes) : **ressources** `monsters/procedural/tuning/*.tres`
  (`PMTuning`, `PMQualityTuning`, `PMAudioTuning`…) ; aucun nombre magique dans le code.

Compatibilité : changer la génération change le monstre d'une graine donnée. Pas grave : les joueurs
ont tous la même version (CLAUDE.md). Les tests qui figent une graine précise sont mis à jour.

---

## 5. Contraintes communes à toutes les phases (à recopier dans chaque prompt)
- GDScript typé strict, commentaires et textes en **français** ; un fichier = une responsabilité,
  **< 400 lignes** (`tests/test_code_size.gd` ; après un découpage : `python tools/update_code_limits.py`).
- Déterminisme : aléatoire uniquement par `RandomNumberGenerator` seedé depuis la graine (jamais
  `randi()`/`randf()` globaux ni l'heure) ; même graine → même monstre sur toutes les machines.
- Pas de valeurs magiques : seuils, budgets, plages dans des ressources de réglage `.tres`.
- Extensibilité : ajouter une pièce / un archétype / une matière / une couche de voix = 1 fichier + 1 ligne.
- Tests headless **un par un** en local (la CI ne les lance pas) :
  `godot --headless --path . --fixed-fps 120 -s res://tests/run_all.gd -- <filtre>`, filtrer la sortie
  avec `grep -E "ÉCHEC|ERROR|RÉSULTAT"`. Ne jamais lancer le jeu en fenêtre ; **un seul Godot à la fois**,
  ne jamais toucher un Godot déjà ouvert par l'utilisateur ; si l'utilisateur joue, ne rien lancer.
- Captures avant/après : `godot --path . --resolution 1600x900 -s res://tools/screenshots/capture.gd -- <dossier> audit`
  (mode créé en phase 0), puis **regarder** les PNG (planches-contacts) et les décrire dans le compte rendu.
- Assets : CC0 seulement, crédités dans `assets/CREDITS.md`.
- Mettre à jour `.claude/rules/monsters.md` et `monsters/procedural/PLAN.md` quand la structure change.
- Fin : tests concernés verts → commit en français (`[skip ci]` tant que la série n'est pas finie) →
  `git pull --rebase --autostash` → `git push` sur `main`.

---

## 6. Phases

Ordre conseillé : 0 → 1 (rapide) → 2 → 3 → 4 → 5 → 6 → 7 → 8 → 9. Les phases 1, 6 et 7 ne dépendent
d'aucune autre et peuvent partir en parallèle de 2-5 (fichiers disjoints).

### Phase 0 : outils d'audit et mesures de référence
But : voir et mesurer avant de changer (captures pas faites à l'écriture du plan).

**Prompt agent**
```
Projet Godot 4.7 `horreur` (lire CLAUDE.md, .claude/rules/monsters.md, docs/monstres/PLAN.md §1 et §5).
Phase 0 du plan monstres : outils d'audit, aucun changement du rendu des monstres.
1. Ajoute un mode « audit » à tools/screenshots/capture.gd via un helper
   tools/screenshots/monster_audit_shots.gd (< 400 lignes) : pour une liste de graines (20 par défaut,
   ou passées après le filtre), monstre de face puis de profil dans la visionneuse (caméra cadrée sur
   spec.bounds), planches-contacts 4×3 vignettes (planche_XX.png), et mesure des flashs : luminance
   moyenne de l'image (réduite à 32×18) à chaque image pendant 3 s, sauts > seuil comptés et imprimés
   (« FLASH graine N : sauts=… pire=… »), avec la lampe de la caméra allumée et balayée.
   Attention : un premier essai de ce mode s'est arrêté après la 1re graine sans message ;
   vérifier que la coroutine survit (référence gardée au helper, erreurs affichées).
2. Ajoute tools/pm_audit.gd (SceneTree, headless) qui imprime pour N graines : glissement des pieds
   (distance monde parcourue par un appui « planté », max et moyenne), jambes hors de portée (nombre
   d'images), énergie d'émission max et dérivée max par image, nombre de vocalisations identiques
   consécutives sur 60 s simulées, nombre de primitives / sommets / os, temps de construction.
3. Lance une seule fois (un seul Godot ; si l'utilisateur joue, n'en lance aucun et arrête-toi) les
   20 graines ; regarde les planches et écris docs/monstres/AUDIT.md : chiffres de référence + 1 ligne
   par graine (bon concept ? défauts vus). Garde 6 captures dans docs/monstres/captures/avant/.
Acceptation : les deux scripts tournent sans erreur ; AUDIT.md contient les chiffres de référence
utilisés comme « avant » par les phases suivantes. Commit `[skip ci]`, pull --rebase, push.
```

**État : outils codés le 13/12/2026, validé en exécution le 14/12/2026** (chiffres et verdict : `docs/monstres/AUDIT.md`). Validation d'origine : `-- test_pm_audit_tools` (compile les
4 scripts, mesures headless sur 2 graines, détection d'un flash synthétique), puis `pm_audit.gd` et le mode
`audit` sur 1-2 graines avant la série complète ; regarder une planche (cadrage, légendes lisibles).
Reste du point 3 (lancer, regarder, écrire `AUDIT.md`, garder 6 captures) : à faire quand Godot pourra tourner.

Outils livrés (identiques « avant » et « après » : seulement l'API commune à `main` et à la branche ;
`PMEyeGlow`, `set_mood`, archétype lus par nom) :
- `tools/audit_settings.gd` + `.tres` (sans `class_name`) : graines (1000..1019 par défaut), délais max,
  cadrage, seuils de flash, durées simulées.
- `tools/pm_audit.gd` (+ `tools/pm_audit_measures.gd`), headless, une ligne par graine et par famille :
  `AUDIT` (primitives, os, sommets, triangles, maillages, construction totale / fil principal → phases 3, 4, 9),
  `PIEDS` (glissement max et moyen d'un appui planté, cheville voulue/atteinte, images avec une jambe hors
  de portée, extension max → phase 6), `EMISSION` (émission des yeux max et saut max par image sous la lampe
  de la visionneuse qui balaie la tête, excitation en échelon → phase 1), `VOIX` (60 s, 6 humeurs/excitations :
  vocalises, identiques consécutives = même flux, même catégorie consécutive, flux distincts, catégorie
  dominante et sa part → phase 7) ; puis `RÉSUMÉ <mesure> : moyenne, médiane, max` ; CSV facultatif.
- `capture.gd -- <dossier> audit [graines…]` → `tools/screenshots/monster_audit_shots.gd` (+ `audit_flash.gd`,
  `audit_sheet.gd`) : par graine, face lampe / profil lampe / face sans lampe (→ `planche_XX.png`, une colonne
  par graine, légende graine · archétype / plan / nom), gros plan tête (→ `planche_tete_XX.png`, phase 4),
  mesure des flashs (lampe allumée puis balayée ±25° pendant 3 s, excitation en échelon, luminance par
  case 32×18 : ligne `FLASH graine N : sauts=… pire=…`, `flash.csv`, `FLASH RÉSUMÉ` → phase 1), et pour les
  3 premières graines 6 images d'une marche de profil (→ `marche_graine_N.png`, phase 6) ; vues seules
  réduites dans `graines/`. Cerveaux coupés (pose reproductible), ampoules de la box figées (leur
  grésillement serait compté comme flash), exposition à la lampe recalculée par l'outil.
- Robustesse (le premier essai s'arrêtait après la 1re graine sans message) : helper gardé en variable
  membre de `capture.gd` ; chaque graine = coroutine surveillée ; attente explicite du **nouveau** monstre
  construit (maillage posé, délai `build_timeout_s`) ; délai max par graine (`seed_timeout_s`) avec
  `ÉCHEC graine N : délai … dépassé à l'étape « … »` puis graine suivante ; journal `AUDIT graine N : début /
  construit / fin` ; `AUDIT CAPTURES : n/N graine(s) OK, échecs : […]` en fin. Même principe dans `pm_audit.gd`.

**Procédure avant / après** (PowerShell, dans le dépôt principal ; l'utilisateur ne joue pas, éditeur
fermé, un seul Godot ; `godot` = l'exécutable *console* de Godot 4.7 pour voir et rediriger la sortie).
Les deux séries utilisent les mêmes outils et les mêmes graines ; seules les graines changent si on en
passe après `audit` / après le CSV.
```powershell
cd C:\Users\natha\Documents\Godot\Workspace\horreur
git status --short                                   # vide, sur main (code d'origine)
# 1. AVANT : outils de la branche posés sur le code d'origine, sans toucher à l'index
git restore --source=monstres-refonte --worktree -- tools/audit_settings.gd tools/audit_settings.tres tools/pm_audit.gd tools/pm_audit_measures.gd tools/screenshots
godot --headless --path . --import
New-Item -ItemType Directory -Force docs/monstres/captures/avant | Out-Null
godot --headless --path . --fixed-fps 60 -s res://tools/pm_audit.gd -- res://docs/monstres/captures/avant/audit.csv | Tee-Object docs/monstres/captures/avant/audit.txt
godot --path . --resolution 1600x900 --fixed-fps 60 -s res://tools/screenshots/capture.gd -- res://docs/monstres/captures/avant audit | Tee-Object docs/monstres/captures/avant/captures.txt
git restore --worktree -- tools/screenshots          # remet capture.gd de main
git clean -f -- tools/audit_settings.* tools/pm_audit* tools/screenshots/audit_* tools/screenshots/monster_audit_shots.*
# 2. APRÈS : code de la branche (détaché : la branche est déjà extraite dans le worktree des agents)
git switch --detach monstres-refonte
git rev-parse --short HEAD > docs/monstres/captures/apres_commit.txt
godot --headless --path . --import
New-Item -ItemType Directory -Force docs/monstres/captures/apres | Out-Null
godot --headless --path . --fixed-fps 60 -s res://tools/pm_audit.gd -- res://docs/monstres/captures/apres/audit.csv | Tee-Object docs/monstres/captures/apres/audit.txt
godot --path . --resolution 1600x900 --fixed-fps 60 -s res://tools/screenshots/capture.gd -- res://docs/monstres/captures/apres audit | Tee-Object docs/monstres/captures/apres/captures.txt
# 3. Retour
git switch main
godot --headless --path . --import                  # avant de rouvrir l'éditeur
```
Lire : `Select-String "ÉCHEC|RÉSUMÉ|FLASH" docs/monstres/captures/*/audit.txt, docs/monstres/captures/*/captures.txt`.
Les sorties restent non suivies dans le dépôt principal ; en garder dans la branche (worktree des agents,
`docs/` extrait) : `audit.txt`, `audit.csv`, `flash.csv`, `planche_*.png`, `marche_graine_*.png` et 6 vues
de `graines/` par série (pas tout `graines/`, ~80 images : disque presque plein). Puis écrire
`docs/monstres/AUDIT.md` (chiffres « avant » + 1 ligne par graine, colonne « après » remplie phase par phase).
Les captures se font fenêtre visible : à lancer seulement quand l'utilisateur ne joue pas.

### Phase 1 : suppression des flashs de lumière
**Prompt agent**
```
Projet `horreur`, lire CLAUDE.md, .claude/rules/monsters.md, docs/monstres/PLAN.md §1 « Flashs » et §5.
Phase 1 : supprimer les flashs. Causes identifiées : pm_monster.gd l.193 (émission des yeux ×5 non
lissée), game/pm_game_world.gd `_exposure` (bord franc du cône), game/pm_spawn_sync.gd (exposition
en escalier chez les clients), body/pm_materials.gd (yeux roughness 0.08 / metallic_specular 0.9),
body/pm_skin.gdshader (RIM 0.35, rugosité 0.12, émission cendre/lanterne), anim/pm_animator.gd
(stop_motion).
À faire :
- Ressource de réglage monsters/procedural/tuning/pm_light_tuning.tres (+ script PMLightTuning) :
  émission max des yeux, vitesse de lissage, rugosité minimale, plafond d'émission de la peau.
- Yeux : reflet de type tapetum (shader des yeux : brillance ∝ exposition à la lampe × alignement
  regard/vue, bornée sous le seuil HDR du bloom), plus d'émission propre forte ; valeur lissée par
  ressort amorti (pas de saut d'une image à l'autre), aussi côté client (interpoler l'exposition reçue).
- _exposure : atténuation douce au bord du cône (smoothstep), pas de coupure.
- Peau : rugosité plancher (AA spéculaire), RIM seulement si la matière le demande, émission
  cendre/lanterne plafonnée et pulsée lentement.
- stop_motion : garder la pose sautée mais pas en dessous d'une cadence de la ressource.
Tests : tests/test_pm_flashes.gd : pour 30 graines, simule 5 s avec une lampe qui balaie la tête
(PMWorld de test) : |Δ émission| par image < seuil de la ressource, émission max < plafond.
Avant/après : mode audit de capture (phase 0) : compter les sauts « FLASH » sur les 20 graines ;
critère : 0 saut au-dessus du seuil hors allumage de la lampe. Regarder les planches.
Lancer le test seul, puis test_procedural_monster_*. Commit `[skip ci]`, pull --rebase, push.
```

**État : codé le 13/12/2026, validé en exécution le 14/12/2026** (`docs/monstres/AUDIT.md`). Validation d'origine :
- `godot --headless --path . --import` (nouvelles classes `PMLightTuning`, `PMEyeGlow`, `PMLightExposure`,
  nouveau shader `pm_eyes.gdshader`, ressource `tuning/pm_light_tuning.tres`) : aucune erreur de compilation.
- Tests : `-- test_pm_flashes` seul, puis `-- test_procedural_monster` (anim, body, genome, viewer) et
  `-- test_procedural_spawner`.
- Captures (phase 0 pas encore faite, donc pas de « avant » chiffré) : quand le mode `audit` existera,
  compter les lignes « FLASH graine N » sur les 20 graines (critère : 0 saut hors allumage de la lampe),
  regarder les planches : yeux qui reflètent doucement de face, pas d'ampoule ; plus de halo de bloom
  sur les yeux ni sur la cendre / Lanterne ; peau mouillée sans scintillement ; Pantin sans clignotement.
- En jeu (plus tard, à 2 joueurs) : balayage de lampe sur un monstre chez l'hôte ET chez le client.

Écarts / choix :
- `pm_spawn_sync.gd` non modifié : l'exposition reçue en escalier est lissée côté client par
  `PMEyeGlow.update()` (appelé à chaque image par `ProcMonster._process`, marionnettes comprises).
- Le gène `eye_glow` ne règle plus l'intensité absolue (0,25-3,0) mais un facteur 0,6-1,0 du reflet
  (`eye_gene_min_factor`) ; `phen.eye_glow` reste utilisé par le combo qui le teste.
- Le bord doux du cône change aussi les seuils vus par `PMBrain` (> 0,3 / < 0,1) : un peu plus
  sensible près du centre du faisceau, un peu moins au bord ; à surveiller.
- La fin de portée de la lampe est aussi adoucie (avant : 0,2 puis 0 d'un coup à `spot_range`).
- `stop_motion` : cadence minimale 12 i/s (le combo à 9 passe à 12).
- Non traité : bloom de la visionneuse (`viewer_room.gd`, ampoules à 6,0), hors monstres.

### Phase 2 : archétypes (direction artistique, fin du « trop particulier »)
**Prompt agent**
```
Projet `horreur`, lire CLAUDE.md, .claude/rules/monsters.md, docs/monstres/PLAN.md §1, §3, §4, §5,
genome/*.gd (lecture par plages).
Phase 2 : la graine choisit d'abord un archétype dirigé, les gènes sont tirés dans ses plages.
- PMArchetype (Resource, monsters/procedural/archetypes/pm_archetype.gd) : nom, poids, plans permis,
  plages par gène (dictionnaire gène → Vector2), pièces signature et secondaires permises (noms),
  matières permises, profil de voix, réglages de démarche, combos favorisés.
- PMArchetypeRegistry : LIST de preload ; choix déterministe par la graine.
- 8 archétypes .tres de départ, chacun avec UNE idée lisible (exemples : le Grand Maigre penché,
  l'Écorché à quatre pattes à gueule démesurée, la Mère-araignée, le Noyé gonflé, le Rampant
  désarticulé, la Grappe de chair, le Ver-gueule, le Pantin de cire). Les décrire en 3 lignes dans
  docs/monstres/ARCHETYPES.md (silhouette, signature, matière, voix, démarche).
- PMGenome.from_seed : tirage dans les plages de l'archétype (les gènes restent des 0..1 : mutation
  et croisement inchangés ; croiser deux archétypes = archétype du premier parent).
- Budget de détails (PMDetailBudget, réglé par ressource) : 1 signature + ≤ 2 secondaires ;
  les gènes de détail hors budget sont mis à 0 dans le phénotype.
- La rareté ne récompense plus l'aberration seule (garder l'affichage, changer le barème).
- Visionneuse : afficher l'archétype.
Tests : tests/test_pm_archetypes.gd : chaque archétype produit 50 graines valides ; gènes dans les
plages ; budget respecté ; répartition des archétypes conforme aux poids (±) sur 2000 graines ;
déterminisme (même graine → même empreinte). Lancer aussi test_procedural_monster_genome/body/anim.
Avant/après : planches audit 20 graines ; dans le compte rendu, dire pour chaque graine si le concept
est lisible. Acceptation : ≥ 15/20 lisibles à l'œil. Commit `[skip ci]`, pull --rebase, push.
```

**État : codé le 13/12/2026, validé en exécution le 14/12/2026** (`docs/monstres/AUDIT.md`). Validation d'origine :
- `godot --headless --path . --import` : nouvelles classes `PMArchetype`, `PMArchetypeRegistry`,
  `PMDetails`, `PMDetailBudget`, `PMRarity`, `PMRarityTuning`, 8 `.tres` d'archétypes, 2 `.tres` de réglage.
- Tests : `-- test_pm_archetypes` seul, puis `-- test_procedural_monster` (genome, body, anim, viewer),
  `-- test_procedural_spawner`, `-- test_survival_director` (filtre de gènes du rôdeur) et `-- test_code_size`.
  Lire les lignes imprimées : répartition des archétypes, plans, rangs de rareté, combos distincts.
- Captures : planches `audit` 20 graines (mode de la phase 0) ; dire graine par graine si le concept est
  lisible (acceptation ≥ 15/20). Régler ensuite les plages des `.tres` et `pm_rarity_tuning.tres`
  (seuils de rang fixés à l'estime).

Écarts / choix :
- Mutation et croisement : algorithme inchangé, mais le résultat est **ramené dans les plages** de
  l'archétype (`PMArchetype.clamp_genes`) ; sinon une macro-mutation ressortait un « trop particulier ».
- `PMCoherence` : serpent et rampant gardent leur démarche si elle est déjà permise (avant : remappage
  `gait % 3` qui transformait « se tord » en « glisse »).
- L'archétype « Grand Maigre penché » a l'id `grand_maigre` (même mot que le monstre fait main
  `monsters/grand_maigre/`, registres distincts ; aligné sur les profils de voix de la phase 7).
- Test `test_procedural_monster_genome` : seuls les plans permis par les archétypes sortent (6 sur 10 :
  hexapode, mille-pattes, flottant et tripode n'ont pas d'archétype) ; seuils abaissés à 15 combos
  distincts et 3 rangs de rareté. Le combo « Lanterne vivante » ne peut plus sortir (`eye_glow` ≤ 0,25).
- Pièces « pièce seule » (`jaw_teeth`, `long_fingers`, `ball_joints`) : noms réservés, construites en phase 4.

#### API livrée par la phase 2 (pour les phases 3 à 8)
- **Génome** : `PMGenome.from_seed(s)` = `from_seed_in(s, PMArchetypeRegistry.pick(s))` ;
  `genome.archetype_id: StringName` (vide = génome libre, ancien comportement) ; `genome.get_archetype()`.
  L'empreinte (`fingerprint()`) commence par l'id d'archétype. Réseau : toujours la graine seule.
- **`PMArchetype`** (`monsters/procedural/archetypes/pm_archetype.gd`, Resource) :
  `id: StringName` (stable), `display_name`, `idea`, `weight`, `plans: PackedInt32Array` (`PMGeneTable.Plan`),
  `gene_ranges: Dictionary[StringName, Vector2]` (gène absent = 0..1), `signature_parts` / `secondary_parts:
  PackedStringArray` (noms de détails), `skins: PackedStringArray` (ids `PMArchetype.SKIN_IDS` : pale, raw,
  bark, mold, plastic, wax, ash, drowned — **la phase 5 nomme ses `PMSkinPreset` pareil**),
  `gaits: PackedInt32Array` (`PMGeneTable.Gait`), `voice_profile: StringName` (= id, clé de
  `PMVoiceProfiles.BY_ARCHETYPE`), `gait_tuning: Dictionary[StringName, float]` (libre, à lire par la phase 6 :
  lean, stillness, stride, crouch, lunge, weight, sway, scuttle, bounce, roll, wave, jerk_bias, stop_motion),
  `signature_combos: PackedStringArray` (combos toujours actifs). Méthodes : `range_of`, `sample`,
  `clamp_genes`, `position_in_range`, `skin_kinds()`.
- **`PMArchetypeRegistry`** : `LIST`, `pick(seed)`, `pick_weighted(t)`, `get_by_id(id)`, `total_weight()`, `max_weight()`.
  Ajouter un archétype : `archetypes/<id>.tres` + 1 ligne dans `LIST` (+ profil de voix `audio/profiles/<id>.tres`).
- **Phénotype** : `p.archetype: PMArchetype` (null possible), `p.archetype_name()`,
  `p.signature_detail: StringName`, `p.details: Array[StringName]` (signature en tête, puis ≤ 2 secondaires).
  **La phase 4 choisit ses pièces dans `p.details`** ; un nom de `PMDetails.PART_ONLY` = une pièce à construire.
- **`PMDetails`** (`genome/pm_details.gd`) : `PHENOTYPE_DETAILS` (horns, spikes, growths, tentacles,
  body_mouths, eyes, rags, extra_limb, tail, extra_heads : gènes remis à 0 hors budget), `PART_ONLY`
  (à remplacer par `PMPartRegistry` en phase 4), `has_detail(p, d)`, `count_present(p)`, `is_known(d)`.
  Réglages : `tuning/pm_detail_budget.tres` (`PMDetailBudget` : max_secondary, minimums de la signature...).
- **Ordre du constructeur** : gènes → plan/matière/démarche parmi ceux de l'archétype → `PMCoherence` →
  `PMDetails` → `PMCombos.apply(p, archetype.signature_combos)` → `PMTraits` → `PMRarity.rate` → `PMNaming`.
- **Rareté** : `PMRarity.rate(p, aberration)` ; barème `tuning/pm_rarity_tuning.tres` (aberration × 0,5,
  archétype rare, combos émergents, gènes de forme au bord des plages). La phase 8 (score qualité) est
  distincte : la rareté reste un affichage.
- Description des 8 archétypes : `docs/monstres/ARCHETYPES.md`.

### Phase 3 : corps soudé (SDF + Surface Nets + poids de peau)
**Prompt agent**
```
Projet `horreur`, lire CLAUDE.md, .claude/rules/monsters.md, docs/monstres/PLAN.md §1 « Formes »,
§4, §5, body/pm_mesh_builder.gd, body/pm_body_spec.gd.
Phase 3 : remplacer la pile de primitives par un corps unique soudé.
Étape A (banc, obligatoire avant le reste) : PMSdfField (cônes-capsules à rayon variable,
ellipsoïdes, union douce smin avec rayon de raccord par articulation, soustraction douce) et
PMSurfaceNets (grille à bande étroite : grille grossière puis raffinage seulement là où |d| < taille
de cellule ; sélection des primitives par AABB par bloc). Mesurer en headless sur 50 graines : temps
de construction sur fil de travail (cible médiane < 150 ms, max < 400 ms), triangles (cible 6-15 k).
Si la cible n'est pas tenue après optimisation, écrire le constat dans docs/monstres/AUDIT.md et
garder le repli : tubes à 16 côtés + raccords soudés (anneaux fusionnés aux jonctions) ; ne pas
passer en GDExtension sans accord de l'utilisateur.
Étape B : poids de peau à 4 os (distance aux segments d'os des primitives qui dominent le champ,
lissée, normalisée) ; couleur de sommet = cavité/occlusion estimée depuis la SDF (quelques
échantillons le long de la normale) ; position de repos conservée dans UV/UV2 (motifs stables).
Les yeux restent une surface à part. Supprimer cull_disabled (maillage fermé).
Réglages (résolution, rayons de raccord, nombre d'échantillons d'occlusion) : ressource
tuning/pm_mesh_tuning.tres.
Tests : test_procedural_monster_body adapté (sommets, NaN, indices, pieds au sol) +
tests/test_pm_sdf_mesh.gd : maillage fermé (chaque arête partagée par 2 triangles), normales unitaires,
somme des poids = 1, ≤ 4 os par sommet, temps de construction sous les cibles.
Avant/après : planches audit ; acceptation : plus aucune jonction visible ni cône de bout sur les
20 graines (le dire graine par graine). Commit `[skip ci]`, pull --rebase, push.
```

**État : codé le 13/12/2026, validé en exécution le 14/12/2026** (`docs/monstres/AUDIT.md`). Validation d'origine :
- `godot --headless --path . --import` : nouvelles classes `PMSdfField`, `PMSurfaceNets`, `PMSdfSkin`,
  `PMSdfMesher`, `PMMeshTuning` (+ `tuning/pm_mesh_tuning.tres`).
- Tests : `-- test_pm_sdf_mesh` seul (sphère, deux capsules soudées, puis **banc** sur `bench_seeds` = 50
  graines : lire les lignes « banc corps soudé », « triangles soudés », « moyenne : champ / grille / peau »),
  puis `-- test_procedural_monster` (body avec le constructeur actif, anim, viewer), `-- test_procedural_spawner`,
  `-- test_pm_materials` (phase 5, lit `COLOR.a`/`CUSTOM0`), `-- test_code_size`.
- Captures : planches `audit` 20 graines ; dire graine par graine s'il reste une jonction ou un cône de bout.
- **Si le banc échoue** (médiane ≥ 150 ms ou max ≥ 400 ms) : d'abord régler `pm_mesh_tuning.tres`
  (`target_triangles` plus bas, `block_cells`, `tube_subdivisions` 1, `ao_samples` 2) ; sinon écrire le
  constat dans `docs/monstres/AUDIT.md` et remettre le repli : `builder = 1` (LEGACY) dans
  `tuning/pm_mesh_tuning.tres` (une ligne, rien d'autre à toucher). Pas de GDExtension sans accord.

Écarts / choix :
- Pas de « tubes à 16 côtés + anneaux fusionnés » écrit : le repli est le constructeur historique tel quel,
  sélectionnable par `PMMeshTuning.builder` (le banc ne pouvait pas tourner avant d'écrire le reste).
- Taille de cellule **adaptative** : déduite de la surface estimée des primitives et de `target_triangles`
  (9000 par défaut), bornée par `cell_min`/`cell_max`/`max_points_axis` : les petits et grands monstres ont
  un nombre de triangles comparable.
- Primitives plus fines que `thin_cells` × cellule (griffes, dents, lambeaux, petits pédoncules) : **pas
  soudées**, maillées à part comme avant (rigides, ancien tube) dans la surface de peau, sinon elles
  disparaîtraient de la grille. La phase 4 les remplace par ses pièces (`Prim.detached` force ce chemin).
- Les cellules voisines d'une arête qui change de signe sont calculées à la demande : maillage fermé même si
  le tri des blocs se trompe. Les arêtes non manifold (2 nappes dans une cellule) sont tolérées à 1 %.
- Normales = gradient de l'interpolation trilinéaire (pas d'évaluation en plus) ; occlusion échantillonnée
  sur la grille déjà calculée (trilinéaire), pas sur le champ.
- `test_procedural_monster_body` : 50 graines et seuil `bench_max_ms` en corps soudé, 220 graines et 60 ms
  en repli.

#### API livrée par la phase 3 (pour la phase 4 et suivantes)
- **Entrée inchangée** : `PMMeshBuilder.build(spec)` / `build_buffers(spec)` → `[peau, yeux]`
  (`PMMeshBuilder.Buf`) ; `ProcMonster.prebuild` n'a pas changé. La bascule est lue dans
  `PMMeshTuning.shared().builder` (`SDF` / `LEGACY`) ; `PMMeshTuning.override(t)` pour les tests
  (`null` = recharger la ressource). Repli seul : `PMMeshBuilder.build_buffers_legacy(spec)`.
- **Ajouter au corps soudé** = ajouter des `PMBodySpec.Prim` comme avant (`add_tube`, `add_spike`,
  `add_ellipsoid`) : tubes → chaînes de cônes-capsules (Catmull-Rom, `tube_subdivisions` par segment,
  section aplatie `ellipse` gérée), ellipsoïdes → ellipsoïdes SDF. Champs nouveaux de `Prim` :
  `op` (`Prim.Op.UNION` par défaut, `Prim.Op.SUBTRACT` = **soustraction douce** : orbites, plaies,
  ventre creux), `blend` (rayon de raccord imposé en m, < 0 = auto : `blend_ratio` × rayon moyen,
  `keratin_blend_ratio` si `mask < 0.5`), `detached` (jamais soudé : pièce rigide à part).
  Les soustractions sont appliquées après toutes les unions, quel que soit leur ordre dans `spec.prims`.
  Une soustraction n'a pas de poids de peau : la paroi creusée prend les os des unions voisines.
- **Sculpt (côtes, colonne, arcade, plis, bruit à 2 échelles)** : nouvelles formes d'élément dans
  `PMSdfField` (`Elem.type`, `dist()`), et bruit de déplacement à appliquer dans `PMSdfField.eval()`
  après le repli des éléments (rester Lipschitz ≈ 1 : amplitude bornée, sinon trous ou tri des blocs faux ;
  `block_margin` à relever si besoin). Réglages dans `PMMeshTuning` ou une ressource de sculpt à part.
- **Pièces rigides (PMPart)** : à ajouter à `bufs[0]` (même matériau, surface peau) avec
  `Buf.add(pos, normal, color, mask, os, os2, poids2)` (`COLOR.a` = 1, `CUSTOM0` = 0 automatiquement),
  ou une surface à part si leur matière diffère. Le point d'attache sur la peau : `spec.surface_point`.
- **Mesures** : `PMSdfMesher.build_report(spec, tuning, report)` remplit `PMSdfMesher.Report`
  (ms par étape, cellule, éléments, pièces, évaluations du champ, blocs raffinés,
  `welded_vertices`/`welded_triangles` = début de `bufs[0]`, le reste étant les pièces).
- **Canaux** : voir la convention ci-dessous (`COLOR.a` occlusion, `CUSTOM0.x` humidité, `UV2.y` masque).
  Poids de peau : 4 os par sommet, somme 1 (`Buf.add_skinned`).

#### Convention des canaux du maillage de peau (proposée par la phase 5, lue par `pm_skin.gdshader`)
- `UV.xy` + `UV2.x` : position de repos (x, y, z), en mètres du corps (motifs et relief triplanaire stables).
- `UV2.y` : masque de matière (0 = kératine/os, ~0,5 = tissu, 1 = chair). **Seule source du masque** pour le shader.
- `COLOR.rgb` : teinte d'albédo (sRGB, comme avant).
- `COLOR.a` : **occlusion de cavité** (1 = surface exposée, valeur neutre ; 0 = creux le plus profond).
  La phase 3 l'écrit depuis la SDF ; sans elle, le constructeur écrit 1,0 (le shader reste correct).
  Avant la phase 5, `COLOR.a` dupliquait le masque : ne plus l'y mettre.
- Humidité locale (bouche, yeux, plaies) : `CUSTOM0.x` n'est pas utilisé ; le shader la déduit du
  masque (tissu) et de la cavité. Si une phase ajoute un vrai canal d'humidité, l'écrire ici.
- **Accord phase 3 (13/12/2026)** : convention acceptée telle quelle. Le corps soudé (`PMSdfMesher`)
  écrit `COLOR.rgb` = teinte mêlée des primitives dominantes, `COLOR.a` = occlusion SDF (1 exposé,
  0 creux), `UV2.y` = masque mêlé. Le constructeur historique (`PMMeshBuilder`, repli) écrit
  désormais `COLOR.a = 1.0`. En plus, le corps soudé écrit **`CUSTOM0.x` = humidité locale** 0..1
  (format `Mesh.ARRAY_CUSTOM_R_FLOAT`, proximité des os `MOUTH`/`JAW`) ; le repli n'écrit pas
  `CUSTOM0` (le shader lit alors 0). Le shader peut prendre `max(CUSTOM0.x, sa déduction)` ;
  côté shader : `varying float wet_local; ... wet_local = CUSTOM0.x;` dans `vertex()`.
- Phase 3 retire `cull_disabled` de `pm_skin.gdshader` (maillage fermé, normales sortantes, ordre
  des sommets « horaire vu de l'extérieur » comme le reste de Godot) : une seule ligne, faite au
  début de la phase 3 ; la phase 5 garde la main sur le reste du shader.
- **Lu par la phase 5** : `wet_local = CUSTOM0.x` (vertex), humidité locale = `max(CUSTOM0.x, 1 - COLOR.a) × wet_cavity`.
- **Surface des yeux** (phase 5) : `COLOR.rgb` = direction locale sur le globe × 0,5 + 0,5 (z local =
  regard, x local = haut), écrite par `PMMeshBuilder._ellipsoid` quand `surface == 1` ; le globe est
  orienté par `PMPlannerHeads.eyeball` (`Basis(f.z, f.x, f.y)`). Un nouveau mailleur d'yeux doit garder ça.

### Phase 4 : sculpt et pièces de détail (« plus intéressant que des formes simples »)
**Prompt agent**
```
Projet `horreur`, lire CLAUDE.md, .claude/rules/monsters.md, docs/monstres/PLAN.md §3, §4, §5
et docs/monstres/ARCHETYPES.md. Prérequis : phase 3 faite.
Phase 4 : détails anatomiques et pièces.
- Sculpt dans la SDF (opérations par archétype, réglées par ressource) : côtes et clavicules
  saillantes, colonne en relief, orbites creusées, arcade, ventre creux, plis de peau, plaies
  (soustraction douce), bruit de déplacement à 2 échelles (domain warp) borné.
- PMPart (base) + PMPartRegistry : pièces paramétriques maillées à part, attachées à un os (rigides,
  sans peau), chacune un fichier : mâchoire et rangées de dents irrégulières, main à 3-5 doigts
  articulés, pied/sabot/griffe de marche, cornes annelées spiralées, plaques dorsales, épines de
  kératine, pédoncule oculaire, lambeaux de tissu. Pièces choisies par l'archétype et le budget de
  détails (phase 2).
- Option : pièces CC0 externes seulement si elles sont meilleures que le procédural (créditer).
Tests : tests/test_pm_parts.gd : chaque pièce du registre se construit pour 20 graines (sommets > 0,
pas de NaN, dans les bornes du corps, attachée à un os valide) ; budget de détails respecté.
Avant/après : planches audit, gros plans tête et mains ; acceptation : chaque monstre montre au moins
une pièce signature lisible et une tête avec orbites/dents. Commit `[skip ci]`, pull --rebase, push.
```

**État : codé le 13/12/2026, validé en exécution le 14/12/2026** (`docs/monstres/AUDIT.md`). Validation d'origine :
- `godot --headless --path . --import` : nouvelles classes `PMPart`, `PMPartRegistry`, `PMPartTuning`,
  `PMSculpt`, `PMSculptTuning` (+ `tuning/pm_part_tuning.tres`, `tuning/pm_sculpt_tuning.tres`), 9 pièces
  `parts/pm_part_*.gd` (sans `class_name`), champ `sculpt` ajouté aux 8 archétypes `.tres`.
- Tests : `-- test_pm_parts` seul (lire « pièce X : N graines », la répartition des pièces, « sculpt :
  maillage … ms sans, … ms avec »), puis `-- test_pm_sdf_mesh` (**banc** : le sculpt et le bruit ajoutent
  des éléments et 15 trigonométries par évaluation près de la surface), `-- test_procedural_monster`,
  `-- test_pm_archetypes`, `-- test_procedural_spawner`, `-- test_pm_materials`, `-- test_code_size`.
- Si le banc dépasse : baisser `elem_budget` (48) et `noise_slope_max`/amplitudes dans
  `pm_sculpt_tuning.tres`, ou mettre `noise` à 0 dans les archétypes ; les pièces (maillées à part,
  hors SDF) ne coûtent presque rien.
- Captures : planches `audit` 20 graines + gros plans tête et mains ; dire graine par graine si la pièce
  signature est lisible et si la tête montre orbites et dents. Régler ensuite `pm_part_tuning.tres`,
  `pm_sculpt_tuning.tres` et les dictionnaires `sculpt` des archétypes (valeurs fixées à l'estime).

Écarts / choix :
- Pièces = primitives `Prim.detached` (tubes / ellipsoïdes rigides, maillés à part par
  `PMMeshBuilder.add_prim`) : marchent aussi avec le repli historique, aucun nouveau mailleur. Les formes
  viennent des profils (rayons alternés lissés par Catmull-Rom : anneaux de corne, jointures de doigts,
  vertèbres ; `Prim.ellipse` : plaques, haillons).
- Ce qui était codé dans les planificateurs est déplacé dans les pièces : dents (têtes), griffes (membres),
  cornes / épines / haillons (ajouts), pédoncules oculaires (têtes). Les dents des bouches sur le corps
  restent dans `PMPlannerExtras`.
- Pièces structurelles (dents, mains, pieds, pédoncules) toujours construites quand le corps s'y prête ;
  leur détail (`jaw_teeth`, `long_fingers`, `eyes`) les amplifie (`signature_scale` / `secondary_scale`).
  `ball_joints`, `horns`, `rags`, `spikes` : seulement si le détail est dans le budget. Épines OU plaques
  (groupe exclusif « dorsal », poids `plate_weight`).
- Sculpt seulement avec le corps soudé (`PMMeshTuning.builder = SDF`) ; le repli ignore les soustractions.
  Ordre de priorité dans le budget : orbites, arcades, côtes, colonne, clavicules, ventre, plaies, plis.
  Reliefs fins : `Prim.weld` (soudé même sous `thin_cells`), rayon ≥ `min_cells` × cellule ;
  `Prim.subdivisions = 1` (moitié moins d'éléments qu'un tube normal).
- Plaies : creux seulement (une soustraction n'a pas de couleur) ; c'est la cavité (`COLOR.a`) et
  l'humidité déduite par le shader (`1 - COLOR.a`) qui les rendent sombres et humides.
- Pas de pièce CC0 externe (disque presque plein ; le procédural suffit pour l'instant).

#### API livrée par la phase 4
- **Pièce** : `parts/pm_part_<nom>.gd` (`extends PMPart`) + 1 ligne dans `PMPartRegistry.LIST`. À surcharger :
  `id()`, `detail()` (nom `PMDetails`, vide = aucun), `structural()`, `group()` / `group_weight(pl)`,
  `fits(pl)`, `build(pl, ctx: PMPart.Ctx)` (`ctx.rng` flux propre, `ctx.signature`, `ctx.present`,
  `ctx.scale`). Aides : `rigid_tube`, `rigid_ellipsoid`, `perp`, `jitter` ; masques `KERATIN`/`TISSUE`/`FLESH`.
- **Registre** : `make_all()`, `get_by_id(id)`, `details()`, `wanted(part, pl)`, `choose(pl)`,
  `build_one(part, pl)`, `build_all(pl)`. Résultat : `spec.parts` (id → `Vector2i` plage de primitives),
  `spec.body_bounds` (corps avant pièces).
- **Planificateur** : `PMBodyPlanner.build(p)` = `build_base(p)` (colonne, membres, têtes, ajouts) puis
  pièces, sculpt, sol, bornes. Yeux posés : `pl.eye_bones/eye_pos/eye_nrm/eye_sizes`.
- **Sculpt** : `PMSculpt.apply(pl)` ; intensités `PMArchetype.sculpt` (orbits, brow, ribs, clavicles,
  spine_ridge, belly_hollow, folds, wounds, noise), défauts et tailles `PMSculptTuning`. Bruit :
  `spec.noise_amp/noise_freq/noise_warp/noise_offset` → `PMSdfField.displacement(p)` dans `eval()`.
- **Prim** : `weld` (toujours soudé), `subdivisions` (sous-segments SDF, 0 = réglage global).

### Phase 5 : matériaux
**Prompt agent**
```
Projet `horreur`, lire CLAUDE.md, .claude/rules/monsters.md, docs/monstres/PLAN.md §1 « Matériaux »,
§3, §5, body/pm_skin.gdshader, body/pm_materials.gd. Prérequis : phase 3 (couleur de sommet = cavité).
Phase 5 : vraies matières.
- PMSkinPreset (Resource) + PMSkinRegistry : une matière = un .tres (rampe d'albédo, rugosité,
  humidité, SSS, échelle et force du détail normal, texture de détail, couleur de cavité, émission
  plafonnée). Remplacer les `if skin_type` du shader par ces paramètres.
- Shader : NORMAL_MAP de détail triplanaire sur la position de repos (pores, plis, écailles,
  écorce) avec textures CC0 (ambientCG / Poly Haven : peau, cuir, écorce, roche, à ranger dans
  assets/textures/monsters/, créditées) + bruit procédural ; cavité depuis la couleur de sommet ;
  sss_mode_skin et transmission pour la chair ; humidité localisée (bouche, yeux, plaies) au lieu
  de globale ; rugosité plancher (AA spéculaire, voir phase 1) ; kératine/os séparés par le masque.
- Yeux : shader d'œil (iris, pupille fendue ou ronde, cornée humide, reflet tapetum de la phase 1).
Tests : tests/test_pm_materials.gd : chaque preset se charge, le shader compile (matériau appliqué
sur un maillage dans la scène, aucune erreur), paramètres dans les bornes.
Avant/après : planches audit lampe allumée et éteinte ; acceptation : on distingue chaque matière
sans légende, plus aucun aspect « plastique » hors matière plastique.
Perf : mesurer le coût GPU (8 monstres plein écran dans la visionneuse, groupe) avant/après.
Commit `[skip ci]`, pull --rebase, push.
```

**État : codé le 13/12/2026, validé en exécution le 14/12/2026** (`docs/monstres/AUDIT.md`). Validation d'origine :
- `godot --headless --path . --import` : nouvelles classes `PMSkinPreset`, `PMSkinRegistry`, `PMEyeTuning`,
  8 matières `materials/<id>.tres`, `tuning/pm_eye_tuning.tres`, include `body/pm_noise.gdshaderinc` ;
  shaders `pm_skin.gdshader` (réécrit) et `pm_eyes.gdshader` : **aucune erreur de compilation de shader**
  (regarder la sortie : `grep -E "ERROR|SHADER"`).
- Tests : `-- test_pm_materials` seul (si la ligne « uniformes des shaders indisponibles » s'affiche, la
  compilation n'est vérifiée que par la scène : aucune ligne ERROR attendue), puis `-- test_pm_flashes`
  (non-régression phase 1), `-- test_procedural_monster` (body : yeux orientés), `-- test_pm_sdf_mesh`, `-- test_code_size`.
- Captures `audit` lampe allumée ET éteinte, 20 graines : chaque matière reconnaissable sans légende
  (pâle à pores, chair striée humide, écorce sillonnée, moisissure en plaques duveteuses, plastique lisse
  à coutures, cire à coulures translucide, cendre craquelée rougeoyante, noyé marbré ridé) ; creux plus
  sombres (avec la cavité de la phase 3) ; bouche/orbites humides, peau sèche ailleurs ; yeux : iris,
  pupille ronde ou fendue, qui se contracte sous la lampe ; **aucun scintillement du relief** en
  s'éloignant (atténuation `pm_lod_fade`) ni de la cornée ; pas de halo sur la cendre.
- Perf GPU : 8 monstres plein écran dans la visionneuse, avant/après (le bruit cellulaire 27 cellules et
  les fbm sont le coût principal ; chaque couche est sautée quand son poids est 0).
- Réglages à l'œil ensuite : `materials/*.tres` (profondeurs `relief_depth`, fréquences), `pm_eye_tuning.tres`.

Écarts / choix :
- Relief **sans NORMAL_MAP ni tangentes** : hauteur procédurale (bruit 3D sur la position de repos,
  donc sans couture ni étirement, mieux qu'un triplanaire pour du bruit) appliquée à `NORMAL` par
  « surface gradient » (dérivées écran, Mikkelsen 2010 : marche sur maillage skinné). Le triplanaire
  sert seulement à la future texture de hauteur (poids = normale du modèle déjà skinnée : léger
  glissement du mélange quand un membre tourne ; si gênant, stocker la normale de repos dans `CUSTOM1`).
- Couleurs des matières (`cavity_color`, `patch_color`, `transmission_color`, `crack_emission`,
  `keratin_tint`) : **linéaires**, sans conversion sRGB (comme les littéraux de l'ancien shader).
- Liseré : vient de `PMSkinPreset.rim` (mêmes valeurs que la phase 1) ; `PMLightTuning.skin_rim` reste un repli.
  Émission : `material_emission_cap` (matière) puis `emission_cap` (PMLightTuning), plafond **par la teinte**
  (plus de cendre qui vire au jaune en saturant un canal).
- Humidité : le gène `wetness` n'est plus global (×0,8 partout) : `wet_base` en global, le reste dans la
  bouche (`CUSTOM0.x`), les cavités, le sang et les creux fins.
- Yeux : changement de maillage (globe orienté dans `pm_planner_heads.gd`, direction locale en
  `COLOR.rgb` dans `pm_mesh_builder.gd`) ; la pupille suit le niveau lissé de `PMEyeGlow` (ressort), le
  reflet passe surtout par la pupille (énergie ≤ celle de la phase 1, plafond inchangé) ; cornée en
  clearcoat à rugosité plancher 0,3. Forme de pupille : flux `pm_eye_pupil:<graine>` (`PMEyeTuning.slit_chance`).
- Ajouter une matière = `materials/<id>.tres` + 1 ligne dans `PMSkinRegistry.LIST`, **mais** pour qu'un
  monstre la tire il faut aussi l'id dans `PMArchetype.SKIN_IDS` + `PMGeneTable.SkinKind`/`SKIN_NAMES` et
  ses couleurs dans `PMPhenotypeBuilder.SKIN_BASE` (génome de la phase 2, pas généralisé ici).
- Le combo Lanterne garde son émission (`inner_glow`), toujours sous `emission_cap`.

**Textures CC0 de relief à ajouter plus tard** (rien téléchargé : disque plein). Une carte de hauteur
(« Displacement », niveaux de gris, canal R) **1k max** par matière, dans
`assets/textures/monsters/<id>_height_1k.png`, branchée par `detail_texture` dans `materials/<id>.tres`
(`detail_tex_scale` ≈ 3-6, `detail_tex_strength` ≈ 0,3-0,6), créditée dans `assets/CREDITS.md`.
Candidates (vérifier le nom exact et la licence CC0 sur le site) :
- `pale`, `drowned` : cuir à pores fins — ambientCG « Leather » (série `Leather0xx`) ou Poly Haven « leather ».
- `raw` : fibres / chair — ambientCG « Fabric » à côtes fines, ou rien (les stries procédurales suffisent).
- `bark` : ambientCG « Bark » (`Bark00x`) ou Poly Haven « bark_brown » / « pine_bark ».
- `mold` : ambientCG « Moss » / « Lichen ».
- `ash` : ambientCG « Ground » craquelé (boue sèche) ou « Rock » volcanique ; Poly Haven « dry_ground ».
- `wax`, `plastic` : pas de texture (lisses par nature).
Budget : 6 textures × ~1 Mo ; mipmaps et filtre linéaire déjà demandés par le shader (`repeat_enable`).

### Phase 6 : locomotion propre
**Prompt agent**
```
Projet `horreur`, lire CLAUDE.md, .claude/rules/monsters.md, docs/monstres/PLAN.md §1 « Animation »,
§5, anim/*.gd (par plages), pm_monster.gd. Indépendante des phases 2-5.
Phase 6 : animation sans glissement, pénétration ni saccade involontaire.
- pm_pose_limbs.gd : raccourcir la cible AVANT l'IK (jambes et bras) ; bassin abaissé si la jambe la
  plus tendue dépasse 95 % de sa portée.
- PMGait piloté par phase : chaque membre a une phase dans le cycle (motif de la démarche :
  alterné, trot, onde, galop, saut), cadence = vitesse / foulée ; seuil de distance seulement en
  secours, sans téléportation (si trop loin : pas rapide planifié).
- Vitesse du corps bornée par la démarche (v_max = foulée / durée mini du pas) ; accélération lissée.
- Hauteur et inclinaison du bassin depuis les appuis réels (moyenne et plan des pieds), rebond lié
  aux posés de pieds ; orientation du pied selon la normale du sol.
- Ressorts amortis (critiques) pour tête, cou, queue, tentacules, mâchoire : suivent avec retard
  au lieu de bruits sinusoïdaux ; une seule couche de « vie » au repos réglée par l'archétype
  (respiration + micro-mouvements), pas d'empilement de bruits.
- Saccades « pantin » réservées à l'archétype/combo qui les porte, pieds toujours plantés.
- Réglages : tuning/pm_gait_tuning.tres.
Tests : tests/test_pm_locomotion.gd : 30 graines × 6 s (marche, virage sur place, arrêt brusque,
sprint) : glissement d'un appui planté < 1 cm, distance pied/appui après IK < 2 cm, jambe jamais
au-delà de la portée, aucun sommet sous le sol (tolérance), vitesse angulaire des os bornée (hors
pantin). Comparer aux chiffres de référence de la phase 0 (tools/pm_audit.gd).
Avant/après : capture d'une séquence de 6 images d'un monstre qui marche (mode audit).
Commit `[skip ci]`, pull --rebase, push.
```
**État : codé le 13/12/2026, validé en exécution le 14/12/2026** (`docs/monstres/AUDIT.md`). Validation d'origine : `test_pm_locomotion` (seuils et pires
valeurs affichées), `test_procedural_monster_anim`, `test_procedural_monster_viewer`,
`test_procedural_spawner`, `test_code_size` ; capture « avant/après » de 6 images d'un monstre qui
marche (mode audit de la phase 0) ; regarder en visionneuse un pantin (stop motion), un mille-pattes
(onde), un galopeur, un monstre en jeu sur pente (pente du bassin, pied incliné).
API : `PMGait` (cycle, `cadence`, `stride`, `duty`, `pattern`, `max_speed()`, `home_of(k)`,
`support_local`, `normal_local`, `puppet`), `PMSpring` (+ `PMSpring.Bank`, `animator.springs`),
`PMAnimator.leg_error` / `leg_stretch` (mesures), `life` / `life_breath` (couche de vie unique),
`reset_springs()` ; `PMPoseLimbs.pelvis_drop`, `apply_legs` ; `ProcMonster._integrate_velocity`.
Réglages : `tuning/pm_gait_tuning.tres` (`PMGaitTuning.shared()`), plus `PMArchetype.gait_tuning`
lu via `PMGaitTuning.arch_value` (stride, scuttle, stillness, weight, lean, sway, crouch, lunge,
wave, bounce, stop_motion, jerk_bias ; `roll` pas encore lu).
Écarts : `tools/pm_audit.gd` (phase 0) absent → le test affiche ses pires valeurs « [mesures] » pour
comparaison ultérieure ; sommets sous le sol mesurés par skinning processeur (repli : axes des os)
avec tolérance = 3 cm + rayon du pied (le bout du pied repose sur le sol, sa peau s'y enfonce) ;
la vitesse du corps est désormais bornée par la démarche (petits monstres à pattes courtes et motif
onde plus lents en sprint : régler `min_step_time`, `duty_wave`, `stride_run_mult` si gênant) ; les
pas suivent le temps réel (plus `anim_speed`, qui ne modifie que la foulée, bornée) ; ondulation des
tentacules et oscillation des pédoncules gardées comme cible (lissée par ressort), pédoncules de
colonie inchangés ; `stilts` garde un balancier lent unique comme signature.

### Phase 7 : audio varié
**Prompt agent**
```
Projet `horreur`, lire CLAUDE.md, .claude/rules/monsters.md, docs/monstres/PLAN.md §1 « Bruits »,
§5, audio/*.gd. Indépendante des phases 3-6 (utilise le profil de voix de la phase 2 s'il existe,
sinon les gènes de voix).
Phase 7 : les bruits ne se répètent plus.
- Banque à variantes : N variantes par catégorie (grognement, cri, râle, cliquetis, souffle, pas ;
  N dans tuning/pm_audio_tuning.tres), chacune avec ses propres paramètres tirés (durée, contour de
  hauteur, voyelle, raucité, rythme). Synthèse sur fil de travail, 22 050 Hz.
- PMVoiceLayer (base) + PMVoiceRegistry : couches (voisé à formants, bruit texturé, transitoire,
  cliquetis, gargouillis, grain prélevé dans un échantillon CC0 transformé) ; une vocalise = 2-3
  couches combinées au moment de jouer (décalages, hauteur, gain tirés).
- Sac mélangé par catégorie (jamais deux fois la même variante de suite) ; catégorie choisie par
  l'état du cerveau (calme, curieux, chasse, attaque, fuite, douleur) au lieu d'un tirage fixe
  à 80 % de cliquetis.
- Profils de voix par archétype (plages de hauteur, couches permises) : deux archétypes ne sonnent
  pas pareil.
- Option : échantillons CC0 (ex. OpenGameArt « 80 CC0 creature SFX », vérifier la licence de chaque
  fichier) comme matière granulaire, crédités dans assets/CREDITS.md.
- Limiter le nombre de voix simultanées (8 monstres) par une ressource.
Tests : tests/test_pm_voice_variety.gd : 60 s simulées → aucune vocalise identique consécutive,
≥ X variantes distinctes entendues (X en ressource) ; empreinte spectrale (énergie par bandes) :
distance moyenne entre deux monstres d'archétypes différents > seuil ; déterminisme de la banque.
Avant/après : comparer au chiffre « vocalisations identiques consécutives » de la phase 0.
Commit `[skip ci]`, pull --rebase, push.
```

**État : codé le 13/12/2026, validé en exécution le 14/12/2026** (`docs/monstres/AUDIT.md`). Validation d'origine : `run_all.gd -- test_pm_voice_variety`
(regarder les lignes imprimées : temps de la banque complète, vocalises / variantes distinctes en 60 s,
distance spectrale moyenne et plus proche entre archétypes ; caler `test_min_distinct` et
`test_spectral_min_distance` dans `tuning/pm_audio_tuning.tres` sur ces chiffres),
`-- test_procedural_monster_anim` (banque migrée vers `PMVoiceBank`), `-- test_procedural_spawner`,
`-- test_code_size` ; écoute dans la visionneuse (bouton son) de 2-3 archétypes.
Fait : `audio/` = `PMVoiceBank` (catégorie -> variantes `PMVoiceVariant`, 22 050 Hz, fil de travail),
`PMVoiceRecipes` (table des catégories : growl, scream, rale, click, chitter, whisper, giggle, breath,
step, slither), `PMVoiceLayer` + `PMVoiceRegistry` + `layers/` (voiced, noise, transient, click,
gurgle, grain), `PMVoiceDirector` + `PMShuffleBag` (catégorie par humeur `PMVoiceMood` depuis
`PMBrain.state`, sac mélangé par catégorie), `PMVoiceProfile` / `PMVoiceProfiles` (id d'archétype ->
`audio/profiles/<id>.tres`, `default.tres` si inconnu ; lit `PMArchetype.voice_profile` puis `id`),
`PMVoiceSpectrum`, réglages `tuning/pm_audio_tuning.tres` (`PMAudioTuning`, dont `max_voices` global).
`PMVoice` supprimé. `ProcMonster` : humeur passée à l'audio, « flinch » joue un râle.
Écarts : pas d'échantillon CC0 (disque presque plein) : la couche `grain` granule une voix synthétisée ;
crochet `PMLayerGrain.sample_sources` (script `layers/pm_layer_grain.gd`) prêt pour des tampons CC0 à
charger plus tard (ex. OpenGameArt « 80 CC0 creature SFX », licence à vérifier fichier par fichier,
crédits dans `assets/CREDITS.md`). Les marionnettes réseau (sans cerveau) restent en humeur « calme ».
Coût et mémoire de la banque (4 variantes × ~8 catégories × 2-3 couches) à mesurer en phase 9.
Pas de chiffre « avant » de la phase 0 pour les répétitions (ancien code : ~80 % de `click`, même tampon).

### Phase 8 : score qualité et rejet des graines ratées (« le bon devient la norme »)
**Prompt agent**
```
Projet `horreur`, lire CLAUDE.md, .claude/rules/monsters.md, docs/monstres/PLAN.md §3, §4, §5.
Prérequis : phases 2 et 3 (6 conseillée).
Phase 8 : PMQuality note chaque monstre ; une graine ratée est relancée de façon déterministe.
- Critères (poids et seuils dans tuning/pm_quality_tuning.tres), calculés sans rendu :
  silhouette (maillage projeté de face et de profil sur une grille 64×64 en GDScript : aire,
  rapport à l'enveloppe convexe, lisibilité de la tête, pas de « pelote » de petits morceaux),
  proportions dans les plages de l'archétype, budget de détails, contraste yeux/peau/cavité,
  stabilité (2 s de marche simulée : glissement, portée, pénétration, via les mesures de la phase 6),
  taille dans les bornes du jeu (passe les portes ? sinon archétype réservé à l'extérieur).
- Relance : graine → sous-graine hash(graine, k), k = 0..max_essais (ressource) ; le premier qui
  passe le seuil est gardé, sinon le meilleur. Pur et déterministe : le réseau n'envoie toujours que
  la graine. Le coût total reste sur le fil de travail.
- Visionneuse : afficher le score et ses composantes.
- tools/pm_quality_report.gd : distribution des scores sur 500 graines, taux de rejet.
Tests : tests/test_pm_quality.gd : déterminisme de la relance (même graine → même sous-graine sur
deux passes), score dans [0,1], taux de rejet sur 200 graines dans une plage de la ressource,
monstres volontairement cassés (jambes hors portée, 0 tête lisible) rejetés.
Avant/après : planches de 20 graines ; acceptation : ≥ 18/20 ont « de la gueule » à l'œil (le dire
graine par graine). Commit `[skip ci]`, pull --rebase, push.
```

### Phase 9 : performance, 8 monstres, intégration jeu, documentation
**Prompt agent**
```
Projet `horreur`, lire CLAUDE.md, .claude/rules/monsters.md, docs/monstres/PLAN.md §4, §5,
game/*.gd. Prérequis : phases 1-8.
Phase 9 : tenir 8 monstres en coop et finir l'intégration.
- LOD : maillage réduit à distance (ou deuxième résolution du mailleur SDF), pièces fines
  masquées au loin, animation à cadence réduite au loin (30/15 Hz) et hors champ, voix limitées.
- Cache : spec/maillage par graine réutilisés (essaims, réapparitions).
- Coups : zones de coup cohérentes avec la nouvelle silhouette (MonsterHit inchangé, apply_hit
  inchangé ; ajuster seulement la collision au corps réel).
- Mesures headless : tests/test_pm_perf.gd : 8 monstres animés, temps CPU d'animation par image
  (cible dans ressource, ex. < 2 ms au total), construction hors fil principal (main_thread_ms <
  cible), triangles totaux < budget.
- Mettre à jour .claude/rules/monsters.md (chaîne, points d'extension : archétype, pièce, matière,
  couche de voix, réglages) et monsters/procedural/PLAN.md ; supprimer le code mort (anciens tubes
  si remplacés, if skin_type).
Tests : test_pm_perf, test_procedural_spawner, test_survival_weapons, test_procedural_monster_*,
test_code_size, un par un. Commit puis release normale (sans [skip ci]) si l'utilisateur le veut.
```

---

## 7. Récapitulatif des critères mesurables

| Défaut cité | Mesure | Avant (phase 0) | Cible |
|---|---|---|---|
| Flashs | sauts de luminance / Δ émission par image | à mesurer | 0 saut ; Δ < seuil |
| Animation | glissement d'appui, portée dépassée | à mesurer | < 1 cm ; 0 |
| Formes | jonctions visibles, cônes de bout (planches) | toutes graines | 0 |
| Matériaux | matières reconnues sans légende | à juger | toutes |
| Bruits | vocalises identiques consécutives / 60 s | à mesurer (≈ 80 % de `click`) | 0 |
| Concepts rares | monstres « qui ont de la gueule » sur 20 graines | à juger | ≥ 18/20 |
| Perf | 8 monstres : CPU anim, construction hors fil principal | à mesurer | ressource |
