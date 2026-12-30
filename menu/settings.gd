class_name Settings
extends RefCounted
## Réglages du joueur, enregistrés dans user://settings.cfg et appliqués aux bus audio.

enum MicMode { OPEN, PUSH_TO_TALK }

const PATH: String = "user://settings.cfg"

static var mic_mode: MicMode = MicMode.OPEN
## Volumes en dB.
static var master_db: float = 0.0
static var voice_db: float = 0.0
## Voix vers texte (net/voice/text).
static var voice_text: bool = false
## Affiche à l'écran ce qui est reconnu.
static var voice_text_shown: bool = false
static var _loaded: bool = false


static func load_settings(path: String = PATH) -> void:
	_loaded = true
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		apply()
		return
	mic_mode = int(cfg.get_value("voix", "mode_micro", MicMode.OPEN)) as MicMode
	master_db = float(cfg.get_value("audio", "general_db", 0.0))
	voice_db = float(cfg.get_value("voix", "volume_db", 0.0))
	voice_text = bool(cfg.get_value("voix", "texte", false))
	voice_text_shown = bool(cfg.get_value("voix", "texte_affiche", false))
	apply()


static func save_settings(path: String = PATH) -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("voix", "mode_micro", int(mic_mode))
	cfg.set_value("voix", "volume_db", voice_db)
	cfg.set_value("voix", "texte", voice_text)
	cfg.set_value("voix", "texte_affiche", voice_text_shown)
	cfg.set_value("audio", "general_db", master_db)
	cfg.save(path)
	apply()


static func ensure_loaded() -> void:
	if not _loaded:
		load_settings()


static func apply() -> void:
	_set_bus(&"Master", master_db)
	_set_bus(&"Voice", voice_db)


static func _set_bus(bus_name: StringName, db: float) -> void:
	var i: int = AudioServer.get_bus_index(bus_name)
	if i >= 0:
		AudioServer.set_bus_volume_db(i, db)
		AudioServer.set_bus_mute(i, db <= -39.5)
