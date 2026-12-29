# Le chien — conception

Répond à `SPEC.md`. Deux modules : **`npc/`** (parler à un PNJ, ne connaît pas le chien) et **`companions/`** (êtres qui s'attachent ;
`_base/` générique, `dog/` données + modèle). Dépendances à sens unique : `companions/ -> npc/, survival/, monsters/, net/`. Rien ne dépend de `companions/`
sauf `main.gd` (une ligne d'assemblage).

```
 micro ──VoiceText──┐
 Entrée ──texte─────┤ SpeechInput ─(demande)─> hôte : SpeechBus ──Utterance──> NpcListener du chien
 B ──sifflet────────┘                                                              │ OrderParser (OrderSet .tres)
                                                                                   ▼ Order {id, ton, nommé, cible, confiance}
 E ──Interactable──(demande)──> CompanionCare ──CareEvent .tres──> BondBook ──> MasterTracker
                                                                      │ paliers BondLevel .tres
 ThreatSense (groupe monster) ──┐                                     ▼
 Needs, Personality ────────────┴────> CompanionMind (contexte) ──> CompanionBrain : utilité des BehaviourDef .tres
                                                                      │ Behaviour (logique, 1 fichier chacune)
                                                                      ▼
                                          CompanionBody : déplacement, attitude (clip), regard, voix ──> CompanionSync ──> marionnettes
```

## 1. `npc/` : communication
| Fichier | Rôle |
|---|---|
| `npc/speech/utterance.gd` `Utterance` | `text`, `clean` (normalisé), `kind` (`&"voice"`, `&"text"`, `&"whistle"`), `peer`, `speaker: Node3D`, `position`, `aim_point` (INF si aucun), `aim_node_path`, `radius` (portée m) |
| `npc/speech/text_normalizer.gd` `TextNormalizer` | statique : `clean(text) -> String` (minuscules, sans accents ni ponctuation, apostrophes -> espace, hésitations et politesse ôtées, répétitions réduites) |
| `npc/speech/fuzzy_name.gd` `FuzzyName` | statique : `find(clean, names) -> Vector2i` (début, fin du nom dans la phrase, -1 : absent), tolérance selon la longueur, clé phonétique française simple |
| `npc/speech/speech_bus.gd` `SpeechBus` (« Speech » sous main) | réseau : `say(text, kind)` local -> hôte ; hôte : construit l'`Utterance`, borne la taille et le débit par pair, `spoken(u)` et distribue aux `NpcListener` à portée |
| `npc/speech/speech_input.gd` `SpeechInput` | joueur local : branche `VoiceText.phrase_said`, touche Entrée (ligne de saisie), B (sifflet) |
| `npc/speech/speech_tuning.gd` + `.tres` | portées, débit, longueur max, bruit du sifflet |
| `npc/orders/order_def.gd` `OrderDef` | `id`, `name`, `patterns: PackedStringArray` (sur texte normalisé), `excludes`, `priority`, `kind` (`ORDER`/`PRAISE`/`SCOLD`/`CALL`/`NAMING`/`AFFECTION`), `target` (`NONE`/`AIM`/`SPEAKER`/`PLAYER`/`WORD`), `tone` (−1..1), `needs_name`, `examples`, `counter_examples` |
| `npc/orders/order_set.gd` `OrderSet` | `orders: Array[OrderDef]` ; un jeu d'ordres par espèce de PNJ |
| `npc/orders/order.gd` `Order` | résultat : `def`, `id`, `kind`, `confidence` 0..1, `named`, `tone`, `target_point`, `target_word`, `utterance` |
| `npc/orders/order_parser.gd` `OrderParser` | `parse(u: Utterance, set: OrderSet, names: PackedStringArray) -> Array[Order]` (meilleure d'abord ; « Rex, assis ! bon chien » donne deux intentions) |
| `npc/npc_listener.gd` `NpcListener` | nœud à mettre sous un PNJ : `names`, `order_set`, `hearing` (multiplicateur), `signal heard(u, orders)` ; groupe `&"npc_listener"` |

Motifs compilés une fois et mis en cache. Une négation (« ne bouge pas » = reste, « n'attaque pas » = stop) se traite par motifs et `excludes`, vérifiés par les exemples.

## 2. `companions/_base/` : données
| Ressource | Champs |
|---|---|
| `CompanionDef` | `id`, `name`, `scene`, `names` (tirage), `call_words` (« le chien »), `order_set`, `bond: BondTuning`, `levels: Array[BondLevel]`, `cares: Array[CareEvent]`, `needs: Array[NeedDef]`, `traits: Array[TraitDef]`, `behaviours: Array[BehaviourDef]`, `order_rules: Array[OrderRule]`, `tuning: CompanionTuning` |
| `BondTuning` | poids du score, demi-vies d'oubli et des soins récents, seuils/marge/durée du maître, plafond d'affection selon la familiarité, gain de familiarité par minute selon la distance |
| `BondLevel` | `id`, `name`, `min_affection`, `min_trust`, `min_familiarity`, `bark_chance` (à la vue), `growl_chance`, `personal_space` m, `allows_petting`, `obedience` 0..1, `protects`, `greeting` (id de comportement d'accueil) |
| `CareEvent` | `id`, `name`, `affection`, `trust`, `familiarity`, `care` (soins récents), `fatigue` (rendement décroissant par répétition), `recovery` s, `needs: Dictionary[StringName, float]`, `message` |
| `NeedDef` | `id` (`hunger`, `energy`, `attention`, `fear`), `start`, `rate` par minute, `rest_rate` |
| `TraitDef` | `id` (`courage`, `obedience`, `playful`, `greedy`, `vocal`), `min`, `max` |
| `BehaviourDef` | `id`, `name`, `logic: Script` (extends `Behaviour`), `tier` (voir § 4), `weight`, `cooldown`, `min_time`, `max_time`, `params: Dictionary` |
| `OrderRule` | `order` (id), `behaviour` (id), `min_level` (id de palier), `difficulty` 0..1, `hold` s, `params` |
| `CompanionTuning` | vitesses et vitesses de référence des clips, distances, sens (portées), santé, sacrifice, blessure, bruits, réseau |

## 3. `companions/_base/` : logique (sans scène, testable seule)
```gdscript
class_name BondState extends RefCounted   # affection, trust, familiarity, care, floor, repeats: Dictionary
class_name BondBook extends RefCounted
  signal level_changed(peer: int, old: BondLevel, new: BondLevel)
  func _init(def: CompanionDef)
  func state(peer: int) -> BondState            # créé au besoin
  func apply(peer: int, care: StringName, scale: float = 1.0) -> CareEvent   # null si inconnu
  func tick(delta: float, near: Dictionary)     # near: pair -> distance (m) des joueurs vivants proches
  func level(peer: int) -> BondLevel ; func level_index(peer: int) -> int ; func score(peer: int) -> float
  func forget(peer: int) ; func to_dict() -> Dictionary
class_name MasterTracker extends RefCounted
  signal changed(old: int, new: int)            # 0 : aucun
  var master: int
  func tick(delta: float, book: BondBook, available: PackedInt32Array)
class_name Needs extends RefCounted             # get_need(id) 0..1, add(id, v), tick(delta, resting)
class_name Personality extends RefCounted       # roll(def, rng), get_trait(id) 0..1
class_name Obedience extends RefCounted         # decide(mind, order, rule) -> float (probabilité), apprentissage par ordre
```

## 4. Cerveau : utilité par étages
`CompanionBrain` (hôte, 5 fois par seconde ; le comportement courant avance à chaque image physique) :
- Chaque `BehaviourDef` a un étage : `0 envie` < `1 vie` (suivre, dormir, manger) < `2 social` (accueil, jeu, mendier) < `3 ordre` < `4 danger` < `5 réflexe` (blessé, mort, sacrifice).
- Le candidat au meilleur `(étage, score × poids × bruit)` gagne. Un étage supérieur interrompt ; au même étage il faut dépasser le courant de 25 % et respecter `min_time`.
- Un ordre accepté ouvre une fenêtre `hold` où son comportement score 1 à l'étage 3 ; le danger peut le rompre selon courage et confiance.
```gdscript
class_name Behaviour extends RefCounted
  var def: BehaviourDef ; var mind: CompanionMind ; var body: CompanionBody
  func score() -> float            # 0 : impossible
  func enter() -> void ; func tick(delta: float) -> bool   # false : fini ; func exit() -> void
  func p(key: StringName, default: Variant) -> Variant
class_name CompanionMind extends RefCounted     # tout ce que le cerveau sait, rempli par Companion
  var companion: Companion ; var def: CompanionDef ; var rng: RandomNumberGenerator
  var bonds: BondBook ; var masters: MasterTracker ; var needs: Needs ; var personality: Personality
  var threats: ThreatSense ; var order: Order ; var rule: OrderRule ; var order_time: float
  var health: float ; var downed: float ; var carrying: StringName ; var silent: float
  func master_node() -> Node3D ; func players() -> Array[Node3D] ; func peer_of(p: Node3D) -> int
```
`CompanionBody` (nœud ; façade du corps, seule façon pour un comportement d'agir) :
```gdscript
  func go_to(point: Vector3, pace: StringName, stop: float) -> void   # &"walk", &"trot", &"run", &"crawl"
  func halt() -> void ; func arrived() -> bool ; func blocked_by_door() -> bool ; func face(point: Vector3) -> void
  func pose(clip: StringName) -> void                  # attitude tenue (boucle), &"" : selon la vitesse
  func play(clip: StringName) -> float                 # geste joué une fois ; durée
  func look_at_point(point: Vector3, weight: float) -> void ; func look_clear() -> void
  func speak(sound: StringName, noise: float = -1.0) -> void   # bark, growl, snarl, whine, howl, yelp, pant ; bruit perçu par les monstres (m)
  func set_mood(tail: StringName, ears: float, tension: float) -> void
```

## 5. Corps
`companions/dog/dog.tscn` : `Companion` (CharacterBody3D, couche dédiée qui ne bloque pas les joueurs) > `NavAgent`, `Model` (glb), `CompanionAnimator`
(AnimationPlayer + fondus, vitesse de lecture selon la vitesse réelle), `CompanionPoseModifier` (`SkeletonModifier3D` : regard cou/tête, queue, oreilles, inclinaison au sol),
`CompanionVoice`, `NpcListener`, `Interactable`, `CompanionSync`. Les clips viennent de `tools/chien/construire.py` (noms français : `debout`, `marche`, `assis`…) ;
`CompanionTuning.clips` fait la correspondance identifiant du jeu -> clip, pour qu'une autre espèce fonctionne avec d'autres noms.

## 6. Réseau
- `CompanionGame` (« Companions » sous main) : crée le chien chez l'hôte quand les joueurs descendent, le diffuse, le retire au changement de monde, `send_all_to(pair)`.
- Instantané non fiable 10 Hz : position, lacet, vitesse, attitude, regard, humeur (queue, oreilles, tension). Fiable : gestes, voix, blessure, mort, nom,
  maître, paliers de chaque joueur (pour les invites).
- Demandes client -> hôte par `SurvivalSync.request` (`companion_care`…) ; l'hôte vérifie distance, objet en main, état.

## 7. Sacrifice, dans l'ordre
`ThreatSense` suit chaque monstre : distance, vers qui il va, s'il charge, s'il saisit (`Monster.attack.started`). `Behaviour` « sacrifice » (étage 5) : candidat si la victime est
aimée (`BondLevel.protects`) et à portée ; tirage unique par menace. Course, bond (`attaque`), au contact : `monster.attack.release()` si une saisie est en cours, puis `apply_hit` (étourdi + fuite),
le chien passe `downed`. La victime distante doit être libérée chez elle (`MonsterNetSync`).

## 8. Décisions
- **Utilité par étages** plutôt qu'arbre de comportement : ajouter un fichier suffit, l'imprévu vient du bruit et de la personnalité, l'étage garantit les priorités.
- **Expressions régulières + exemples testés** plutôt qu'un modèle de langue : instantané, prévisible, hors ligne ; la tolérance vient de la normalisation et du nom approché.
- **Animations fabriquées** (script Blender) : aucun chien réaliste libre et redistribuable n'a ces animations ; le dépôt est public.
- **Apparition en jeu** et non à la génération (TEC-3).
- **Le chien ne bloque pas les joueurs** : dans un couloir, un compagnon qui bloque fait perdre la partie.
