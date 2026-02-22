extends "res://game_rendering/ui/common/game_modal_overlay.gd"
## Langhus 2D UI overlay. Slot toggles for workers; state synced with GameState.

const ResourceConstants = preload("res://game_engine/economy/resource_constants.gd")

@onready var _artboard: Control = $CenterContainer/MainPanel/ArtboardCenter/Artboard
@onready var _modal_rect: Control = $CenterContainer
@onready var _resources_bar: HBoxContainer = $CenterContainer/MainPanel/ResourcesBar/ResourcesRow
@onready var _idle_workers: Control = $CenterContainer/MainPanel/IdleWorkers


func _ready() -> void:
	super._ready()
	gui_input.connect(_on_root_gui_input)
	GameState.resources_changed.connect(_update_resources_bar)
	call_deferred("_scale_artboard_to_fit")
	call_deferred("_connect_slots_and_sync_state")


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


func _connect_slots_and_sync_state() -> void:
	if not is_instance_valid(_artboard):
		return
	for child in _artboard.get_children():
		if not child.name in ResourceConstants.SLOT_TO_RESOURCE_ID:
			continue
		if child.has_signal("toggled"):
			child.toggled.connect(_on_slot_toggled.bind(child))
		if child.has_method("set_active"):
			child.set_active(GameState.is_langhus_slot_active(child.name))
	_update_resources_bar()
	_update_idle_display()


func _update_resources_bar() -> void:
	if not is_instance_valid(_resources_bar):
		return
	for resource_block in _resources_bar.get_children():
		var resource_id: String = resource_block.name
		var amount_label = resource_block.get_node_or_null("AmountLabel") as Label
		if amount_label:
			amount_label.text = str(GameState.get_resource(resource_id))


func _on_slot_toggled(active: bool, slot_node: Control) -> void:
	var slot_id: String = slot_node.name
	if not GameState.set_langhus_slot_active(slot_id, active):
		if active:
			# At capacity: swap – deactivate random active slot, activate clicked
			var swapped_out: String = GameState.swap_to_langhus_slot(slot_id)
			if swapped_out != "":
				_sync_slot_ui(swapped_out, false)
				_sync_slot_ui(slot_id, true)
				_update_idle_display()
			else:
				if slot_node.has_method("set_active"):
					slot_node.set_active(false)
		else:
			if slot_node.has_method("set_active"):
				slot_node.set_active(false)
	else:
		if slot_node.has_method("set_active"):
			slot_node.set_active(true)
	_update_idle_display()


func _sync_slot_ui(slot_id: String, active: bool) -> void:
	if not is_instance_valid(_artboard):
		return
	var slot_node = _artboard.get_node_or_null(slot_id)
	if slot_node and slot_node.has_method("set_active"):
		slot_node.set_active(active)


func _update_idle_display() -> void:
	if not is_instance_valid(_idle_workers):
		return
	var idle_count: int = GameState.get_langhus_idle_count()
	var idx: int = 0
	for child in _idle_workers.get_children():
		child.visible = idx < idle_count
		idx += 1
