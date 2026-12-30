# Catalogue des monstres

Vue unique des monstres, de leurs briques procédurales et des règles d'apparition, lue dans les
`.tres` et le code. Objets, effets et interactions : [`CATALOGUE.md`](CATALOGUE.md). Détail des
archétypes : `docs/monstres/ARCHETYPES.md` ; du Grand Maigre : `monsters/grand_maigre/SPEC.md`.

## Mode d'emploi

Ce fichier sert aussi à **demander des changements**. Éditez-le directement :

| Pour… | Faites… | Statut à mettre |
|---|---|---|
| ajouter quelque chose | ajoutez une ligne dans la bonne section, décrivez ce que vous voulez | `🆕 à faire` |
| changer une valeur ou un comportement | modifiez la valeur dans la ligne | `✏️ à changer` |
| supprimer quelque chose | laissez la ligne telle quelle | `❌ à retirer` |

Puis dites à Claude : **« applique le catalogue »**. Claude lit le diff git de ce fichier,
implémente chaque ligne marquée, remet le statut à `✅ en jeu` et commite.

`✅ en jeu` = existe dans le code. Le test `tests/test_catalogue.gd` vérifie que chaque monstre,
archétype, matériau et partie enregistré apparaît ici (une ligne `🆕 à faire` peut ne pas exister).

À savoir : aujourd'hui **aucun monstre n'enlève de PV**. Une saisie du Grand Maigre fige le joueur
puis rend la vue après 2,5 s ; l'attaque d'un monstre procédural est une animation. Les armes
étourdissent et font fuir les deux familles ; elles ne tuent pas (`monsters_killable` faux).

---

## 1. Monstres classiques

Registre : `MonsterRegistry.DEFS` (`monsters/monster_registry.gd`), posés à la génération du monde
sur le navmesh, placement fixé par la graine.

| `id` | Nom affiché | Comportement, perception, vitesse, dégâts | Fichier source | Statut |
|---|---|---|---|---|
| `grand_maigre` | Le Grand Maigre | **Apparition** : 1 exemplaire, à 20 m au moins des joueurs, 10 m entre eux, tous biomes. **Comportement** : rôde (rayon 22 m, s'arrête écouter 2–5 s, 5 %/s d'arrêt au hasard) → enquête sur un bruit → traque à 13 m (observe 6–14 s, ×2 plus vite si la lampe le fixe) → charge si le joueur approche à 6,5 m, sprinte ou si la tension est au max → saisit à 1,9 m → s'éloigne 12 s. Fouille 22 s (4 points, rayon 9 m) s'il perd le joueur (3,5 s sans le voir). **Perception** : vue 20 m (32 m lampe allumée), cône 150°, sent à 2,2 m ; ouïe sprint 22 m, marche 11 m, accroupi 3 m, murs ×0,45. **Vitesses** : rôder 1,4, enquêter 2,2, traquer 1,8, fouiller 2,6, charge 7,2, retraite 3,5 m/s. **Dégâts** : aucun PV ; saisie = écran noir, joueur figé, vue rendue après 2,5 s. Fait vaciller la lampe de 14 m à 3 m. | `monsters/grand_maigre/grand_maigre.tres` (+ `monsters/_base/monster.gd`) | ✅ en jeu |

---

## 2. Archétypes procéduraux

Registre : `PMArchetypeRegistry.LIST` (`monsters/procedural/archetypes/`). La graine tire un
archétype au poids (total 7,7), puis les gènes dans ses plages. Vitesse de marche =
0,5 + 1,9 × gène `speed` (m/s, × √taille) ; ×1,4 pour attaquer. Démarches : marche, traîne,
sautille, rampe, se tord, titube, galop.

