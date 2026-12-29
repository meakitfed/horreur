# Le chien — tâches

Trois workflows, l'un après l'autre. Fichiers disjoints entre agents d'un même workflow. Chaque tâche se finit par ses tests verts.

## W1 — Fondations (3 agents en parallèle)
- [ ] **T1 Parole et ordres** (`npc/`, `companions/dog/orders/`) : § 1 du design, ordres ORD-4 à ORD-6, Entrée, B. `tests/test_npc_speech.gd`, `tests/test_npc_orders.gd`.
- [ ] **T2 Relation** (`companions/_base/bond|needs|…`, `companions/dog/bond|cares|needs|traits/`) : § 2 et 3, REL, MAI. `tests/test_companion_bond.gd`.
- [ ] **T3 Corps** (`companions/_base/body/`, `companions/dog/dog.tscn`) : § 5, façade `CompanionBody`, voix, modificateur de pose. `tests/test_companion_body.gd`, `tools/chien/apercu_jeu.gd`.

## W2 — Vie (2 agents, puis 1)
- [ ] **T4 Cerveau et comportements** (`companions/_base/brain/`, `behaviours/`, `companions/dog/behaviours/`) : § 4, CMP, ORD-7, DAN. `tests/test_companion_brain.gd`.
- [ ] **T5 Interactions et objets** (`companions/_base/care/`, objets, butin, recopies dans le catalogue) : INT. `tests/test_companion_care.gd`.
- [ ] **T6 Assemblage et réseau** (`companion_game.gd`, `companion_sync.gd`, `main.gd`) : § 6 et 7. `tests/test_companion_game.gd`.

## W3 — Relecture
- [ ] **T7** Relecture contradictoire (spec, réseau, robustesse), corrections, `docs/CATALOGUE.md`, `.claude/rules/companions.md`, `CLAUDE.md`.
