class_name SurvivalTuning
extends Resource
## Règles et valeurs de réglage de la survie (survival/data/tuning.tres). Aucune valeur de jeu en dur
## ailleurs : tout script de survival/ lit ici (SurvivalRegistry.tuning()).

@export_group("Partie")
## Jours à survivre ; victoire à la fin du jour X.
@export var days_to_survive: int = 7
@export var night_seconds: float = 600.0
@export var day_seconds: float = 180.0
## Aube et crépuscule : alerte avant le changement (s).
@export var dawn_warning_seconds: float = 30.0
## Mort : spectateur jusqu'à la fin ; défaite si tous morts.
@export var revive_enabled: bool = false
## Hôte : l'horloge est rediffusée aux clients toutes les N s (en plus de chaque changement de phase).
@export var clock_sync_seconds: float = 5.0
## Spectateur : distance de la caméra derrière le coéquipier suivi (m).
@export var spectator_distance: float = 2.6

@export_group("Soleil et abri")
## Dégâts du soleil hors abri validé (PV/s).
@export var sun_dps_outside: float = 5.0
## Dégâts du soleil sous un toit non validé (PV/s).
@export var sun_dps_roofed: float = 1.0
## Effet appliqué dehors quand le soleil est levé (éblouissement).
@export var sun_glare_effect: StringName = &"ebloui"
## Contrôle du niveau de protection de chaque joueur (s).
@export var shelter_check_seconds: float = 0.25
## Pose d'une barricade sur la porte d'entrée (s).
@export var barricade_seconds: float = 5.0
## Retrait d'une barricade, de l'intérieur (s) ; l'objet revient dans l'inventaire.
@export var unbarricade_seconds: float = 2.0
## Distance maximale (m) entre le joueur et la porte qu'il barricade (vérifiée par l'hôte).
@export var barricade_range: float = 3.0

@export_group("Statistiques")
@export var max_health: float = 100.0
@export var max_satiety: float = 100.0
@export var max_fatigue: float = 100.0
## Endurance maximale (multipliée par la stat stamina_max).
@export var max_stamina: float = 100.0
## Endurance consommée par seconde de course.
@export var sprint_stamina_per_s: float = 14.0
## Endurance regagnée par seconde (× stamina_regen), après regen_delay sans courir.
@export var stamina_regen_per_s: float = 10.0
@export var stamina_regen_delay: float = 1.0
## À bout de souffle : plus de course jusqu'à retrouver cette fraction d'endurance.
@export_range(0.0, 1.0) var stamina_recover_fraction: float = 0.3

@export_group("Faim et fatigue")
## Satiété perdue par minute (100 -> 0 en ~2 nuits).
@export var hunger_per_min: float = 4.0
## À satiété 0 : perte de PV par seconde et multiplicateur de fatigue.
@export var starving_dps: float = 0.2
@export var starving_fatigue_mul: float = 2.0
## Fatigue gagnée par minute en courant et la nuit.
@export var fatigue_sprint_per_min: float = 6.0
@export var fatigue_night_per_min: float = 2.0
## Fatigue perdue par minute au repos (immobile/accroupi) dans l'abri le jour.
@export var rest_per_min: float = 10.0
## Repos : vitesse horizontale maximale (m/s) pour être « immobile » (ou accroupi).
@export var rest_max_speed: float = 0.3
## Fatigue au maximum : effet d'épuisement, retiré sous cette fraction du maximum.
@export var exhaustion_effect: StringName = &"epuisement"
@export_range(0.0, 1.0) var exhaustion_recover_fraction: float = 0.6

@export_group("Jour (rendu)")
## Lumière du jour aux 30 s d'alerte de l'aube (0..1 ; 1 = plein soleil) : le ciel blanchit.
@export_range(0.0, 1.0) var dawn_glow: float = 0.3
## Montée au plein soleil au lever, et descente à la tombée de la nuit (s).
@export var daylight_ramp_seconds: float = 6.0
## Soleil (la lumière directionnelle de la lune, réorientée) : énergie et hauteur (degrés).
@export var day_sun_energy: float = 9.0
@export var day_sun_elevation_deg: float = 28.0
## Ciel et ambiance en plein jour.
@export var day_sky_energy: float = 3.0
@export var day_ambient_energy: float = 0.8
## Exposition : dehors (aveuglant) et dans une maison (l'œil s'adapte, l'extérieur brûle).
@export var day_exposure: float = 2.6
@export var day_indoor_exposure: float = 1.25
## Plein jour : énergie des rayons dans la brume, halo (intensité, bloom), saturation.
@export var day_fog_energy: float = 3.0
@export var day_glow_intensity: float = 1.3
@export var day_glow_bloom: float = 0.3
@export var day_saturation: float = 0.3
## Adaptation de l'œil en entrant / sortant d'une maison (1/s).
@export var day_adapt_speed: float = 1.5

