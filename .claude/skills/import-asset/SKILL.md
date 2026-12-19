---
name: import-asset
description: Importe des assets Fab / Megascans (zip FBX ou glTF + textures, plusieurs LOD) dans assets/library/ du jeu d'horreur, avec textures réduites, matériau, réglages d'import, vérification headless et crédit. À utiliser quand l'utilisateur dit « importe ces assets », « ajoute ce Megascans », « j'ai téléchargé des trucs sur Fab » ou tape /import-asset.
---

# Import d'assets Fab / Megascans

Outils : `tools/assets/` (Godot headless uniquement, rien d'externe, rien de téléchargé).
`G=/c/Users/natha/Documents/Godot/bin/godot`, depuis la racine du projet.
**Ne jamais lancer le jeu.** Avant chaque commande Godot, vérifier qu'aucun Godot ni Horreur.exe
ne tourne (`Get-CimInstance Win32_Process | ? Name -match 'godot|Horreur'`) ; sinon attendre.
**Ne jamais supprimer ni modifier les zips de l'utilisateur.**

## ⚠️ Point légal (à rappeler à l'utilisateur)
Les fichiers Megascans (bruts ou retravaillés) sont sous **Fab Standard License** : on peut les
utiliser dans le jeu exporté, pas les redistribuer. Ils ne doivent donc **pas** arriver dans un dépôt
public. Vérification le 2026-12-19 : `gh repo view --json visibility` -> **`PUBLIC`** (meakitfed/horreur).
Tant que c'est le cas, l'outil (qui revérifie à chaque lancement) écrit un `.gitignore` (`*`) dans le
dossier de chaque asset : il reste en local, et `build_catalog.gd` ne l'ajoute pas au catalogue.
Conséquence : un asset Fab **ne peut pas être branché** dans un fichier commité (catalogue, maisons,
végétation), sinon la release de la CI chercherait des fichiers absents. Pour l'utiliser vraiment :
passer le dépôt en privé (`gh repo edit --visibility private --accept-visibility-change-consequences`,
décision de l'utilisateur), supprimer les `.gitignore` « Asset Fab » des dossiers déjà importés, puis brancher.

## 1. Importer
```
$G --headless --path . -s res://tools/assets/import_fab.gd -- <zip|dossier>... --dry      # aperçu
$G --headless --path . -s res://tools/assets/import_fab.gd -- <zip> --category <cat> [options]
```
Un dossier contenant des zips (ex. `C:/Users/natha/Downloads/fab`) = un asset par zip. `--dry`
donne le nom proposé, le type, les maillages et cartes trouvés : regarder, puis lancer pour de vrai
avec la bonne catégorie (un zip par commande si les catégories diffèrent).

Options : `--category` (objets : `appliance book bottle box candle clock decor frame furniture_bed
furniture_seat furniture_storage furniture_table light_bulb light_ceiling light_table light_wall
tableware tool toy vase` ; plantes : `plant` par défaut ; surfaces : `carpet cellar_masonry concrete
damage door_wood fabric floor_wood metal_rust panelling plaster roof tile wallpaper`) · `--name <id>`
(snake_case, si le nom déduit est mauvais) · `--type object|surface|plant` (si la détection se trompe)
· `--url <lien Fab>` (crédit) · `--scale <f>` · `--tex <px>` · `--flip-normal auto|yes|no` · `--far`
(garde aussi un LOD lointain `<id>_far.gltf`) · `--force` (remplace un dossier existant).

Ce que fait l'outil :
1. Décompresse sous `%TEMP%/horreur_fab_import/` (nettoyé ensuite) : seuls maillages, images et json
   sont écrits, chemins `..`/absolus refusés, rien n'est exécuté.
2. Type : pas de maillage -> surface ; json « 3dplant » ou carte d'opacité -> plante ; sinon objet.
3. Range dans `assets/library/models/<cat>/<id>/` (`<id>.gltf` + `.bin`, `textures/`, `<id>_mat.tres`)
   ou `assets/library/textures/<cat>/<id>/` (`<id>.tres` + cartes), comme les assets Poly Haven, pour
   que `build_catalog.gd` les découvre.
4. LOD : le plus détaillé sous 50 000 triangles (objet) / 30 000 (plante), LOD en fichiers
   (`_LOD0.fbx`) ou en nœuds (`*_LOD0`) ; maillages « High/Raw » ignorés. Godot génère ensuite ses
   LOD automatiques. Textures : 2K max, 1K si l'objet fait moins de 0,5 m (Lanczos, script Godot).
5. Matériau : albédo `_diff`, normal `_nor_gl`, AO/rugosité/métal empaquetés en `_arm` (ORM ; gloss
   inversé) -> `ORMMaterial3D` (`StandardMaterial3D` s'il n'y a ni AO ni rugosité) ; plante : opacité
   dans l'alpha (png), alpha scissor, double face. Le glTF garde un matériau nommé `<id>_mat`,
   remplacé à l'import par le `.tres` (`_subresources` du `.import`). Textures : VRAM, mipmaps,
   normal map marquée. Échelle en mètres : dimension > 20 -> supposé en cm, ×0,01 (FBX et glTF sont
   déjà en Y vers le haut).
   **Normal map Megascans** : les téléchargements glTF suivent la norme glTF (OpenGL, rien à faire) ;
   les FBX / formats Unreal sont souvent en DirectX (vert à inverser). L'outil tranche avec la carte de
   hauteur (corrélation vert/pente, affichée), sinon avec le nom (`NormalDX`/`NormalGL`) ; sans indice,
   il ne touche à rien et le signale : `--flip-normal yes` si le relief paraît creusé à l'envers.
6. Ajoute la ligne dans `assets/CREDITS.md`, section « Fab (Megascans) » (licence Fab Standard
   License (Megascans), lien si `--url`). Plusieurs zips : compléter les liens à la main.

## 2. Vérifier
```
$G --headless --path . --import
$G --headless --path . -s res://tools/assets/check_asset.gd -- res://assets/library/models/<cat>/<id> [...]
```
Donne dimensions, triangles, matériau et textures (taille, VRAM). `LOURD/ALERTE` : > 50 000 triangles,
texture > 2048, dossier > 40 Mo, échelle suspecte, matériau non branché. Dimensions absurdes ->
relancer avec `--force --scale`. Les `ERROR … T_xxx.png` à la lecture d'un FBX (textures qu'il
référence sans les fournir) sont sans effet : les textures sont refaites à part.

## 3. Brancher (seulement si l'utilisateur le demande, et dépôt privé — voir le point légal)
Un fichier + une ligne, comme l'existant :
- **Catalogue** (objet ou surface utilisable par le décor procédural) : lancer
  `$G --headless --path . -s res://core/catalog/build_catalog.gd` ; il ajoute la ligne dans
  `assets/library/catalog_source.json` (`{"id": "<id>", "kind": "model", "category": "<cat>", "path": …, "tags": […]}`)
  -> compléter les étiquettes (`place:surface|floor|wall`, `room:<pièce>`, `style:`, `era:`, `state:`,
  `reference_size` [m] si connue) et relancer le build. Les règles de décor qui tirent par catégorie
  (`procgen/house/archetypes/decor/rooms/<pièce>.tres`, `categories = PackedStringArray("<cat>")`)
  le prennent alors sans autre changement.
- **Meuble d'une pièce** : `procgen/house/archetypes/rooms/<pièce>.tres`, dans la `FurnitureRule`
  voulue : ajouter l'id catalogue à `models = PackedStringArray("nightstand", "<id>")`.
- **Objet de décor précis** : `procgen/house/archetypes/decor/rooms/<pièce>.tres`,
  `models = PackedStringArray("round_spectacles", "<id>")` dans la `DecorRule`.
- **Luminaire** : copier un fichier de `procgen/house/archetypes/lighting/fixtures/` (ex.
  `chandelier_01.tres`) avec `model = "<id>"`, + 1 ligne dans `LightingRegistry.FIXTURES`.
- **Végétation / prop naturel** : `procgen/vegetation/vegetation_species.gd`, 1 ligne dans `TABLE`,
  en copiant `fern` (sol) ou `rock` (grand) :
  `[&"<id>", "model:res://assets/library/models/plant/<id>/<id>.gltf", Layer.GROUND, [0.05, 0.01, 0.0, 0.0], 0.6, 32.0, "", &"", 0.6, 0.0, false],`
  Pour une plante, étiquettes catalogue `["place:floor", "budget:heavy"]` sans `room:*` (vocabulaire
  dans `core/catalog/asset_tags.gd` ; sinon une règle de meubles pourrait la poser dans une maison).
- Objet **jouable** (ramassable, arme…) : c'est un objet de survie, voir `survival/AJOUTER.md` et
  `docs/CATALOGUE.md` ; un simple décor ne va pas dans `docs/CATALOGUE.md`.

## 4. Rendre compte
Pour chaque asset : id, dossier, LOD gardé et triangles, dimensions, textures, normal inversée ou
non, alertes, et s'il est resté local (dépôt public). Ne committer que ce qui est permis (jamais un
dossier « Asset Fab » ; `git add` par chemin).

Essai sans téléchargement : `$G --headless --path . -s res://tools/assets/make_test_fab.gd -- <dossier temp> [un.fbx]`
fabrique de faux zips (objet glTF en cm à 2 LOD avec normal DirectX, surface, FBX), à importer puis effacer.