| `id` | Nom affiché | Silhouette · rareté · matériaux · parties · voix · démarche · vitesse | Fichier source | Statut |
|---|---|---|---|---|
| `grand_maigre` | Le Grand Maigre penché | Bipède très grand, très maigre, voûté, bras longs, petite tête. Poids 1,2 (≈16 %). Matériaux `pale`, `ash`, `bark`. Signature doigts interminables (`long_fingers`) ; secondaires haillons, cornes. Voix `grand_maigre`. Démarche : marche, titube, traîne (pas amples, immobilités). Vitesse 0,7–1,4 m/s. | `grand_maigre.tres` | ✅ en jeu |
| `ecorche` | L'Écorché | Quadrupède bas, gueule démesurée. Poids 1,2 (≈16 %). Matériau `raw`. Signature mâchoire et dents (`jaw_teeth`) ; secondaires épines, queue. Voix `ecorche`. Démarche : marche accroupie, galop, bond. Vitesse 1,45–2,3 m/s. | `ecorche.tres` | ✅ en jeu |
| `mere_araignee` | La Mère-araignée | Arachnide : corps gonflé sur huit pattes, bras repliés devant. Poids 1,0 (≈13 %). Matériaux `pale`, `mold`, `ash`. Signature grappe d'yeux (`eyes`) ; secondaires excroissances, épines, bouches sur le corps. Voix `mere_araignee`. Démarche : marche d'araignée, arrêts nets. Vitesse 1,1–2,0 m/s. | `mere_araignee.tres` | ✅ en jeu |
| `noye` | Le Noyé | Bipède ou rampant obèse, gonflé d'eau. Poids 1,0 (≈13 %). Matériau `drowned`. Signature cloques (`growths`) ; secondaires haillons, tentacules ; combo « Remonté du fond ». Voix `noye`. Démarche : titube, traîne, balancement lourd. Vitesse 0,5–1,2 m/s. | `noye.tres` | ✅ en jeu |
| `rampant` | Le Rampant désarticulé | Rampant à bras, très asymétrique, genoux à l'envers, jambes traînées. Poids 1,0 (≈13 %). Matériaux `pale`, `wax`, `ash`, `raw`. Signature membre en trop (`extra_limb`) ; secondaires haillons, épines, seconde tête. Voix `rampant`. Démarche : rampe, traîne, se tord, tics. Vitesse 1,1–2,0 m/s. | `rampant.tres` | ✅ en jeu |
| `grappe` | La Grappe de chair | Colonie de petits corps soudés, sans tête. Poids 0,7 (≈9 %, le plus rare). Matériaux `raw`, `mold`. Signature boursouflures (`growths`) ; secondaires tentacules, yeux. Voix `grappe`. Démarche : sautille, roule. Vitesse 0,7–1,6 m/s. | `grappe.tres` | ✅ en jeu |
| `ver_gueule` | Le Ver-gueule | Serpent aveugle, tête fendue en quatre. Poids 0,8 (≈10 %). Matériaux `raw`, `mold`, `pale`. Signature gueule et dents (`jaw_teeth`) ; secondaires épines, excroissances, seconde tête ; combo « Renifleur aveugle ». Voix `ver_gueule`. Démarche : se tord, rampe, détente brusque. Vitesse 1,1–2,0 m/s. | `ver_gueule.tres` | ✅ en jeu |
| `pantin_cire` | Le Pantin de cire | Bipède taille humaine, tête lisse, yeux noirs, genoux à l'envers. Poids 0,8 (≈10 %). Matériaux `wax`, `plastic`. Signature articulations de poupée (`ball_joints`) ; secondaire haillons ; combo « Pantin » (image par image, seul à saccades). Voix `pantin_cire`. Démarche : titube par à-coups, longues immobilités. Vitesse 0,9–1,6 m/s. | `pantin_cire.tres` | ✅ en jeu |

---

## 3. Briques procédurales

### Matériaux (`PMSkinRegistry.LIST`, `monsters/procedural/materials/`)

