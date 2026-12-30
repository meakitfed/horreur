---
paths:
  - "companions/**"
  - "npc/**"
  - "docs/compagnons/**"
---
# Compagnons (`companions/`) et parole aux PNJ (`npc/`)

Spec et conception : `docs/compagnons/chien/`. Dépendances à sens unique : `companions/ -> npc/, survival/, monsters/, net/` ; `npc/` ne connaît aucun compagnon.
- `npc/speech/` : `SpeechBus` (« Speech » sous main ; demande -> hôte -> `NpcListener` à portée), Entrée = taper, B = siffler, voix par `VoiceText`.
- `npc/orders/` : `OrderParser` (motifs d'un `OrderSet`, puis exemple le plus proche). Corpus et juge : `tests/corpus/`, planchers dans `test_npc_corpus`.
- `companions/_base/` : `bond/` relation par joueur et maître, `mind/` besoins et caractère, `brain/` utilité par étages, `behaviours/` une logique par fichier, `care/` interactions, `body/` déplacement, animation, voix.
- `companions/<espèce>/` : données `.tres` et modèle. Aucun réglage dans le code, aucun état dans une Resource.
- Cerveau chez l'hôte seulement ; ailleurs marionnette (`CompanionSync`). Tout passe par `CompanionBody` : un comportement ne touche jamais au nœud.
- Rythmes de la relation (REL-7) : vérifiés par `test_companion_bond` (calcul) et `test_companion_taming` (joueur qui le suit à pied). Changer un seuil = relancer les deux.
- Coûteux : `closest_point`, `path_between`. Un point par image au plus (`away_from` rend INF tant qu'il cherche).

Ajouter :
- un ordre : `orders/<id>.tres` (`OrderDef`, exemples et contre-exemples) + ligne dans l'`OrderSet` ; `order_rules/<id>.tres` + ligne dans la def.
- un comportement : `behaviours/<id>.tres` (`BehaviourDef`) + ligne dans la def ; logique nouvelle dans `_base/behaviours/`.
- un soin : `cares/<id>.tres` (`CareEvent`) + ligne dans la def ; s'il vient d'une touche, une règle dans `CareRules`.
- une espèce : dossier `companions/<nom>/` avec sa `CompanionDef` + ligne dans `CompanionRegistry`.
- un PNJ qui parle : enfant `NpcListener` (`names`, `order_set`, signal `heard`).
