# Crédits des assets

Tous les assets tiers sont sous licence **CC0** : domaine public, aucune attribution requise, sauf ceux des
sections « Chien (CC-BY) » et « Fab (Megascans) » en fin de fichier.

| Asset | Source |
|---|---|
| Modèles : `dead_tree_trunk`, `dead_tree_trunk_02`, `tree_stump_01`, `dry_branches_medium_01`, `wooden_crate_01/02`, `wooden_bucket_01`, `rusted_wheel_rim_01`, `WoodenTable_01`, `WoodenChair_01`, `Rockingchair_01`, `wooden_bookshelf_worn` | [Poly Haven](https://polyhaven.com) |
| Textures : `brown_mud_leaves_01`, `blue_plaster_weathered`, `beige_wall_002`, `brown_planks_05`, `clay_roof_tiles_02`, `concrete_floor_damaged_01`, `broken_brick_wall` | [Poly Haven](https://polyhaven.com) |
| Modèles (maison procédurale) : `old_bed_frame`, `GothicBed_01`, `painted_wooden_nightstand`, `electric_stove`, `painted_wooden_cabinet`, `sofa_02`, `drawer_cabinet`, `ornate_mirror_01` | [Poly Haven](https://polyhaven.com) |
| Textures (maison procédurale) : `dirty_tiles`, `floor_tiles_06`, `long_white_tiles`, `decrepit_wallpaper`, `dark_wooden_planks` | [Poly Haven](https://polyhaven.com) |
| Decals `assets/decals/leak_0.png`, `leak_1.png` : dérivés (alpha recalculé, teinte) de `Leaking012A` et `Leaking019A` | [ambientCG](https://ambientcg.com) (CC0) |
| Decals `assets/decals/stain_*.png`, `mold_*.png` | Générés pour ce projet (bruit procédural) |
| Textures 2k (terrain procédural) : `forest_leaves_02` (forêt), `withered_grass` (champ), `mud_forest` (marais), `muddy_tracks` (route de terre), `gravel_road` (gravier), `road_damaged` (route pavée/béton) | [Poly Haven](https://polyhaven.com) |
| Modèles (végétation et props) : `rock_moss_set_02`, `boulder_01`, `fern_02`, `tree_stump_02` | [Poly Haven](https://polyhaven.com) |
| Atlas de feuillage `assets/vegetation/{conifer,shrub,grass}/*_cards_*.png` : rendus (vues de côté et de dessus, `tools/vegetation/render_cards.py`, `crop_grass.py`) des modèles `fir_sapling`, `pine_sapling_small` (Rico Cilliers, Rob Tuytel), `shrub_02`, `shrub_04` (Rico Cilliers) et `grass_medium_01` ; écorce `assets/vegetation/bark/` : texture `pine_bark` 1k | [Poly Haven](https://polyhaven.com) (CC0) |
| Ciel HDRI : `kloppenheim_07_puresky` | [Poly Haven](https://polyhaven.com) |
| Bruits de pas : « Different steps on wood, stone, leaves, gravel and mud » | [OpenGameArt](https://opengameart.org/content/different-steps-on-wood-stone-leaves-gravel-and-mud) |
| `wind_loop.wav`, `flashlight_click.wav` | Générés pour ce projet (synthèse de bruit) |
| Personnages `assets/characters/models/` : `victor` (Suit), `leo` (Casual_Hoodie), `camille` (Casual, femme), `ines` (Worker, femme), avec leurs animations | « Ultimate Modular Men » et « Ultimate Modular Women » de [Quaternius](https://quaternius.com) (CC0) |
| Animations `assets/characters/source/ual_standard.glb` (reciblées dans `assets/characters/anims/` par `tools/bake_character_anims.gd`) | « Universal Animation Library » (version gratuite Standard) de [Quaternius](https://quaternius.com/packs/universalanimationlibrary.html) (CC0) |

Monstres (`monsters/`) : aucun asset tiers, tout est généré (CC0). Détails dans `monsters/grand_maigre/CREDITS.md`.

## Chien (CC-BY)

Attribution **obligatoire** (à garder dans les crédits du jeu).

| Asset | Auteur et source | Licence | Modifications |
|---|---|---|---|
| Berger allemand `companions/dog/model/dog.glb` | « [Dog rigged](https://sketchfab.com/3d-models/c421cc55801544d1b40d30478fb9d88f) » de Nyilonelycompany (Sketchfab, copie Objaverse) | [CC-BY 4.0](https://creativecommons.org/licenses/by/4.0/) | maillage allégé, squelette réduit, toutes les animations créées pour le jeu (`tools/chien/`) |
| Halètement `companions/dog/sounds/pant_*.ogg` | « [Dog running](https://opengameart.org/content/dog-running-0) » de congusbongus (OpenGameArt) | [CC-BY 3.0](https://creativecommons.org/licenses/by/3.0/) | rééchantillonnés, normalisés |
| Aboiements et cri `bark_*`, `yelp_1` | [dog-barking-mono](https://opengameart.org/content/dog-barking-mono), haeldb (OpenGameArt) | CC0 (au choix) | découpés, `yelp_1` accéléré |
| Grognements `growl_*`, `snarl_1` | [dog-snarl-grunt-grumble](https://opengameart.org/content/dog-snarl-grunt-grumble), [dog-grunt](https://opengameart.org/content/dog-grunt) (OpenGameArt) | CC0 | ralentis |
| Gémissements et hurlement `whine_*`, `howl_1` | [dog-sounds](https://opengameart.org/content/dog-sounds) (OpenGameArt) | CC0 | `howl_1` ralenti |

## Fab (Megascans)

Licence **Fab Standard License (Megascans)** (pas CC0) : usage dans le jeu exporté autorisé, redistribution des fichiers
sources interdite. Importés par `tools/assets/import_fab.gd` (skill `/import-asset`).

| Asset | Dossier | Source | Licence |
|---|---|---|---|
| Mine Rock Tunnel A `mine_rock_tunnel_a` | `assets/library/models/mine/mine_rock_tunnel_a` | [Fab](https://www.fab.com/listings/dc4dc139-f3a3-4375-875f-d1831506953e) | Fab Standard License (Megascans) |
| Mine Rock Tunnel B `mine_rock_tunnel_b` | `assets/library/models/mine/mine_rock_tunnel_b` | [Fab](https://www.fab.com/listings/dc4dc139-f3a3-4375-875f-d1831506953e) | Fab Standard License (Megascans) |
| Mine Timber Frame `mine_timber_frame` | `assets/library/models/mine/mine_timber_frame` | [Fab](https://www.fab.com/listings/dc4dc139-f3a3-4375-875f-d1831506953e) | Fab Standard License (Megascans) |
| Mine Rails `mine_rails` | `assets/library/models/mine/mine_rails` | [Fab](https://www.fab.com/listings/dc4dc139-f3a3-4375-875f-d1831506953e) | Fab Standard License (Megascans) |
| Mine Cart `mine_cart` | `assets/library/models/mine/mine_cart` | [Fab](https://www.fab.com/listings/dc4dc139-f3a3-4375-875f-d1831506953e) | Fab Standard License (Megascans) |
| Mine Crates `mine_crates` | `assets/library/models/mine/mine_crates` | [Fab](https://www.fab.com/listings/dc4dc139-f3a3-4375-875f-d1831506953e) | Fab Standard License (Megascans) |
| Mine Ground `mine_ground` | `assets/library/textures/mine/mine_ground` | [Fab](https://www.fab.com/listings/dc4dc139-f3a3-4375-875f-d1831506953e) | Fab Standard License (Megascans) |

## Reconnaissance vocale

Modèle Parakeet TDT 0.6B v3 (NVIDIA, CC BY 4.0, converti en ONNX int8), sherpa-onnx (Apache 2.0), ONNX Runtime (MIT) :
liens et détails dans `tools/voix/moteur/LICENCES.txt`, joint au jeu.
