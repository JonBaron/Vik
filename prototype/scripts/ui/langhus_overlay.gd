extends "res://scripts/ui/game_modal_overlay.gd"
## Langhus 2D UI overlay. Editor-driven drop points; 4 draggable figure sprites; state figure_id <-> point_id.

const LANGHUS_FIGURE_SCENE := preload("res://scenes/ui/langhus_figure.tscn")
const FIGURE_COUNT := 4

# State: figure_id (int 0..3) -> drop point id (String)
var _figure_to_point: Dictionary = {}
# State: point_id (String) -> figure_id (int). IDLE can have multiple; we store first or use array later.
var _point_to_figure: Dictionary = {}

@onready var _artboard: Control = $CenterContainer/MainPanel/Content/ArtboardCenter/Artboard
@onready var _drop_points_container: Control = $CenterContainer/MainPanel/Content/ArtboardCenter/Artboard/DropPoints
@onready var _figures_layer: Control = $CenterContainer/MainPanel/Content/ArtboardCenter/Artboard/FiguresLayer
@onready var _modal_rect: Control = $CenterContainer


func _ready() -> void:
	gui_input.connect(_on_root_gui_input)
	_setup_drop_point_callbacks()
	_spawn_figures()
	_update_figure_positions_from_state()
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


## Max fraction of content area the artboard uses (0.0-1.0). 1.0 = whole image visible in MainPanel.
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


func _setup_drop_point_callbacks() -> void:
	for child in _drop_points_container.get_children():
		if child.get_script() and child.get_script().resource_path.get_file() == "langhus_drop_point.gd":
			child.is_available_callback = _is_point_available


func _is_point_available(point_id: String) -> bool:
	if point_id == "IDLE":
		return true
	return _point_to_figure.get(point_id, -1) < 0


func _spawn_figures() -> void:
	var idle_point: Control = _get_drop_point_by_id("IDLE")
	if not idle_point:
		push_warning("Langhus: No drop point with id IDLE found.")
		return
	var base_pos: Vector2 = idle_point.position
	for i in range(FIGURE_COUNT):
		var fig: Control = LANGHUS_FIGURE_SCENE.instantiate()
		fig.set_figure_id(i)
		fig.set_overlay(self)
		_figures_layer.add_child(fig)
		_figure_to_point[i] = "IDLE"
		var offset_x: float = (i % 2) * (fig.custom_minimum_size.x + 8.0)
		var offset_y: float = (i >> 1) * (fig.custom_minimum_size.y + 4.0)
		fig.position = base_pos + Vector2(offset_x, offset_y)
	# IDLE can hold multiple figures; we do not set _point_to_figure["IDLE"] so _is_point_available("IDLE") is not used for capacity.


func _get_drop_point_by_id(point_id: String) -> Control:
	for child in _drop_points_container.get_children():
		if child.get("id") == point_id:
			return child
	return null


func _update_figure_positions_from_state() -> void:
	var point_figures: Dictionary = {}
	for fig_id in _figure_to_point:
		var pt_id: String = _figure_to_point[fig_id]
		if not point_figures.has(pt_id):
			point_figures[pt_id] = []
		point_figures[pt_id].append(fig_id)
	for fig in _figures_layer.get_children():
		if not fig.has_method("get_figure_id"):
			continue
		var fig_id: int = fig.get_figure_id()
		var pt_id: String = _figure_to_point.get(fig_id, "IDLE")
		var dp: Control = _get_drop_point_by_id(pt_id)
		if not dp:
			continue
		var drop_script = dp.get_script()
		var snap_off: Vector2 = dp.snap_offset if drop_script and "snap_offset" in dp else Vector2(0, 20)
		var target_pos: Vector2 = dp.position + snap_off
		if pt_id == "IDLE":
			var idx: int = point_figures["IDLE"].find(fig_id) if point_figures.has("IDLE") else 0
			target_pos.x += (idx % 2) * (fig.custom_minimum_size.x + 8.0)
			target_pos.y += (idx >> 1) * (fig.custom_minimum_size.y + 4.0)
		fig.position = target_pos


func _on_langhus_figure_dropped(drop_point: Control, figure_id: int) -> void:
	var point_id: String = drop_point.id
	var old_point_id: String = _figure_to_point.get(figure_id, "")
	_point_to_figure.erase(old_point_id)
	_figure_to_point[figure_id] = point_id
	if point_id != "IDLE":
		_point_to_figure[point_id] = figure_id
	var snap_off: Vector2 = drop_point.snap_offset
	var target_pos: Vector2 = drop_point.position + snap_off
	if point_id == "IDLE":
		var idle_pos: Vector2 = drop_point.position
		var idx: int = 0
		for i in range(FIGURE_COUNT):
			if _figure_to_point.get(i, "") == "IDLE":
				if i == figure_id:
					break
				idx += 1
		target_pos = idle_pos + Vector2((idx % 2) * 48.0, (idx >> 1) * 52.0)
	var fig: Control = _get_figure_by_id(figure_id)
	if fig:
		fig.position = target_pos


func _get_figure_by_id(figure_id: int) -> Control:
	for fig in _figures_layer.get_children():
		if fig.has_method("get_figure_id") and fig.get_figure_id() == figure_id:
			return fig
	return null