@export_group("Objets et maladies")
## Durée d'une prise (manger, avaler, injecter) ; interrompue si l'objet en main change (s).
@export var eat_seconds: float = 1.5
@export var inventory_slots: int = 8
@export var loot_respawn: bool = false
## Lâcher un objet au sol, ramassable par tous.
@export var drop_enabled: bool = true
## Distance maximale (m) entre le joueur et l'objet qu'il ramasse (vérifiée par l'hôte).
@export var pickup_range: float = 3.5
## Distance (m) devant le joueur où tombe un objet lâché.
@export var drop_distance: float = 0.7
@export var contagion_enabled: bool = false
## Le joueur voit-il les maladies d'un aliment (sinon seulement « cru / cuit »).
@export var show_food_diseases: bool = false
## Pilules : couleur -> effets mélangée par la graine.
@export var shuffle_pill_colors: bool = false
## Monstres tuables par les armes (sinon étourdis / repoussés).
@export var monsters_killable: bool = false
## PV d'un monstre quand monsters_killable (les dégâts viennent de WeaponComponent.damage).
@export var monster_health: float = 100.0
## Hôte : écart maximal (m) entre l'origine de la visée envoyée par un client et sa tête vue par
## l'hôte ; au-delà, l'hôte vise lui-même (caméra du joueur).
@export var weapon_aim_slack: float = 2.5

@export_group("Directeur d'événements")
## Hôte : le directeur réévalue la situation toutes les N s.
@export var director_tick_seconds: float = 2.0
## Pas d'événement pendant les N premières secondes de la première nuit.
@export var director_grace_seconds: float = 60.0
## Budget d'intensité gagné par minute : base + par jour au-delà du premier ; plafond du budget.
## Chaque événement coûte son `cost` : plus de budget = événements plus nombreux et plus lourds.
@export var director_budget_per_min: float = 1.0
@export var director_budget_per_min_per_day: float = 0.6
@export var director_budget_max: float = 12.0
## Journal de débogage du directeur (print court à chaque événement).
@export var director_log: bool = false
## Monstres procéduraux en partie : apparitions ambiantes ET événements qui en font apparaître.
## Coupés pour l'instant : seul le Grand Maigre rôde.
@export var proc_monsters_enabled: bool = false
## Apparitions ambiantes de monstres procéduraux (PMSpawner, piloté par le directeur) : intervalle
## au jour 1 (s), multiplié par ce facteur chaque jour, plancher ; aussi le jour (soleil levé) ?
@export var ambient_spawn_seconds: float = 30.0
@export var ambient_spawn_day_mul: float = 0.88
@export var ambient_spawn_min_seconds: float = 12.0
@export var ambient_spawn_in_daylight: bool = false

@export_group("Interface")
## Joueur local : contrôle de la maison où il se trouve (message d'entrée, statut d'abri, rendu) (s).
@export var local_house_check_seconds: float = 0.5
## Notifications courtes : durée d'affichage (s), fondu (s) et nombre maximal à l'écran.
@export var notify_seconds: float = 3.0
@export var notify_fade_seconds: float = 0.6
@export var notify_max: int = 3
## Alerte de changement de phase (aube, jour, crépuscule, nuit) : durée (s).
@export var phase_alert_seconds: float = 6.0
## Indicateurs d'état : opacité au repos, puis pleine opacité pendant N s après un changement,
## ou en permanence sous la fraction « basse » (rouge).
@export_range(0.0, 1.0) var hud_idle_alpha: float = 0.35
@export var hud_wake_seconds: float = 3.0
@export_range(0.0, 1.0) var hud_low_fraction: float = 0.25
## Variation (en points) d'une valeur vitale qui réveille les indicateurs.
@export var hud_wake_delta: float = 2.0

@export_group("Rendu et réseau")
## Profil de perception envoyé au propriétaire au plus N fois par seconde.
@export var profile_send_hz: float = 4.0
## Lissage du rendu vers le profil reçu (1/s).
@export var perception_smoothing: float = 4.0
## Ouïe étouffée : fréquence de coupure à hearing_muffle = 1 (Hz) et baisse de volume (dB).
@export var muffle_min_cutoff_hz: float = 450.0
@export var muffle_volume_db: float = -10.0
## Acouphène : fréquence (Hz) et volume à hearing_ring = 1 (dB).
@export var ring_frequency_hz: float = 5200.0
@export var ring_volume_db: float = -14.0
