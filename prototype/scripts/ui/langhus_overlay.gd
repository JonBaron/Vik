extends "res://scripts/ui/game_modal_overlay.gd"
## Langhus 2D UI overlay. Slot toggles for workers; no drag-and-drop.

@onready var _artboard: Control = $CenterContainer/MainPanel/ArtboardCenter/Artboard
@onready var _modal_rect: Control = $CenterContainer


func _ready() -> void:
	super._ready()
	gui_input.connect(_on_root_gui_input)
	call_deferred("_scale_artboard_to_fit")


func _on_root_gui_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if not is_instance_valid(_modal_rect) or not _modal_rect.is_inside_tree():
		return
	var r: Rect2 = _modal_rect.get_global_rect()
	if not r.has_point(event.global_position):
		closed.emit()
		get_viewport().set_input_as_handled()


const MAX_ARTBOARD_VIEW_FRACTION := 1.0
const ARTBOARD_BASE_SIZE := Vector2(2048, 1117)


func _scale_artboard_to_fit() -> void:
	if not is_instance_valid(_artboard):
		return
	var content: Control = _artboard.get_parent_control()
	if not is_instance_valid(content):
		return
	var view_size: Vector2 = content.size
	if view_size.x <= 0 or view_size.y <= 0:
		return
	var scale_x: float = view_size.x / ARTBOARD_BASE_SIZE.x
	var scale_y: float = view_size.y / ARTBOARD_BASE_SIZE.y
	var fit_scale: float = minf(scale_x, scale_y) * MAX_ARTBOARD_VIEW_FRACTION
	var fitted_size: Vector2 = ARTBOARD_BASE_SIZE * fit_scale
	_artboard.custom_minimum_size = fitted_size
	_artboard.scale = Vector2.ONE
