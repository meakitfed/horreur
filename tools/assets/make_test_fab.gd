extends SceneTree
## Fabrique de faux zips « Megascans » pour essayer import_fab.gd sans rien télécharger :
##   godot --headless --path . -s res://tools/assets/make_test_fab.gd -- <dossier de sortie> [fichier.fbx]
## - test_crate : glTF en centimètres, 2 LOD en nœuds, cartes 2K (normal DirectX, rugosité, AO,
##   hauteur), vignette, json, et deux entrées piégées (chemin « .. », .bat) qui doivent être refusées.
## - test_plaster : surface seule (albédo, normal OpenGL, gloss).
## - test_fbx (si un .fbx est donné) : ce fichier en LOD0 + albédo.

const SIZE := 2048


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		print("usage : -- <dossier de sortie> [fichier.fbx]")
		quit(1)
		return
	var out: String = args[0].replace("\\", "/")
	DirAccess.make_dir_recursive_absolute(out)
	var height: Image = _height()
	var files: Dictionary[String, PackedByteArray] = {
		"tbdpec3r_2K_Albedo.jpg": _color(Color(0.45, 0.3, 0.18)).save_jpg_to_buffer(0.9),
		"tbdpec3r_2K_Normal.jpg": _normal(height, true).save_jpg_to_buffer(0.95),
		"tbdpec3r_2K_Roughness.jpg": _color(Color(0.7, 0.7, 0.7)).save_jpg_to_buffer(0.9),
		"tbdpec3r_2K_AO.jpg": _color(Color(0.9, 0.9, 0.9)).save_jpg_to_buffer(0.9),
		"tbdpec3r_2K_Displacement.png": height.save_png_to_buffer(),
		"tbdpec3r_Preview.png": _color(Color.RED).save_png_to_buffer(),
		"tbdpec3r.json": JSON.stringify({"name": "Old Test Crate", "categories": ["3d", "wood"]}).to_utf8_buffer(),
		"../escape.txt": "ne doit pas sortir".to_utf8_buffer(),
		"run_me.bat": "echo ne doit pas etre extrait".to_utf8_buffer(),
	}
	var gltf: Dictionary = _crate_gltf()
	files["Old_Test_Crate_tbdpec3r.gltf"] = gltf["gltf"]
	files["Old_Test_Crate_tbdpec3r.bin"] = gltf["bin"]
	_zip(out.path_join("Old_Test_Crate_tbdpec3r_2K_GLTF.zip"), files)
	_zip(out.path_join("Test_Plaster_Wall_vkhmfa2_4K_Surface.zip"), {
		"vkhmfa2_4K_BaseColor.png": _color(Color(0.8, 0.78, 0.72), 4096).save_png_to_buffer(),
		"vkhmfa2_4K_NormalGL.png": _normal(height, false).save_png_to_buffer(),
		"vkhmfa2_4K_Gloss.jpg": _color(Color(0.2, 0.2, 0.2)).save_jpg_to_buffer(0.9),
	})
	if args.size() > 1:
		_zip(out.path_join("Test_Fbx_Arms_x8k2pq_FBX.zip"), {
			"Test_Fbx_Arms_LOD0.fbx": FileAccess.get_file_as_bytes(args[1].replace("\\", "/")),
			"Test_Fbx_Arms_1K_Albedo.jpg": _color(Color(0.6, 0.5, 0.4), 1024).save_jpg_to_buffer(0.9),
		})
	print("RÉSULTAT faux zips écrits dans " + out)
	quit(0)


func _zip(path: String, files: Dictionary) -> void:
	var zp := ZIPPacker.new()
	zp.open(path)
	for name: String in files.keys():
		zp.start_file(name)
		zp.write_file(files[name])
		zp.close_file()
	zp.close()


func _color(c: Color, size: int = SIZE) -> Image:
	var img := Image.create(size, size, false, Image.FORMAT_RGB8)
	img.fill(c)
	return img


## Relief : bosses sinusoïdales.
func _height() -> Image:
	var n: int = 512
	var img := Image.create(n, n, false, Image.FORMAT_L8)
	for y: int in n:
		for x: int in n:
			var v: float = 0.5 + 0.25 * sin(x * TAU / 128.0) * sin(y * TAU / 96.0)
			img.set_pixel(x, y, Color(v, v, v))
	img.resize(SIZE, SIZE, Image.INTERPOLATE_BILINEAR)
	return img


## Normal map dérivée de la hauteur, convention OpenGL (vert = +dH/dligne) ou DirectX.
func _normal(height: Image, directx: bool) -> Image:
	var h: Image = height.duplicate()
	h.resize(512, 512, Image.INTERPOLATE_BILINEAR)
	var img := Image.create(512, 512, false, Image.FORMAT_RGB8)
	for y: int in 512:
		for x: int in 512:
			var dx: float = h.get_pixel(mini(x + 1, 511), y).r - h.get_pixel(maxi(x - 1, 0), y).r
			var dy: float = h.get_pixel(x, mini(y + 1, 511)).r - h.get_pixel(x, maxi(y - 1, 0)).r
			var nv := Vector3(-dx * 8.0, dy * 8.0, 1.0).normalized()
			if directx:
				nv.y = -nv.y
			img.set_pixel(x, y, Color(nv.x * 0.5 + 0.5, nv.y * 0.5 + 0.5, nv.z * 0.5 + 0.5))
	img.resize(SIZE, SIZE, Image.INTERPOLATE_BILINEAR)
	return img


## Caisse 40 x 30 x 30 cm (unités en cm) : LOD0 boîte subdivisée, LOD1 boîte simple.
func _crate_gltf() -> Dictionary:
	var root := Node3D.new()
	root.name = "Old_Test_Crate"
	for lod: int in 2:
		var bm := BoxMesh.new()
		bm.size = Vector3(40, 30, 30)
		var sub: int = 30 if lod == 0 else 0
		bm.subdivide_width = sub
		bm.subdivide_height = sub
		bm.subdivide_depth = sub
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, bm.get_mesh_arrays())
		var mi := MeshInstance3D.new()
		mi.name = "Old_Test_Crate_LOD%d" % lod
		mi.mesh = am
		mi.position.y = 15.0
		root.add_child(mi)
	var tmp: String = OS.get_cache_dir().path_join("horreur_fake_crate")
	DirAccess.make_dir_recursive_absolute(tmp)
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	doc.append_from_scene(root, st)
	doc.write_to_filesystem(st, tmp.path_join("crate.gltf"))
	root.free()
	# Le .gltf référence son .bin (nom choisi par l'exporteur) : on le renomme dans le texte.
	var text: String = FileAccess.get_file_as_string(tmp.path_join("crate.gltf"))
	var bin: PackedByteArray = PackedByteArray()
	for f: String in DirAccess.get_files_at(tmp):
		if f.ends_with(".bin"):
			text = text.replace(f, "Old_Test_Crate_tbdpec3r.bin")
			bin = FileAccess.get_file_as_bytes(tmp.path_join(f))
	return {"gltf": text.to_utf8_buffer(), "bin": bin}
