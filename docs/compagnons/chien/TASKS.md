# Le chien — tâches

Trois workflows, l'un après l'autre. Fichiers disjoints entre agents d'un même workflow. Chaque tâche se finit par ses tests verts.

## W1 — Fondations (3 agents en parallèle)
- [x] **T1 Parole et ordres** (`npc/`, `companions/dog/orders/`) : § 1 du design, ordres ORD-4 à ORD-6, Entrée, B. `tests/test_npc_speech.gd`, `tests/test_npc_orders.gd`.
- [x] **T2 Relation** (`companions/_base/bond|needs|…`, `companions/dog/bond|cares|needs|traits/`) : § 2 et 3, REL, MAI. `tests/test_companion_bond.gd`.
- [x] **T3 Corps** (`companions/_base/body/`, `companions/dog/dog.tscn`) : § 5, façade `CompanionBody`, voix, modificateur de pose. `tests/test_companion_body.gd`, `tools/chien/apercu_jeu.gd`.

## W2 — Vie (2 agents, puis 1)
- [x] **T4 Cerveau et comportements** (`companions/_base/brain/`, `behaviours/`, `companions/dog/behaviours/`) : § 4, CMP, ORD-7, DAN. `tests/test_companion_brain.gd`, `tests/test_companion_obey.gd`, `tests/test_companion_danger.gd`.
- [x] **T5 Interactions et objets** (`companions/_base/care/`, objets, butin, recopies dans le catalogue) : INT. `tests/test_companion_care.gd`.
- [x] **T6 Assemblage et réseau** (`companion_game.gd`, `companion_sync.gd`, `main.gd`) : § 6 et 7. `tests/test_companion_game.gd`, `tests/test_companion_net.gd`.

## W3 — Relecture
- [x] **T7** Relecture contradictoire (spec, réseau, robustesse), corrections, `docs/CATALOGUE.md`, `.claude/rules/companions.md`, `CLAUDE.md`.
- [x] **T8 Compréhension élargie** (`npc/orders/`, `companions/dog/orders/`), quatre couches :
  1. motifs, comme aujourd'hui (rapides, précis) ;
  2. si aucun motif ne répond et que la phrase est adressée au chien : phrase d'exemple la plus proche (mots communs, racines, son des mots), avec une confiance plus basse ;
  3. toujours incompris : le chien réagit quand même (regarde, penche la tête), jamais de silence ;
  4. journal local des phrases incomprises (`user://`, sur la machine du joueur, jamais envoyé) pour enrichir les exemples.
  Corpus : au moins 40 tournures par ordre et 500 phrases entre joueurs qui ne doivent rien déclencher, écrites à part des motifs.
  Mesure sur des phrases neuves, jamais montrées à l'auteur des motifs (départ : 147/165, soit 89 %). Cible : 95 %, et moins de 2 % de faux déclenchements.
