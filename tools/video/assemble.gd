extends SceneTree
## Assemble les images de net_video.gd (JPEG + instants dans frames.json) en vidéo à 30 i/s : chaque
## image de la vidéo montre la dernière image capturée à son instant, avec le sous-titre en cours.
## À lancer avec le Movie Maker (fenêtre) :
##   godot --path . --resolution 1280x720 --write-movie <sortie>.ogv --fixed-fps 30 \
##       -s res://tools/video/assemble.gd -- <dossier_images>

const FPS := 30.0

var _times: Array = []
var _captions: Array = []
var _dir: String
var _rect: TextureRect
var _label: Label
var _frame: int = 0
var _shown: int = -1


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	_dir = args[0] if args.size() > 0 else OS.get_user_data_dir().path_join("video")
	var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(_dir.path_join("frames.json")))
	_times = meta["times"]
	_captions = meta["captions"]
	_rect = TextureRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_rect.stretch_mode = TextureRect.STRETCH_SCALE
	root.add_child(_rect)
	_label = Label.new()
	_label.position = Vector2(24, 660)
	_label.add_theme_font_size_override(&"font_size", 22)
	_label.add_theme_color_override(&"font_outline_color", Color.BLACK)
	_label.add_theme_constant_override(&"outline_size", 6)
	root.add_child(_label)


func _process(_delta: float) -> bool:
	var t: float = _frame / FPS
	if _times.is_empty() or t > float(_times[-1]):
		return true
	var i: int = maxi(_shown, 0)
	while i + 1 < _times.size() and float(_times[i + 1]) <= t:
		i += 1
	if i != _shown:
		_shown = i
		var img := Image.load_from_file(_dir.path_join("f_%05d.jpg" % i))
		_rect.texture = ImageTexture.create_from_image(img)
	var text: String = ""
	for c: Array in _captions:
		if float(c[0]) <= t:
			text = String(c[1])
	_label.text = text
	_frame += 1
	return false
