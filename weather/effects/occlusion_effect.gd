extends WeatherEffect
## Occlusion des précipitations par les toits : un GPUParticlesCollisionHeightField3D qui suit la
## caméra enregistre la surface la plus haute vue du ciel (toits, arbres, sol). Les gouttes et
## flocons disparaissent à son contact : rien ne tombe sous un toit, mais une goutte qui passe
## par un trou du toit continue jusqu'au plancher en dessous (le plus haut obstacle à cet endroit).
## Désactivé (aucun coût) quand il ne tombe rien.

## Taille de la zone couverte autour de la caméra (m) ; doit contenir les émetteurs.
const SIZE := Vector3(56.0, 72.0, 56.0)

var heightfield := GPUParticlesCollisionHeightField3D.new()
var _refresh_frames: int = 0


func id() -> StringName:
	return &"occlusion"


func setup() -> void:
	heightfield.name = "RoofOcclusion"
	heightfield.size = SIZE
	# 56 m / 512 : environ 11 cm par texel, assez pour les trous de toit.
	heightfield.resolution = GPUParticlesCollisionHeightField3D.RESOLUTION_512
	heightfield.follow_camera_enabled = true
	heightfield.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED
	# Les visuels météo (gouttes, rideaux) ne sont pas des obstacles.
	heightfield.heightfield_mask = 0xFFFFF & ~VFX_LAYER
	heightfield.visible = false
	add_child(heightfield)
	if not weather.get_tree().node_added.is_connected(_on_node_added):
		weather.get_tree().node_added.connect(_on_node_added)


func apply(state: WeatherPreset, _delta: float) -> void:
	var on: bool = state.rain_intensity > 0.001 or state.snow_intensity > 0.001
	if heightfield.visible != on:
		heightfield.visible = on
		_refresh_frames = 2
	# Le champ ne se redessine que s'il bouge : on le force quelques images après un changement
	# de géométrie (monde régénéré, trou percé...).
	if _refresh_frames > 0:
		_refresh_frames -= 1
		heightfield.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_ALWAYS
	else:
		heightfield.update_mode = GPUParticlesCollisionHeightField3D.UPDATE_MODE_WHEN_MOVED


## Redessine le champ de hauteur aux prochaines images (après un changement de géométrie).
func refresh() -> void:
	_refresh_frames = 3


func _on_node_added(node: Node) -> void:
	# Géométrie ajoutée (génération du monde, maison...) : le champ devra être redessiné.
	if node is GeometryInstance3D and heightfield.visible:
		_refresh_frames = 3