| `id` | Nom affiché | Rendu | Fichier source | Statut |
|---|---|---|---|---|
| `pale` | peau pâle | Rugosité 0,55, légèrement humide (0,25), translucidité rougeâtre 0,25. | `pale.tres` | ✅ en jeu |
| `raw` | chair à vif | Rugosité 0,45, humide 0,5, sang 0,8, translucidité 0,45. | `raw.tres` | ✅ en jeu |
| `bark` | écorce | Très rugueuse 0,95, sèche, pas de translucidité. | `bark.tres` | ✅ en jeu |
| `mold` | moisissure | Rugosité 0,75, humide 0,3, taches et pores. | `mold.tres` | ✅ en jeu |
| `plastic` | plastique | Lisse (0,3), presque sans relief, brillant. | `plastic.tres` | ✅ en jeu |
| `wax` | cire | Rugosité 0,45, translucidité orangée 0,4. | `wax.tres` | ✅ en jeu |
| `ash` | cendre | Rugosité 1, sèche, désaturée (0,4). | `ash.tres` | ✅ en jeu |
| `drowned` | noyé | Rugosité 0,4, très humide 0,7, translucidité bleutée 0,4. | `drowned.tres` | ✅ en jeu |

### Parties (`PMPartRegistry.LIST`, `monsters/procedural/parts/`)

| `id` | Nom affiché | Quand et à quoi ça ressemble | Fichier source | Statut |
|---|---|---|---|---|
| `jaw_teeth` | Mâchoire et dents | Toujours sur une tête ; en signature : dents plus longues, seconde rangée, gencives. | `pm_part_jaw_teeth.gd` | ✅ en jeu |
| `hand` | Main | Au bout des bras, 3–5 doigts griffus ; en `long_fingers` : doigts interminables. | `pm_part_hand.gd` | ✅ en jeu |
| `foot` | Pied | Au bout des membres porteurs : griffe d'araignée, sabot fendu ou orteils griffus. | `pm_part_foot.gd` | ✅ en jeu |
| `horns` | Cornes | Détail `horns` : cornes annelées en spirale. | `pm_part_horns.gd` | ✅ en jeu |
| `spines` | Épines | Détail `spikes` (exclusif avec `plates`) : épines courbes sur le dos. | `pm_part_spines.gd` | ✅ en jeu |
| `plates` | Plaques dorsales | Détail `spikes` (exclusif avec `spines`) : lames en losange sur le dos. | `pm_part_plates.gd` | ✅ en jeu |
| `eye_stalk` | Yeux sur tiges | Quand les yeux sont placés sur tiges : tige annelée en S. | `pm_part_eye_stalk.gd` | ✅ en jeu |
| `rags` | Haillons | Détail `rags` : bandes de tissu déchiré au bassin et aux bras. | `pm_part_rags.gd` | ✅ en jeu |
| `ball_joints` | Articulations de poupée | Détail `ball_joints` : boules lisses aux articulations, joint de moulage. | `pm_part_ball_joints.gd` | ✅ en jeu |

### Profils de voix (`PMVoiceProfiles.BY_ARCHETYPE`, `monsters/procedural/audio/profiles/`)

| `id` | Nom affiché | Voix | Fichier source | Statut |
|---|---|---|---|---|
| `default` | Par défaut | Réglages neutres (monstre sans archétype). | `default.tres` | ✅ en jeu |
| `grand_maigre` | Grand Maigre | Grave (×0,8), lente (×0,7), râles surtout. Couches voix, souffle, grain. | `grand_maigre.tres` | ✅ en jeu |
| `ecorche` | Écorché | ×0,9, rapide (×1,3), grognements et cris. Couches voix, souffle, attaques, gargouillis. | `ecorche.tres` | ✅ en jeu |
| `mere_araignee` | Mère-araignée | Aiguë (×1,4), rapide (×1,5), cliquetis et crépitements. Couches clics, attaques, souffle, grain. | `mere_araignee.tres` | ✅ en jeu |
| `noye` | Noyé | Très grave (×0,7), lente, râles mouillés. Couches voix, gargouillis, souffle. | `noye.tres` | ✅ en jeu |
| `rampant` | Rampant | ×1,1, très chaotique (0,6–1), clics et râles. Couches voix, clics, attaques, grain. | `rampant.tres` | ✅ en jeu |
| `grappe` | Grappe | ×1, chœur chaotique, grognements et râles. Couches voix, gargouillis, souffle, grain. | `grappe.tres` | ✅ en jeu |
| `ver_gueule` | Ver-gueule | Le plus grave (×0,5, sub 0,7), rugissements. Couches voix, souffle, gargouillis, attaques. | `ver_gueule.tres` | ✅ en jeu |
| `pantin_cire` | Pantin de cire | La plus aiguë (×1,7), rires et chuchotements, clics. Couches voix, clics, grain. | `pantin_cire.tres` | ✅ en jeu |

