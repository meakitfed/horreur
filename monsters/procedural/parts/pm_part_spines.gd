extends PMPart
## Épines de kératine le long du dos (détail « spikes », groupe « dos » : épines OU plaques) :
## base évasée, corps courbé vers l'arrière, pointe fine ; plus grandes vers les épaules.


func id() -> StringName:
	return &"spines"


func detail() -> StringName:
	return &"spikes"


func group() -> StringName:
	return &"dorsal"


func fits(pl: PMBodyPlanner) -> bool:
	return not pl.spec.spine.is_empty()


func build(pl: PMBodyPlanner, ctx: PMPart.Ctx) -> void:
	var p: PMPhenotype = pl.p
	var spec: PMBodySpec = pl.spec
	var length: float = (TUNING.spine_len_min + TUNING.spine_len_spikes * p.spikes) * p.scale * ctx.scale
	var nb: int = spec.spine.size()
	for si: int in nb:
		var b: int = spec.spine[si]
		var count: int = maxi(1, int(spec.bone_len(b) / (TUNING.spine_spacing * p.scale)))
		for k: int in count:
			var t: float = (float(k) + 0.5) / float(count)
			var along: float = (float(si) + t) / float(nb)
			var sp: Array[Vector3] = spec.surface_point(b, t, ctx.rng.randf_range(-0.2, 0.2), -0.1)
			# Plus grandes vers l'avant du dos (épaules), petites vers la queue.
			var l: float = length * lerpf(0.55, 1.15, along) * jitter(ctx, 0.25)
			var back: Vector3 = -spec.bone_dir(b)
			var dir: Vector3 = (sp[1] + back * 0.45).normalized()
			_spine(pl, b, sp[0], dir, back, l)


static func _spine(pl: PMBodyPlanner, bone: int, base: Vector3, dir: Vector3, back: Vector3, l: float) -> void:
	var bk: Vector3 = perp(dir, back)
	var w: float = l * 0.2
	var pts := PackedVector3Array([base - dir * w * 0.5, base + dir * l * 0.2, base + dir * l * 0.55 + bk * l * 0.08,
			base + dir * l + bk * l * 0.25])
	var radii := PackedFloat32Array([w * 1.4, w * 0.85, w * 0.45, 0.0])
	rigid_tube(pl, bone, pts, radii, pl.horn.lerp(pl.dark, 0.3), pl.horn.darkened(0.35), KERATIN, 6, 2)
