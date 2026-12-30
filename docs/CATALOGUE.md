# Catalogue du contenu jouable

Vue unique de tout ce qui existe dans la partie (objets, effets, maladies, interactions, armes,
butin) et de ses effets chiffrés, lus dans les `.tres` et le code. Les monstres sont dans
[`CATALOGUE_MONSTRES.md`](CATALOGUE_MONSTRES.md).

## Mode d'emploi

Ce fichier sert aussi à **demander des changements**. Éditez-le directement :

| Pour… | Faites… | Statut à mettre |
|---|---|---|
| ajouter quelque chose | ajoutez une ligne dans la bonne section, décrivez ce que vous voulez | `🆕 à faire` |
| changer une valeur ou un effet | modifiez la valeur dans la ligne | `✏️ à changer` |
| supprimer quelque chose | laissez la ligne telle quelle | `❌ à retirer` |

Puis dites à Claude : **« applique le catalogue »**. Claude lit le diff git de ce fichier,
implémente chaque ligne marquée, remet le statut à `✅ en jeu` et commite.

`✅ en jeu` = existe dans le code. Le test `tests/test_catalogue.gd` vérifie que chaque objet, effet
et maladie enregistré apparaît ici (une ligne `🆕 à faire` n'a pas besoin d'exister dans le code).

Rappels : vitesse, faim, etc. sont des multiplicateurs (`×0,8` = 20 % de moins) ; « +0,3 » sur un
effet de vue ou d'ouïe = intensité ajoutée (0 à 1). Durées en secondes (s). Les dégâts d'armes ne
comptent pas tant que `monsters_killable` est faux (réglage actuel).

---

## 1. Objets

Fichiers sous `survival/items/defs/`. Registre : `ITEMS` de `survival/survival_registry.gd`.

| `id` | Nom affiché | Effet concret | Fichier source | Statut |
|---|---|---|---|---|
| `conserve` | Conserve | Nourriture : +25 satiété (sur 100), prise 1,5 s. Pile de 5. | `food/conserve.tres` | ✅ en jeu |
| `viande_crue` | Viande crue | Nourriture : +35 satiété. Crue : 50 % de risque `salmonelle`, 30 % de risque `vers` (sauf si cuite). Une fois cuite (« Cuire » au réchaud) : « Viande cuite », maladies retirées. Pile de 3. | `food/viande_crue.tres` | ✅ en jeu |
| `croquettes` | Croquettes | Nourriture pour chien : vaut 30 pour lui (repas) ; +8 satiété pour un joueur. Pile de 6. | `food/croquettes.tres` | ✅ en jeu |
| `rechaud` | Réchaud | Outil, source de chaleur : permet « Cuire » quand il est posé au sol. Vitesse ×1, carburant illimité. Pile de 1. | `tools/rechaud.tres` | ✅ en jeu |
| `planches` | Planches et clous | Barricade : pose sur la porte d'entrée (5 s, réglage par défaut), 1 planche consommée, rendue si on retire la barricade. Solidité 100 (non utilisée pour l'instant). Pile de 3. | `barricade/planches.tres` | ✅ en jeu |
| `vaccin_digestif` | Vaccin digestif | Immunité 1200 s (20 min) contre les maladies au tag `vaccin_digestif` (`salmonelle`, `vers`). Ne guérit pas une maladie en cours. Pile de 3. | `meds/vaccin_digestif.tres` | ✅ en jeu |
| `bandage` | Bandage | Soigne un chien à terre ou blessé (E sur lui, consommé). Sans effet sur un joueur. Pile de 2. | `meds/bandage.tres` | ✅ en jeu |
| `pilule_rouge` | Pilule rouge | +60 satiété. Effet « Rouge » 150 s (cumulable ×2, montée 8 s, descente 20 s) : endurance max ×1,6, récupération d'endurance ×1,8 ; vision dédoublée +0,55, vue qui ondule +0,2. Pile de 6. | `pills/pilule_rouge.tres` | ✅ en jeu |
| `pilule_bleue` | Pilule bleue | +60 satiété. Effet « Bleue » 150 s (×2, 8 s / 20 s) : supprime l'étouffement et le sifflement d'oreille (×0) ; teinte bleue +0,45, vue qui ondule +0,45. Pile de 6. | `pills/pilule_bleue.tres` | ✅ en jeu |
| `pilule_jaune` | Pilule jaune | +60 satiété. Effet « Jaune » 150 s (×2, 8 s / 20 s) : vitesse ×1,2, sprint ×1,15 ; vision tunnel +0,5, flou +0,35. Pile de 6. | `pills/pilule_jaune.tres` | ✅ en jeu |
| `barre_de_fer` | Barre de fer | Arme de corps à corps (voir section 4). | `weapons/barre_de_fer.tres` | ✅ en jeu |
| `couteau` | Couteau | Arme de corps à corps (voir section 4). | `weapons/couteau.tres` | ✅ en jeu |
| `bouteille` | Bouteille vide | Arme de lancer (voir section 4). | `weapons/bouteille.tres` | ✅ en jeu |
| `balle` | Balle | Jouet : clic gauche la lance (11 m/s, élévation 2,5), elle rebondit et roule, sans dégâts ni bruit ; se ramasse (E) au sol ou dans la gueule du chien. Pile de 1. | `toys/balle.tres` | ✅ en jeu |