---

## 4. Règles du directeur et des apparitions

### Apparitions des monstres procéduraux (`monsters/procedural/game/pm_spawner.gd`, réglages `survival/survival_tuning.gd`)

**Coupées pour l'instant** (`proc_monsters_enabled = false` dans `survival/survival_tuning.gd`) : ni apparitions
ambiantes, ni événements `rodeur_isole` et `vague`. Seul le Grand Maigre rôde.

| `id` | Nom affiché | Règle | Fichier source | Statut |
|---|---|---|---|---|
| `max_alive` | Plafond | 8 monstres procéduraux vivants au plus ; au-delà, retrait de celui qui est hors de vue de tous (55°, 70 m) et le plus loin. | `pm_spawner.gd` | ✅ en jeu |
| `spawn_distance` | Distance d'apparition | À 40 m d'un joueur tiré au hasard (apparitions ambiantes). | `pm_spawner.gd` | ✅ en jeu |
| `ambient_spawn_seconds` | Fréquence ambiante | 1 apparition toutes les 30 s le jour 1, ×0,88 par jour, 12 s au plus vite ; aucune quand le soleil est levé. | `survival_tuning.gd` | ✅ en jeu |
| `director_budget_per_min` | Budget du directeur | +1 point/min, +0,6/min par jour après le premier, plafond 12 ; réévalué toutes les 2 s ; rien pendant les 60 premières secondes. | `survival_tuning.gd` | ✅ en jeu |

### Événements du directeur (registre `EVENTS`, `survival/director/defs/`)

| `id` | Nom affiché | Règle | Fichier source | Statut |
|---|---|---|---|---|
| `rodeur_isole` | Rôdeur des maisons isolées | Dès le jour 2, la nuit ; vise un joueur seul dans une maison, coéquipier le plus proche à plus de 30 m (jamais en partie solo) ; fait apparaître à 15 m un monstre agressif et curieux (agressivité ≥ 0,6, curiosité ≥ 0,6, timidité ≤ 0,35). Coût 3, poids 3 (+0,5/jour), recharge 150 s, 3 par nuit max. | `rodeur_isole.tres` | ✅ en jeu |
| `orage` | Orage | Dès le jour 2 ; lance l'orage (transition 25 s, dure 200 s) s'il n'y en a pas déjà un. Coût 2, poids 1 (+0,3/jour), recharge 420 s, 1 par nuit max. | `orage.tres` | ✅ en jeu |
| `bruit_porte` | Ça frappe à la porte | Le **jour** seulement ; vise un joueur dans un abri sûr ; 4 coups à la porte (toutes les 0,55 s). Coût 1, poids 2 (+0,4/jour), recharge 90 s, 3 max. | `bruit_porte.tres` | ✅ en jeu |
| `vague` | Vague | Dès le jour 4 ; fait apparaître 3 monstres à 35 m du groupe ; 2,5× plus probable pendant l'orage. Coût 6, poids 1 (+0,6/jour), recharge 300 s, 2 par nuit max. | `vague.tres` | ✅ en jeu |
