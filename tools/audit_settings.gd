extends Resource
## Réglages des outils d'audit des monstres procéduraux (phase 0 de docs/monstres/PLAN.md) :
## graines par défaut, délais maximum, cadrage des captures, seuils de « flash », durées simulées.
## Partagé par tools/pm_audit.gd (headless) et le mode « audit » de tools/screenshots/capture.gd.
## Volontairement sans class_name : ces outils sont copiés tels quels sur `main` pour les mesures
## « avant » (voir PLAN.md, phase 0), sans dépendre du cache des classes.

const PATH := "res://tools/audit_settings.tres"

@export_group("Graines")
## Graines par défaut : first_seed, first_seed + 1, … (count graines).
@export var first_seed: int = 1000
@export var count: int = 20

@export_group("Délais (robustesse)")
## Délai max par graine (toutes étapes) avant de passer à la suivante (s, temps réel).
@export var seed_timeout_s: float = 90.0
## Délai max pour qu'un monstre soit construit (maillage posé) (s, temps réel).
@export var build_timeout_s: float = 20.0
## Délai max pour la banque de voix synthétisée sur fil de travail (s, temps réel).
@export var bank_timeout_s: float = 30.0

@export_group("Captures")
## Attente après un changement de cadrage ou de lampe, avant la capture (s).
@export var settle_s: float = 0.6
## Attente après l'apparition du monstre (pose de repos stable) (s).
@export var spawn_settle_s: float = 1.2
## Planches-contacts : colonnes × lignes, une image de 1600×900 (vignettes 400×300).
@export var sheet_grid: Vector2i = Vector2i(4, 3)
## Marge de cadrage autour de la sphère englobante (1 = au ras).
@export var frame_margin: float = 1.15
## Inclinaison de la caméra (rad, < 0 : un peu au-dessus).
@export var camera_pitch: float = -0.12
## Gros plan de tête : distance = rayon de tête × ce facteur (bornée par head_min_distance).
@export var head_distance_factor: float = 6.0
@export var head_min_distance: float = 0.6
## Enregistrer aussi chaque vue en image seule (réduite) dans <dossier>/graines/.
@export var save_singles: bool = true
## Largeur des images seules (hauteur au 16:9).
@export var single_width: int = 960

@export_group("Flashs (captures)")
## Durée de mesure avec la lampe allumée et balayée (s), après la mise en route.
@export var flash_seconds: float = 3.0
## Temps laissé à la lampe pour s'allumer (sauts ignorés pendant ce temps) (s).
@export var flash_warmup_s: float = 0.5
## Balayage de la lampe : amplitude (degrés de lacet) et fréquence (Hz).
@export var flash_sweep_deg: float = 25.0
@export var flash_sweep_hz: float = 0.5
## Image réduite pour la mesure (cases de luminance moyenne).
@export var flash_grid: Vector2i = Vector2i(32, 18)
## Saut de luminance (0..1) d'une image à la suivante compté comme flash : sur une case / sur la moyenne.
@export var flash_cell_jump: float = 0.08
@export var flash_mean_jump: float = 0.02
## Cadence nominale de la mesure (lancer avec --fixed-fps de la même valeur).
@export var flash_fps: float = 60.0
## Excitation passée à 1 à cette fraction de la mesure (échelon « passe en chasse »).
@export var flash_excite_at: float = 0.5

@export_group("Marche (captures)")
## Nombre de graines (les premières) filmées en marche : 6 images par graine.
@export var walk_seeds: int = 3
@export var walk_frames: int = 6
@export var walk_interval_s: float = 0.15
## Mise en jambes avant la 1re image (s) et point de départ (x, m) dans la pièce.
@export var walk_warmup_s: float = 1.2
@export var walk_start_x: float = -4.0

@export_group("Mesures headless (pm_audit)")
@export var sim_fps: float = 60.0
## Locomotion : durée du parcours (marche, arrêt, virage sur place, sprint, arrêt) (s).
@export var walk_seconds: float = 6.0
## Images ignorées au début (initialisation des appuis).
@export var walk_skip_frames: int = 3
## Tolérance de portée : demande > portée × (1 + tolérance) = jambe hors de portée.
@export var reach_tolerance: float = 0.001
## Multiplicateur de vitesse du sprint.
@export var sprint_mult: float = 1.6
## Cap du virage sur place (rad).
@export var turn_yaw: float = 2.4
## Émission : durée de la lampe qui balaie la tête (s), lampe, balayage.
@export var emission_seconds: float = 5.0
@export var lamp_position: Vector3 = Vector3(0.0, 1.6, 6.0)
@export var emission_sweep_deg: float = 45.0
@export var emission_sweep_hz: float = 1.3
## Voix : durée simulée (s) découpée en segments d'humeur / excitation égaux.
@export var voice_seconds: float = 60.0
@export var voice_moods: PackedStringArray = ["calm", "curious", "hunt", "attack", "flee", "pain"]
@export var voice_excitement: PackedFloat32Array = [0.0, 0.3, 0.8, 1.0, 0.6, 0.2]


static func load_shared() -> Resource:
	var r: Resource = load(PATH)
	if r == null:
		push_error("réglages d'audit introuvables : " + PATH)
	return r


## Graines de la ligne de commande (entiers), sinon la liste par défaut.
func seeds_from(args: PackedStringArray) -> PackedInt32Array:
	var out := PackedInt32Array()
	for a: String in args:
		if a.is_valid_int():
			out.append(a.to_int())
	if out.is_empty():
		for i: int in count:
			out.append(first_seed + i)
	return out
