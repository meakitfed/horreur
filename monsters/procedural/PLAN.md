# Monstres procéduraux — plan

But : une graine (int) → un monstre complet, toujours le même sur toutes les machines, avec un
nombre énorme de combinaisons (corps, matière, démarche, voix, caractère) et des combos « émergents ».
Module **séparé** : rien du jeu n'en dépend encore. Intégration future : un `Monster` du jeu
pourra porter un `ProcMonster` comme modèle animé + voix (voir « Intégration » en bas).

## Chaîne de données (pures, déterministes)
```
seed ─► PMArchetypeRegistry.pick ─► PMGenome (≈60 gènes 0..1 tirés dans les plages de l'archétype)
      ─► PMPhenotype (valeurs utiles + cohérence + budget de détails + traits + combos + nom + rareté) ─► PMBodySpec (os, membres, têtes, primitives) ─► maillage
```
- **Archétypes** (phase 2, `archetypes/`, détail dans `docs/monstres/ARCHETYPES.md`) : 8 idées dirigées ;
  plans, matières, démarches permis + plages de gènes ; budget de détails `PMDetails` (1 signature +
  ≤ 2 secondaires) ; rareté `PMRarity`. Ajouter un archétype : `archetypes/<id>.tres` + 1 ligne dans le registre.
- Tout l'aléatoire vient de `RandomNumberGenerator` seedé (`PMGenome.from_seed`, mutations seedées).
- Les gènes sont des flottants 0..1 : mutation/croisement génériques ; c'est le phénotype qui les
  traduit (choix pondérés, plages, queues rares). Ajouter un gène = 1 ligne dans `PMGeneTable`.

## Génome (familles et gènes)
- **Forme** : plan de corps, échelle, maigreur↔obésité, longueur/segments de colonne, voûte, asymétrie, queue.
- **Membres** : longueur/épaisseur des jambes, genoux inversés, paires de bras, longueur des bras,
  membre en trop, membre manquant, griffes.
- **Tête** : nombre de têtes (0 à 3), cou, taille et forme du crâne, mâchoire, nombre/taille/placement
  des yeux (normal, grappe, dispersés, pédoncules, sur le corps), teinte et lueur, bouches sur le corps,
  cornes, épines, excroissances, tentacules.
- **Peau** : matière (pâle, chair à vif, écorce, moisissure, plastique, cire, cendre, noyé), teinte,
  veines, taches, humidité, translucidité, sang, lambeaux de vêtements.
- **Mouvement** : vitesse, saccades, démarche (marche, traîne, sautille, glisse, rampe, se tord,
  titube, galope), tremblement, tics, idle favori, balancement.
- **Voix** : hauteur, raucité, voyelle (formants), rythme du souffle, cliquetis, chuchotement, chaos.
- **Esprit** : curiosité, agressivité, timidité, réaction à la lumière (indifférent, fuit, se fige,
  attiré, enragé, se cache), sociabilité, attrait du bruit, mimétisme, territorialité.

## Plans de corps (10)
bipède, quadrupède, hexapode, arachnide (8 pattes), rampant à bras (traîne son bassin), serpent,
mille-pattes, flottant (membres pendants), colonie (amas de petits corps sautillants), tripode.
Chaque plan fixe la colonne (verticale, horizontale, au sol, suspendue), les membres porteurs et la
hauteur des hanches **déduite de la portée des jambes** (pieds au sol par construction).

## Construction visuelle
- `PMBodyPlanner` (+ `limbs`, `heads`, `extras`) : squelette au repos (os racine, tête/queue) et
  primitives : tubes lissés (Catmull-Rom, transport parallèle) le long des chaînes d'os, ellipsoïdes.
