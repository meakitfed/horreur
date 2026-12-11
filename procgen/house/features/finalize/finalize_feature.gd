extends HouseFeature
## Finalisation : zone intérieure (bascule de l'audio intérieur/extérieur), une boîte par pièce
## et par niveau, de la dalle au plafond (escaliers compris).


func id() -> StringName:
	return &"finalize"


func build(ctx: HouseContext, out: Node3D) -> void:
	if Engine.is_editor_hint():
		return
	var zone := Area3D.new()
	zone.name = "IndoorZone"
	zone.monitorable = false
	for fp: FloorPlan in ctx.plan.levels:
		var y0: float = fp.slab_bottom()
		var h: float = fp.ceiling_y() - y0
		for room: HousePlan.Room in fp.rooms:
			var r: Rect2 = room.rect.grow(-0.15)
			var box := BoxShape3D.new()
			box.size = Vector3(r.size.x, h, r.size.y)
			var shape := CollisionShape3D.new()
			shape.shape = box
			shape.position = Vector3(r.get_center().x, y0 + h * 0.5, r.get_center().y)
			zone.add_child(shape)
	zone.body_entered.connect(_on_indoor_changed.bind(true))
	zone.body_exited.connect(_on_indoor_changed.bind(false))
	out.add_child(zone)


static func _on_indoor_changed(body: Node3D, inside: bool) -> void:
	if not body.is_in_group(&"player"):
		return
	IndoorAudio.set_player_indoor(body, inside)
