# Crédits du Grand Maigre

Aucun asset tiers : tout est généré, sous licence CC0 (domaine public).

- **Modèle, squelette, textures** : générés à l'exécution par `grand_maigre_rig.gd` (maillage skinné,
  Skeleton3D, NoiseTexture2D). Pas de fichier modèle.
- **Animation** : procédurale (`grand_maigre_locomotion.gd`), pas de clips.
- **Sons** (`audio/*.wav`) : synthétisés par `tools/gen_monster_audio.py` (numpy + scipy).
  Pour les régénérer : `python -I monsters/grand_maigre/tools/gen_monster_audio.py monsters/grand_maigre/audio`.
- **Bac à sable** (`sandbox/monster_sandbox.tscn`) : généré par `tools/gen_sandbox_scene.py`.

Recherche préalable : aucun modèle CC0 riggé et animé de créature quadrupède de qualité suffisante
n'était téléchargeable sans compte (OpenGameArt, Quaternius, Kenney, Poly Haven). D'où le choix procédural.