Recette entre objets (registre `RECIPES`) :

| `id` | Nom affiché | Effet concret | Fichier source | Statut |
|---|---|---|---|---|
| `cuire` | Cuire | Réchaud (tag `heat_source`) posé au sol + objet cru (tag `raw_food`) en main : 8 s (÷ vitesse du réchaud) ; l'objet devient cuit et perd les maladies retirées par la cuisson. Pas faisable dans l'inventaire. | `survival/recipes/defs/cuire.tres` | ✅ en jeu |

---

## 2. Effets et maladies

### Effets (registre `EFFECTS`, `survival/effects/defs/`)

| `id` | Nom affiché | Effet concret | Fichier source | Statut |
|---|---|---|---|---|
| `ivresse` | Ivresse | 90 s, cumulable ×3 : vue qui ondule +0,3, vision dédoublée +0,2, vitesse ×0,9 (montée 4 s, descente 8 s). Aucune source dans le jeu actuellement. | `ivresse.tres` | ✅ en jeu |
| `epuisement` | Épuisement | Tant que la fatigue est au maximum (retiré sous 60 % de la fatigue max) : vision tunnel +0,35, assombrissement +0,15, vitesse ×0,8, sprint impossible, récupération d'endurance ×0,5. | `epuisement.tres` | ✅ en jeu |
| `acouphene` | Acouphène | 20 s : sifflement +0,8, sons étouffés +0,6, flou +0,1 (montée 0,3 s, descente 6 s). Aucune source dans le jeu actuellement. | `acouphene.tres` | ✅ en jeu |
| `ebloui` | Ébloui | Tant que le joueur est au soleil : teinte blanche +0,65, flou +0,5, vue qui ondule +0,15, vitesse ×0,85. | `ebloui.tres` | ✅ en jeu |

Les effets des pilules (`pilule_rouge`, `pilule_bleue`, `pilule_jaune`) sont décrits avec l'objet
(section 1) ; l'immunité du vaccin est créée par le code (`items/components/vaccine.gd`).

### Maladies (registre `DISEASES`, `survival/diseases/defs/`)

