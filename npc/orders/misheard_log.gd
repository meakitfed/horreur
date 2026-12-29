class_name MisheardLog
extends RefCounted
## Journal local des phrases dites à un PNJ et restées incomprises, pour enrichir ses tournures plus tard.
## Fichier texte sur la machine du joueur (user://), borné, jamais envoyé. NpcListener n'y met que ce que le
## joueur local a dit au PNJ : ni les conversations, ni les paroles des autres.
## Réglages : speech_tuning.tres, groupe « Journal ».

var _path: String
var _max_lines: int
var _lines: PackedStringArray = []
var _loaded: bool = false


func _init(path: String, max_lines: int) -> void:
	_path = path
	_max_lines = maxi(max_lines, 1)


## Une ligne par phrase normalisée, la plus récente en dernier ; une phrase déjà notée n'est pas répétée.
func add(u: Utterance) -> void:
	if u.clean.is_empty():
		return
	_load()
	if _lines.has(u.clean):
		return
	_lines.append(u.clean)
	if _lines.size() > _max_lines:
		_lines = _lines.slice(_lines.size() - _max_lines)
	var file: FileAccess = FileAccess.open(_path, FileAccess.WRITE)
	if file == null:
		return
	for line: String in _lines:
		file.store_line(line)


func _load() -> void:
	if _loaded:
		return
	_loaded = true
	if FileAccess.file_exists(_path):
		_lines = FileAccess.get_file_as_string(_path).split("\n", false)
