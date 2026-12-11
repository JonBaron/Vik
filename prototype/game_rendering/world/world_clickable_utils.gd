class_name WorldClickableUtils
extends RefCounted
## Shared 3D click targets for langhus, naust, and ships.

const COLLISION_LAYER_CLICKABLE: int = 2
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