| `id` | Nom affiché | Effet concret | Fichier source | Statut |
|---|---|---|---|---|
| `salmonelle` | Salmonelle | Contagion 0,85, incubation 90 s. Stades : **Nausée** 60 s (vue qui ondule +0,15, vitesse ×0,9, faim ×1,5) → **Fièvre** 180 s (flou +0,35, endurance max ×0,6, −0,15 PV/s) → **Convalescence** 60 s (récupération d'endurance ×0,6). Retirée par la cuisson ; vaccin `vaccin_digestif` ; remède : tag `antibiotique`. | `salmonelle.tres` | ✅ en jeu |
| `vers` | Vers | Contagion 0,6, incubation 240 s. Stades : **Ventre creux** 300 s (faim ×2) → **Vers** 300 s (faim ×2,5, assombrissement +0,15, endurance max ×0,8). Retirée par la cuisson ; vaccin `vaccin_digestif` ; remède : tag `vermifuge`. | `vers.tres` | ✅ en jeu |

### Règles de survie (réglages, `survival/data/tuning.tres`)

| `id` | Nom affiché | Effet concret | Fichier source | Statut |
|---|---|---|---|---|
| `sun_dps_outside` | Soleil dehors | −5 PV/s en plein jour dehors (+ effet `ebloui`). | `tuning.tres` | ✅ en jeu |
| `sun_dps_roofed` | Soleil sous un toit | −1 PV/s sous un toit d'une maison qui n'est pas un abri sûr. | `tuning.tres` | ✅ en jeu |
| `hunger_per_min` | Faim | −4 satiété/min ; à 0 : −0,2 PV/s et fatigue ×2. | `tuning.tres` | ✅ en jeu |
| `fatigue_night_per_min` | Fatigue | +2/min la nuit, +6/min en sprintant ; repos −10/min à l'arrêt (vitesse < 0,3 m/s). | `tuning.tres` | ✅ en jeu |
| `sprint_stamina_per_s` | Endurance | Sprint −14/s ; récupération +10/s après 1 s ; sprint de nouveau possible à 30 %. | `tuning.tres` | ✅ en jeu |
| `days_to_survive` | Durée de partie | 7 jours à survivre ; nuit 600 s, jour 180 s, alerte d'aube 30 s avant. Pas de réanimation. | `tuning.tres` | ✅ en jeu |

---

## 3. Interactions

Touche E = interagir (invite affichée au centre de l'écran quand on vise).

| `id` | Invite affichée | Touche | Conditions | Résultat | Fichier source | Statut |
|---|---|---|---|---|---|---|
| `porte` | « Ouvrir la porte » / « Fermer la porte » | E | Viser une porte de maison. Bloquée si une barricade est posée. | Entrouvert, le battant s'ouvre en grand ; grand ouvert, il se ferme (grincement, loquet). | `procgen/house/features/openings/house_door.gd` | ✅ en jeu |
| `interrupteur` | « Allumer » / « Éteindre » | E | Viser un interrupteur de maison. | Allume ou éteint les lampes du circuit (clic). | `procgen/house/features/lighting/lighting_runtime.gd` | ✅ en jeu |
| `commande_mine` | « Abaisser le levier », « Fermer le sectionneur », « Démarrer le groupe électrogène »… | E | Viser la commande d'un circuit de mine (section 6). | Allume ou éteint les luminaires du circuit (salle et galeries câblées), pour tous les joueurs. | `procgen/underground/lights/mine_lights_runtime.gd` | ✅ en jeu |
| `ramasser` | « Ramasser <objet> » | E | Objet au sol à 3,5 m au plus, place dans l'inventaire (8 cases). | L'objet passe dans l'inventaire. | `survival/items/pickup.gd` | ✅ en jeu |
| `cuire` | « Cuire <objet> » | E | Réchaud posé au sol visé, objet cru et pas encore cuit en main. | 8 s, puis objet cuit (voir recette `cuire`). | `survival/recipes/survival_recipes.gd` | ✅ en jeu |
| `barricader` | « Barricader (n/3 critères) » | E | Planches en main, côté intérieur de la porte d'entrée, porte fermée, pas déjà barricadée, à 3 m au plus. | 5 s ; 1 planche consommée ; porte bloquée pour joueurs et monstres ; message « abri sûr » ou critères manquants. | `survival/shelter/front_door.gd` | ✅ en jeu |
| `retirer_barricade` | « Retirer la barricade » | E | Depuis l'intérieur, porte barricadée, place libre dans l'inventaire. | 2 s ; la planche revient dans l'inventaire. | `survival/shelter/front_door.gd` | ✅ en jeu |
| `utiliser` | (aucune invite) | Clic gauche | Objet consommable en main (nourriture, pilule, vaccin). | Prise en 1,5 s, interrompue si on change d'objet en main. | `survival/food/survival_food.gd` | ✅ en jeu |
| `attaquer` | (aucune invite) | Clic gauche | Arme en main. | Geste tout de suite, coup ou lancer (section 4) au contact de la main (`HandAction.contact`). | `survival/weapons/weapon_controller.gd` | ✅ en jeu |
| `lacher` | — | X | Objet en main (ou case choisie dans l'inventaire). | L'objet est posé à 0,7 m devant soi. | `survival/items/survival_items.gd` | ✅ en jeu |
| `chien_caresser` | « Caresser Rex · calme » | E (maintenir : continue) | Chien visé, à 3,5 m au plus. | Il l'accepte dès le palier `connu` (soin `pet`). Sinon il grogne, puis claque des dents si on insiste dans les 25 s : −6 PV (jamais sous 5 PV), la relation recule. | `companions/_base/care/companion_care.gd` | ✅ en jeu |
| `chien_ventre` | « Gratter le ventre de Rex » | E (maintenir) | Chien sur le dos, palier `connu`. | Soin `belly_rub`. | `companions/_base/care/companion_care.gd` | ✅ en jeu |
| `chien_nourrir` | « Donner Conserve à Rex » | E | Aliment en main (cru ou cuit), palier `connu`, pas repu. | 1 exemplaire consommé ; soin `feed`, ou `treat` pour une petite bouchée. | `companions/_base/care/companion_care.gd` | ✅ en jeu |
| `chien_poser` | « Poser Conserve devant Rex » | E | Aliment en main, chien encore méfiant. | 1 exemplaire posé au sol devant soi ; il vient le manger seul. | `companions/_base/care/companion_care.gd` | ✅ en jeu |
| `chien_nourrir_sol` | — | X | Aliment lâché à portée de son odorat (14 m). | Il vient le manger s'il l'ose ; le bénéfice va à celui qui l'a lâché. | `companions/_base/care/care_watch.gd` | ✅ en jeu |
| `chien_soigner` | « Soigner Rex » | E | Bandage en main ; chien à terre, ou blessé et palier `connu`. | 1 bandage consommé. À terre : il se relève et boite ; blessé : +45 santé, ne boite plus. Soin `heal`. | `companions/_base/care/companion_care.gd` | ✅ en jeu |
| `chien_balle` | « Prendre la balle » | E | Balle dans sa gueule, palier `connu`, place libre. | La balle revient dans l'inventaire ; soin `play`. | `companions/_base/care/companion_care.gd` | ✅ en jeu |
| `chien_calmer` | « Calmer Rex » | E (maintenir) | Chien apeuré (peur > 0,6) et palier `connu`, ou à terre sans bandage en main. | Soin `calm`. | `companions/_base/care/companion_care.gd` | ✅ en jeu |
| `chien_adieu` | « Dire adieu à Rex » | E | Chien mort. | Message d'adieu. | `companions/_base/care/companion_care.gd` | ✅ en jeu |
| `chien_accroupi` | — | Ctrl | Accroupi et immobile à moins de 4,5 m de lui. | Toutes les 6 s : soin `crouch_near`. | `companions/_base/care/care_watch.gd` | ✅ en jeu |
| `chien_frapper` | — | Clic gauche | Arme de mêlée ou objet lancé qui le touche (un monstre à portée est touché d'abord). | Dégâts de l'arme, soin `hit` : il fuit, la relation s'effondre. | `companions/_base/care/care_touch.gd` | ✅ en jeu |
| `lancer_balle` | (aucune invite) | Clic gauche | Balle en main. | Voir l'objet `balle`. | `companions/_base/care/toy_box.gd` | ✅ en jeu |
| `inventaire` | « Entrée : … · C : combiner / ranger · X : lâcher · Tab : fermer » | Tab | — | Ouvre l'inventaire : utiliser, combiner ou ranger (C), lâcher (X). | `survival/ui/inventory_screen.gd` | ✅ en jeu |
| `main` | — | 1 à 8, molette | — | Change l'objet en main (barre rapide). | `survival/ui/hotbar.gd` | ✅ en jeu |
| `lampe` | — | F | — | Allume ou éteint la lampe torche (attire la vue du Grand Maigre : 32 m au lieu de 20). | `player/player.gd` | ✅ en jeu |
| `saluer` | — | T | — | Geste de la main. | `player/player.gd` | ✅ en jeu |
| `vocal` | — | V (maintenir) | Partie en ligne. | Parle aux autres joueurs. | `net/voice/voice_capture.gd` | ✅ en jeu |
| `deplacements` | — | ZQSD/WASD, Espace, Ctrl, Maj | — | Marcher, sauter, s'accroupir (plus discret), sprinter (consomme l'endurance). | `player/player.gd` | ✅ en jeu |
| `camionnette` | (aucune invite) | — | Début de partie. | Les joueurs attendent dans la camionnette ; la radio grésille et diffuse le message de mission s'il existe ; descente automatique quand la radio a fini et que le monde est prêt. | `intro/van/van_intro.gd` | ✅ en jeu |
| `nouvelle_graine` | — | G | Hôte, après la camionnette. | Régénère tout le monde avec une autre des 50 graines livrées (outil de développement). | `main.gd` | ✅ en jeu |
| `meteo_debug` | — | F1 | — | Panneau de réglage de la météo (outil de développement). | `weather/hud/weather_hud.gd` | ✅ en jeu |
| `bac_a_sable` | Texte du bouton visé | E | Bac à sable (menu principal), seul. | Boutons et leviers : essayer objets, monstres, chien, états, atelier, ciel et événements (rempli depuis les registres). | `sandbox/sandbox_control.gd` | ✅ en jeu |
| `voix_texte` | — | — | Option « Voix vers texte » (modèle de 640 Mo téléchargé à la première activation), Steam connecté. | Écoute en permanence le joueur pendant la partie et transcrit sur son PC (essai, sans effet sur le jeu) ; texte affiché si « Afficher ce que je dis » est coché. | `net/voice/text/voice_text.gd` | ✅ en jeu |

Critères de maison sûre (affichés dans « Barricader (n/3 critères) », registre `CRITERIA`) :

| `id` | Nom affiché | Effet concret | Fichier source | Statut |
|---|---|---|---|---|
| `porte_entree` | Porte d'entrée | Échoue si la porte d'entrée est cassée ou absente. | `survival/shelter/defs/porte_entree.tres` | ✅ en jeu |
| `toit_intact` | Toit intact | Échoue si le toit a un trou (fuites tolérées, 0 trou). | `survival/shelter/defs/toit_intact.tres` | ✅ en jeu |
| `rdc_ferme` | Rez-de-chaussée fermé | Échoue s'il y a une ouverture béante au rez-de-chaussée (bas à moins de 1,2 m, fenêtres cassées comptées, 0 ouverture tolérée). | `survival/shelter/defs/rdc_ferme.tres` | ✅ en jeu |

---

## 4. Armes

Fichiers `survival/items/defs/weapons/`. Un coup étourdit la créature, la repousse, puis elle fuit ;
le bruit d'impact attire les monstres dans le rayon indiqué. Dégâts ignorés tant que
`monsters_killable` est faux.

| `id` | Nom affiché | Effet concret | Fichier source | Statut |
|---|---|---|---|---|
| `barre_de_fer` | Barre de fer | Corps à corps : portée 2,2 m, cône 30°, 1 coup / 1,1 s ; étourdit 2,5 s, fuite 3 s, recul 5 ; dégâts 35 ; bruit d'impact 14 m (raté : 4 m) ; casse après 80 coups. | `barre_de_fer.tres` | ✅ en jeu |
| `couteau` | Couteau | Corps à corps : portée 1,5 m, cône 25°, 1 coup / 0,5 s ; étourdit 0,8 s, fuite 6 s, recul 1 ; dégâts 20 ; bruit 3 m (raté : 0) ; casse après 30 coups. | `couteau.tres` | ✅ en jeu |
| `bouteille` | Bouteille vide | Lancer : vitesse 13 m/s, élévation 2,5 ; 1 lancer / 0,8 s ; étourdit 1,2 s, fuite 2 s, recul 2 ; dégâts 10 ; fracas entendu à 25 m (sert de leurre) ; la bouteille lancée quitte l'inventaire. Pile de 3. | `bouteille.tres` | ✅ en jeu |

---

## 5. Tables de butin

Registre `LOOT`, fichiers `survival/loot/defs/`. Chaque emplacement de meuble ou de sol a
« chance de remplissage » d'avoir un objet ; l'objet est tiré au poids. Butin fixé par la graine,
pas de réapparition.

| `id` | Nom affiché | Effet concret | Fichier source | Statut |
|---|---|---|---|---|
| `cuisine` | Cuisine | Cuisines seulement ; 70 % des emplacements remplis. Poids : `conserve` 3 (≈34 %, 1–3) · `viande_crue` 2 (≈23 %, 1–2) · `croquettes` 1,8 (≈21 %, 1–3) · `rechaud` 0,6 (≈7 %, 1) · `bouteille` 0,6 (≈7 %, 1–2) · `couteau` 0,4 (≈5 %, 1) · `pilule_rouge` 0,3 (≈3 %, 1–2). | `cuisine.tres` | ✅ en jeu |
| `sejour` | Séjour | Salons et chambres ; 35 % des emplacements remplis. Poids : `planches` 2 (≈25 %, 1–2) · `conserve` 1 (≈13 %, 1) · `bouteille` 0,6 (≈8 %, 1–2) · `balle` 0,7 (≈9 %, 1) · `vaccin_digestif` 0,5 (≈6 %, 1) · `pilule_rouge` 0,5 (≈6 %, 1–3) · `pilule_bleue` 0,5 (≈6 %, 1–3) · `pilule_jaune` 0,5 (≈6 %, 1–3) · `croquettes` 0,4 (≈5 %, 1–2) · `bandage` 0,35 (≈4 %, 1) · `rechaud` 0,3 (≈4 %, 1) · `barre_de_fer` 0,3 (≈4 %, 1) · `couteau` 0,3 (≈4 %, 1). | `sejour.tres` | ✅ en jeu |
| `autre` | Autres pièces | Toutes les pièces sans table propre ; 35 % des emplacements remplis. Poids : `planches` 2 (≈28 %, 1–2) · `conserve` 1 (≈14 %, 1) · `bouteille` 0,6 (≈8 %, 1–2) · `vaccin_digestif` 0,5 (≈7 %, 1) · `pilule_rouge` 0,5 (≈7 %, 1–3) · `pilule_bleue` 0,5 (≈7 %, 1–3) · `pilule_jaune` 0,5 (≈7 %, 1–3) · `croquettes` 0,4 (≈6 %, 1–2) · `bandage` 0,35 (≈5 %, 1) · `rechaud` 0,3 (≈4 %, 1) · `barre_de_fer` 0,3 (≈4 %, 1) · `couteau` 0,3 (≈4 %, 1). | `autre.tres` | ✅ en jeu |

---

## 6. Souterrains

Galeries de mine sous certains établissements et en pleine nature, avec des entrées en surface
(galeries à flanc de terrain, puits à échelle) et des caves de maisons reliées par une trappe et un escalier. Parois, voûtes et sols
en terre irrégulière (champ de distance bruité, `UndergroundField`), boisage là où la galerie est
boisée. Aucune règle de jeu propre : on s'y déplace comme ailleurs, sans lumière (la lampe compte),
et les monstres y naviguent. Registres `UndergroundModules.LIST` (`procgen/underground/modules/`) et
`UndergroundRoomTypes.LIST` (`procgen/underground/rooms/`), réglages
`procgen/underground/underground_tuning.tres`. Zones exposées dans `ctx.underground_zones`.
Détails : `docs/monde/SOUTERRAINS.md`.

| `id` | Nom affiché | Effet concret | Fichier source | Statut |
|---|---|---|---|---|
| `couloir` | Couloir droit | Galerie de 6 m : principale 3,1 à 3,7 m de large sous 2,75 à 3,05 m, secondaire 2,5 à 3 m, étroite 2,5 m sous 2,3 m ; parois de terre bosselées ; boisée 12 à 30 % selon le rang (cadres seulement sur les tronçons droits et les pentes) ; voie ferrée décentrée, wagonnet 12 % (obstacle). | `couloir.tres` | ✅ en jeu |
| `virage` | Virage | Galerie qui tourne d'un quart de tour, en arc. | `virage.tres` | ✅ en jeu |
| `croisement_t` | Croisement en T | Trois galeries se rejoignent dans un rond élargi. | `croisement_t.tres` | ✅ en jeu |
| `croisement` | Croisement | Quatre galeries se rejoignent dans un rond élargi. | `croisement.tres` | ✅ en jeu |
| `cul_de_sac` | Cul-de-sac | Fin de galerie arrondie ; caisses 40 % (obstacle). Près d'une fois sur deux devient un front de taille. | `cul_de_sac.tres` | ✅ en jeu |
| `salle` | Salle | Case d'une salle (voir archétypes ci-dessous). | `salle.tres` | ✅ en jeu |
| `pente` | Pente | Change de niveau : +1,5 m sur 6 m (14°), rails. Jusqu'à 2 niveaux sous le premier. | `pente.tres` | ✅ en jeu |
| `tranchee` | Bouche à ciel ouvert | ✏️ Une seule case plate à ciel ouvert devant la bouche d'une galerie en paroi, murs de terre qui suivent le terrain, sans cadre de bois. | `tranchee.tres` | ✅ en jeu |
| `escalier_cave` | Escalier de cave | Trappe dans le sol d'une cave (1,3 m de large, garde-corps), escalier de 34° cuvelé de planches jusqu'au réseau, cadre de planches à l'arrivée. 45 % des caves alignées sur un réseau. | `escalier_cave.tres` | ✅ en jeu |

Entrées depuis la surface (registre `UndergroundEntranceTypes.LIST`, `procgen/underground/entrances/`),
2 à 3 par réseau ; un réseau sans cave reliée a toujours au moins une galerie en paroi (les monstres
n'entrent qu'à pied). L'eau du monde n'est jamais dessinée au-dessus des galeries (masque).

| `id` | Nom affiché | Effet concret | Fichier source | Statut |
|---|---|---|---|---|
| `galerie_paroi` | 🆕 Galerie à flanc de terrain | Montée couverte puis bouche directement dans le talus : une case plate à ciel ouvert, parvis aplani au niveau du sol devant (déblai jusqu'à 1,6 m, plus si c'est la seule entrée, avec talus de terre au-dessus de la descente). Praticable par les monstres. | `entrances/galerie_paroi.tres` | ✅ en jeu |
| `puits_echelle` | 🆕 Puits à échelle | Puits carré de 1,7 m depuis un bout de galerie jusqu'au terrain (orifice net, margelle de terre de 0,3 m), échelle de bois contre la paroi : avancer monte, reculer descend, sortie poussée en haut. Pas de passage pour les monstres. | `entrances/puits_echelle.tres` | ✅ en jeu |

Salles (archétypes, au moins une par réseau en plus des fronts de taille) :

| `id` | Nom affiché | Effet concret | Fichier source | Statut |
|---|---|---|---|---|
| `chambre` | Chambre d'extraction | 2x2 à 3x3 cases, voûte à 3,6 m, piliers de roche laissés entre les cases, 1 à 3 sorties ; wagonnet 25 %, caisses 15 % par case. | `rooms/chambre.tres` | ✅ en jeu |
| `depot` | Ancien dépôt | 1x2 à 2x2 cases, 2,9 m, boisé, 0 ou 1 autre sortie ; caisses 85 %, wagonnet 20 % par case. | `rooms/depot.tres` | ✅ en jeu |
| `effondree` | Salle effondrée | 2x2 à 2x3 cases, voûte haute (3,9 m) et très irrégulière, tas d'éboulis au sol (jusqu'à 0,9 m), 1 ou 2 sorties. | `rooms/effondree.tres` | ✅ en jeu |
| `front` | Front de taille | Bout de galerie élargi en salle d'une case (2,7 m), petits éboulis ; caisses 35 %, wagonnet 30 %. | `rooms/front.tres` | ✅ en jeu |

Éclairage allumable (registre `MineLightRegistry`, `procgen/underground/lights/`, réglages
`mine_light_tuning.tres`) : dans certaines zones (salle 60 %, croisement 25 %, galerie 12 %,
cul-de-sac 20 % ; au moins une salle par réseau), un circuit de luminaires éteints, parfois câblé
sur 1 ou 2 zones voisines, et sa commande près du passage par où l'on arrive. E sur la commande :
allume ou éteint tout le circuit (synchronisé en ligne). Comportements tirés parmi ceux des maisons
(démarrage lent, scintillement, bourdonnement, ampoule qui claque…, jamais « mort »).

| `id` | Nom affiché | Effet concret | Fichier source | Statut |
|---|---|---|---|---|
| `mine_caged_lamp` | Lampe grillagée | Pendue à la voûte (fil rallongé sous une voûte haute, bas à 2,6 m), 1 à 3 par salle (chambre, dépôt, front) ou croisement ; 7,5 m de portée. | `lights/fixtures/mine_caged_lamp.tres` | ✅ en jeu |
| `mine_industrial_lamp` | Suspension industrielle | Grande suspension des salles hautes (chambre, effondrée), 1 ou 2 ; 8 m. | `lights/fixtures/mine_industrial_lamp.tres` | ✅ en jeu |
| `mine_bare_bulb` | Ampoule de chantier | Ampoule en cage sur un fil, partout sauf tranchées et escaliers, 1 ou 2 par zone ; 6 m. | `lights/fixtures/mine_bare_bulb.tres` | ✅ en jeu |
| `mine_bulb_string` | Guirlande d'ampoules | Câble tendu sous la voûte d'une galerie (≥ 2 cases), ampoules tous les 2,4 m, une source sur deux, sans ombre ; 4,5 m. | `lights/fixtures/mine_bulb_string.tres` | ✅ en jeu |
| `mine_wall_lantern` | Lanterne de paroi | Lanterne pendue à un crochet planté dans la paroi, lumière orangée ; 5 m. | `lights/fixtures/mine_wall_lantern.tres` | ✅ en jeu |
| `lever_box` | Boîtier à levier | « Abaisser le levier » / « Relever le levier » : boîtier de fonte sur planche, contre la paroi. | `lights/switches/lever_box.tres` | ✅ en jeu |
| `knife_switch` | Sectionneur à couteau | « Fermer le sectionneur » / « Ouvrir le sectionneur » : couteaux de laiton sur plaque, contre la paroi. | `lights/switches/knife_switch.tres` | ✅ en jeu |
| `generator` | Groupe électrogène | « Démarrer / Couper le groupe électrogène » : au sol dans une salle (obstacle), ronronne, lumière qui monte lentement. | `lights/switches/generator.tres` | ✅ en jeu |

Ambiance (registres `UndergroundDecorTypes` et `UndergroundSoundTypes`, `procgen/underground/ambience/`) :
décor narratif d'une mine abandonnée, sans collision (sauf le wagonnet), posé au sol contre les
parois ou sur les parois, jamais sur un chemin de marche ; plus riche dans les salles et culs-de-sac.
Sous terre, brume couleur poussière (plus de bleu), fond des galeries avalé par le noir, poussière
en suspension visible dans le faisceau ; poches de poussière (salle effondrée, front, culs-de-sac).

| `id` | Nom affiché | Effet concret | Fichier source | Statut |
|---|---|---|---|---|
| `outils_abandonnes` | Outils lâchés | Masse, pelle, pied-de-biche, hachette, marteau, chignole, scie couchés au sol (chambre, front, culs-de-sac). Décor. | `ambience/underground_decor_types.gd` | ✅ en jeu |
| `outils_appuyes` | Outils appuyés | Pelle, balai, échelle appuyés contre la paroi (front, dépôt). Décor. | `ambience/underground_decor_types.gd` | ✅ en jeu |
| `lampes_tombees` | Lampes tombées | Lanternes et lampe à huile couchées, éteintes (surtout salle effondrée, culs-de-sac). Décor. | `ambience/underground_decor_types.gd` | ✅ en jeu |
| `lampe_posee` | Lampe posée | Lanterne éteinte debout au sol (dépôt, croisements). Décor. | `ambience/underground_decor_types.gd` | ✅ en jeu |
| `reste_equipe` | Restes d'une équipe | Bidons rouillés, burette, bouteilles, tabourets. Décor. | `ambience/underground_decor_types.gd` | ✅ en jeu |
| `masque_a_gaz` | Masque à gaz | Vieux masque à gaz au sol (salle effondrée, culs-de-sac). Décor. | `ambience/underground_decor_types.gd` | ✅ en jeu |
| `stock_depot` | Stock du dépôt | Tonneau, étagères métalliques, table, cartons, tapette à souris (dépôt). Décor. | `ambience/underground_decor_types.gd` | ✅ en jeu |
| `wagonnet_renverse` | Wagonnet renversé | Wagonnet du kit couché sur le flanc contre une paroi (salle effondrée 55 %), obstacle hors chemin. | `ambience/underground_decor_types.gd` | ✅ en jeu |
| `decompte_craie` | Décompte à la craie | Bâtons de décompte à la craie sur la paroi. Décor. | `ambience/underground_decor_types.gd` | ✅ en jeu |
| `croix_danger` | Croix de danger | Croix ou cercle barré à la craie (salle effondrée 80 %). Décor. | `ambience/underground_decor_types.gd` | ✅ en jeu |
| `fleche_sortie` | Flèche vers la sortie | Flèche à la craie qui pointe vers la zone voisine la plus proche d'une sortie (entrée ou escalier de cave). Décor. | `ambience/underground_decor_types.gd` | ✅ en jeu |
| `griffures` | Griffures | Quatre sillons sombres dans la paroi, bas (culs-de-sac, front). Décor. | `ambience/underground_decor_types.gd` | ✅ en jeu |
| `suie_de_lampe` | Suie de lampe | Trace de suie haute sur la paroi (dépôt, chambre). Décor. | `ambience/underground_decor_types.gd` | ✅ en jeu |
| `coulures` | Coulures | Coulures et moisissure sur la paroi (`assets/decals/`). Décor. | `ambience/underground_decor_types.gd` | ✅ en jeu |
| `flaque` | Flaque | Flaque luisante au sol, une goutte tombe de la voûte au-dessus. Décor. | `ambience/underground_decor_types.gd` | ✅ en jeu |
| `toiles` | Toiles d'araignée | Toiles tendues dans l'angle paroi-voûte, surtout dans les culs-de-sac. Décor. | `ambience/underground_decor_types.gd` | ✅ en jeu |

Sons d'ambiance (spatialisés, seulement quand la caméra est sous terre ; synthétisés par
`UndergroundSoundSynth` faute d'enregistrements, sauf vent, pas de bois et de pierre réutilisés) :

| `id` | Nom affiché | Effet concret | Fichier source | Statut |
|---|---|---|---|---|
| `goutte` | Goutte | Goutte d'eau toutes les 2 à 7 s, au-dessus des flaques et dans certaines zones. | `ambience/underground_sound_types.gd` | ✅ en jeu |
| `craquement_bois` | Craquement de bois | Boisage qui craque (dépôt, galeries, croisements), toutes les 14 à 40 s. | `ambience/underground_sound_types.gd` | ✅ en jeu |
| `grondement` | Grondement | Grondement sourd de la terre (salle effondrée, front), toutes les 35 à 110 s, porte à 45 m. | `ambience/underground_sound_types.gd` | ✅ en jeu |
| `cailloux` | Chute de cailloux | Cailloux qui roulent depuis une paroi (salle effondrée, front). | `ambience/underground_sound_types.gd` | ✅ en jeu |
| `vent_galerie` | Vent dans la galerie | Vent étouffé en boucle près des entrées et à certains croisements. | `ambience/underground_sound_types.gd` | ✅ en jeu |
| `plainte_bois` | Plainte du boisage | Long gémissement grave du bois, rare. | `ambience/underground_sound_types.gd` | ✅ en jeu |
| `coups_lointains` | Coups lointains | Inexpliqué : trois coups sourds dans une paroi, loin (≥ 12 m), un bruit rare toutes les 70 à 200 s pour tout le souterrain. | `ambience/underground_sound_types.gd` | ✅ en jeu |
| `souffle` | Souffle | Inexpliqué : respiration au fond d'un cul-de-sac, loin. | `ambience/underground_sound_types.gd` | ✅ en jeu |
| `trainee` | Traînée | Inexpliqué : quelque chose qu'on traîne sur le sol, loin. | `ambience/underground_sound_types.gd` | ✅ en jeu |