- `PMMeshBuilder` : un seul `ArrayMesh` skinné par monstre (2 surfaces : peau, yeux), construit en
  tableaux bruts (pas de SurfaceTool) pour la vitesse. Position de repos dans UV/UV2 → motifs stables.
  Bascule `tuning/pm_mesh_tuning.tres` (`PMMeshTuning.builder`) : **corps soudé** (défaut) ou repli
  historique (pile de primitives). Corps soudé : `PMSdfField` (cônes-capsules, ellipsoïdes, union et
  soustraction douces) → `PMSurfaceNets` (bande étroite, blocs triés par AABB) → `PMSdfSkin` (poids
  4 os, teinte, masque, occlusion `COLOR.a`, humidité `CUSTOM0.x`) ; orchestré par `PMSdfMesher`.
  Primitives trop fines (griffes, dents, lambeaux) maillées à part. Détail : `docs/monstres/PLAN.md` phase 3.
- Pièces de détail (phase 4) : `parts/pm_part_<nom>.gd` (`extends PMPart`) + 1 ligne dans
  `PMPartRegistry.LIST` (dents, mains, pieds/sabots, cornes annelées, épines, plaques, pédoncules,
  haillons, articulations de poupée) ; rigides, maillées à part ; réglages `tuning/pm_part_tuning.tres`.
  Sculpt du corps soudé `body/pm_sculpt.gd` (orbites, arcades, côtes, colonne, plis, plaies, bruit) :
  intensités `PMArchetype.sculpt`, réglages `tuning/pm_sculpt_tuning.tres`.
- Matières (phase 5) : `materials/<id>.tres` (`PMSkinPreset`, registre `PMSkinRegistry`, ids de
  `PMArchetype.SKIN_IDS`) ; `pm_skin.gdshader` combine des couches génériques pondérées par la matière
  (rampe d'albédo, relief procédural bosses/cellules/pores/sillons/craquelures/plaques/coulures appliqué
  à la normale, cavité `COLOR.a`, humidité locale `CUSTOM0.x` + cavités, SSS peau, kératine/tissu par
  le masque `UV2.y`) ; bruits partagés `body/pm_noise.gdshaderinc`. Texture de hauteur CC0 facultative
  (`detail_texture`, triplanaire). Yeux : `pm_eyes.gdshader` (iris, pupille ronde/fendue qui se
  contracte sous la lampe, cornée) réglé par `tuning/pm_eye_tuning.tres`. Canaux : `docs/monstres/PLAN.md`.
- Lumière sans flash (`tuning/pm_light_tuning.tres`, `PMLightTuning`) : yeux = reflet tapetum
  (`pm_eyes.gdshader` + `PMEyeGlow`, ressort amorti et vitesse bornée, sous le seuil du bloom) ;
  exposition à la lampe à bord doux (`behavior/pm_light_exposure.gd`, partagé jeu / visionneuse) ;
  peau : rugosité plancher + AA spéculaire, liseré par matière, émission plafonnée et pulsée lentement.

## Animation procédurale (`PMAnimator` + modules)
- Tous les os sont racines : chaque image, on calcule une transformation « repos → posé » par os.
- Colonne : hauteur et pente tirées des appuis réels (sol non plat), rebond aux posés de pieds,
  bassin abaissé si une jambe dépasse 95 % de sa portée, une seule couche de vie au repos
  (respiration + micro-mouvements), onde latérale (serpent).
- Marche (`PMGait`) pilotée par phase : cycle global à cadence = vitesse / foulée, phase de chaque
  membre selon le motif (alterné / trot en paires diagonales, onde, galop, saut) ; pas de secours
  planifié si un appui est trop loin (pas de téléportation) ; vitesse du corps bornée par
  `PMGait.max_speed()` et accélération lissée (`ProcMonster`). Cible raccourcie avant l'IK deux os,
  pied incliné selon la normale du sol. Démarches : sautille, traîne (une jambe glisse), titube.
- Ressorts amortis critiques (`PMSpring`, banque `animator.springs`) : regard, mâchoire, queue,
  tentacules suivent leur cible avec retard au lieu de bruits sinusoïdaux.
