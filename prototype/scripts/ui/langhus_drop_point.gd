extends Control
## Drop point for Langhus overlay. Accepts figure drag payload; position is read from node in editor.

@export var id: String = ""
@export var snap_offset: Vector2 = Vector2(0, 20)

## Set by langhus_overlay: callable (point_id: String) -> bool, returns true if this point is free for a figure.
var is_available_callback: Callable = Callable()


func _get_configuration_warnings() -> PackedStringArray:
	var w: PackedStringArray = []
	if id.is_empty():
		w.append("id should be set (e.g. IDLE, SLOT_1)")
	return w


func can_drop_data(_position: Vector2, data: Variant) -> bool:
	if typeof(data) != TYPE_DICTIONARY:
		return false
	if data.get("type", "") != "figure":
		return false
	if not data.has("figure_id"):
		return false
	# IDLE can accept multiple figures; other points only if available
	if id == "IDLE":
		return true
	if is_available_callback.is_valid():
		return is_available_callback.call(id)
	return true


func drop_data(_position: Vector2, data: Variant) -> void:
	if typeof(data) != TYPE_DICTIONARY:
		return
	if data.get("type", "") != "figure" or not data.has("figure_id"):
		return
	# Overlay handles state and moving the figure; emit or call parent
	var overlay = _get_langhus_overlay()
	if overlay and overlay.has_method("_on_langhus_figure_dropped"):
		overlay._on_langhus_figure_dropped(self, data["figure_id"])


func _get_langhus_overlay() -> Node:
	var n: Node = get_parent()
	while n:
		if n.get_script() and n.get_script().resource_path.get_file() == "langhus_overlay.gd":
			return n
		n = n.get_parent()
	return null
