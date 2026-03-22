class_name WorldClickableUtils
extends RefCounted
## Shared 3D click targets for langhus, naust, and ships.

const COLLISION_LAYER_CLICKABLE: int = 2
const CLICKABLE_HINT_NAME: String = "ClickableHint"
const HOVER_SCALE: float = 1.05


static func add_clickable_area(parent: Node3D, box_size: Vector3) -> void:
	var body = StaticBody3D.new()
	body.name = "ClickableArea"
	body.collision_layer = COLLISION_LAYER_CLICKABLE
	body.collision_mask = 0
	var shape = BoxShape3D.new()
	shape.size = box_size
	var col = CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	parent.add_child(body)


static func create_clickable_hint_label() -> Label3D:
	var label = Label3D.new()
	label.name = CLICKABLE_HINT_NAME
	label.text = "?"
	label.font_size = 900
	label.outline_size = 200
	label.modulate = Color(0.3, 0.90, 0.35)
	label.outline_modulate = Color(0.0, 0.0, 0.0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label
