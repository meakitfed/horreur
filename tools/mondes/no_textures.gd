extends ResourceFormatLoader
## Charge une texture vide à la place de chaque image importée (.ctex) : le calcul des mondes ne
## regarde pas les images, et elles prenaient l'essentiel de sa mémoire et de son démarrage.


func _get_recognized_extensions() -> PackedStringArray:
	return PackedStringArray(["ctex"])


func _handles_type(type: StringName) -> bool:
	return type == &"CompressedTexture2D" or ClassDB.is_parent_class(&"CompressedTexture2D", type)


func _get_resource_type(path: String) -> String:
	return "CompressedTexture2D" if path.get_extension() == "ctex" else ""


func _load(_path: String, _original_path: String, _use_sub_threads: bool, _cache_mode: int) -> Variant:
	return PlaceholderTexture2D.new()
