extends Control
## Single draggable figure in Langhus overlay. 2D sprite (man1f.png); payload type "figure", figure_id.

var _figure_id: int = 0
var _overlay: Control = null


func set_figure_id(id: int) -> void:
	_figure_id = id


func get_figure_id() -> int:
	return _figure_id


func set_overlay(overlay: Control) -> void:
	_overlay = overlay


func _get_drag_data(_position: Vector2) -> Variant:
	return { "type": "figure", "figure_id": _figure_id }