- Cou/têtes : rotation de visée répartie sur le cou, bornée ; tête penchée ; têtes multiples qui se
  disputent ; tics bruts seulement chez le pantin (sinon coups d'œil lissés).
- Bras : balancier calé sur le cycle de pas, gestes d'attaque, se gratter, compter ses doigts.
- Queue, tentacules, jambes traînées : chaînes FK, collées au-dessus du sol.
- Pantin (combo `puppet` / archétype `stop_motion`) : haut du corps figé N fois par seconde, pieds
  toujours plantés. Réglages : `tuning/pm_gait_tuning.tres` (+ `PMArchetype.gait_tuning`).

## Sons (`audio/`, synthèse hors fil principal, 22 050 Hz)
`PMVoiceBank` : N variantes par catégorie (grognement, cri, râle, cliquetis, souffle, pas, chuchotement,
rire, stridulation, glissement ; recettes dans `PMVoiceRecipes`), chacune faite de 2-3 couches
(`PMVoiceLayer`, registre `PMVoiceRegistry`) combinées au moment de jouer par `PMAudio`.
`PMVoiceDirector` choisit la catégorie selon l'humeur (`PMVoiceMood`, depuis l'état du cerveau) et la
variante dans un sac mélangé. Profil de voix par archétype : `PMVoiceProfiles` (`audio/profiles/<id>.tres`).
Réglages : `tuning/pm_audio_tuning.tres`. Extension : couche = `audio/layers/pm_layer_<nom>.gd` + 1 ligne
dans `PMVoiceRegistry` ; profil = `audio/profiles/<id>.tres` + 1 ligne dans `PMVoiceProfiles.BY_ARCHETYPE`.

## Comportements (`PMBrain`, `PMSocial`)
États : idle, balade, approche, fuite, observe, attaque, figé, papillon (tourne autour de la lampe),
social. Le joueur (caméra), la lampe et le bruit (bouton) sont des stimuli.
Relations entre deux monstres (déterministes, selon les deux phénotypes) : s'ignorent, suit, meute,
se battent, fuit, imite, porte l'autre sur son dos, danse, chasse le petit, colosse peureux.

## Combos émergents (`PMCombos`, 1 entrée = 1 combo)
Prédicat sur le phénotype → effets (dictionnaire lu par l'animateur, la voix, le cerveau) + titre.
Ex. Argus photophobe (beaucoup d'yeux + lumière = panique), Essaim (petit + sociable → vient en
nuée), Colosse (jambes immenses + lent → pas qui font trembler la caméra), Hydre querelleuse
(têtes + agressif), Chorale (têtes + voix), Pantin (saccades + genoux inversés → image par image),
Statue (se fige à la lumière, bondit dans le noir), Papillon de nuit, Plafonnier (araignée qui marche
au plafond), Ventriloque (bouches sur le corps qui parlent), Rieur, Bancal (membre manquant →
boite), Cou-girafe curieux, Cire fondante, Lanterne (translucide + yeux lumineux)...

## Mutations et rareté
- `PMMutation.mutate` : bruit gaussien sur quelques gènes + rares macro-mutations (gène retiré au sort).
- `PMMutation.crossover` : croisement par familles entières (le corps de l'un, la voix de l'autre...).
- Rareté = points d'aberration (plan exotique, têtes, yeux, membres, combos) :
  Commun → Peu commun → Rare → Aberrant → Abomination.
- Cohérence : hanches à hauteur de jambes, bornes de taille, pas d'yeux sans tête → yeux sur le
  corps, aveugle → attiré par le bruit, obèse sur pattes fines → pattes épaissies...

## Visionneuse (`viewer/monster_viewer.tscn`, F6)
Box sombre éclairée par des ampoules vacillantes, caméra orbitale (clic droit/gauche + molette),
lampe torche (F), Suivant/Précédent (flèches, Espace), champ graine, Muter (M), Croiser (C),
Groupe de 3 (G), Bruit (B), Attaque (A), panneau nom/rareté/traits/combos/gènes.

## Intégration future (non faite)
`PMFactory.create(seed)` donne un `ProcMonster` autonome. Pour le jeu : seed tirée par
`ctx.seed_for("monster")`, le `Monster` du jeu pilote `ProcMonster.set_motion()` / `look_at_point()` /
`play_action()` à la place de son rig ; la perception reste celle de `_base/`.
