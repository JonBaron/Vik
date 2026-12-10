extends "res://game_rendering/ui/common/game_modal_overlay.gd"
## Langhus 2D UI overlay. Slot toggles for workers; state synced with GameState.

const ResourceConstants = preload("res://game_engine/economy/resource_constants.gd")
const Resources = preload("res://game_engine/economy/resources.gd")

@onready var _artboard: Control = $CenterContainer/MainPanel/ArtboardCenter/Artboard
@onready var _modal_rect: Control = $CenterContainer
@onready var _resources_bar: HBoxContainer = $CenterContainer/MainPanel/ResourcesBar/ResourcesRow
@onready var _idle_workers: Control = $CenterContainer/MainPanel/IdleWorkers


var inspected_player_id: String = ""
var read_only: bool = false
var _inspection_label: Label

func _ready() -> void:
	super._ready()
	if inspected_player_id.is_empty() and GameSession.has_human_player():
		inspected_player_id = GameState.get_current_human_player_id()
	var p := GameState.get_player(inspected_player_id)
	read_only = read_only or p == null or not p.is_human or not GameSession.has_human_player()
	_inspection_label = Label.new()
	_inspection_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_inspection_label.add_theme_font_size_override("font_size", 20)
	_inspection_label.position = Vector2(16, 16)
	add_child(_inspection_label)
	GameState.turn_advanced.connect(_on_inspection_turn)
	gui_input.connect(_on_root_gui_input)
	GameState.resources_changed.connect(_update_resources_bar)
	GameState.langhus_slots_changed.connect(_refresh_slots_from_game_state)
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
		if child.has_method("configure_player"):
			child.configure_player(inspected_player_id, read_only)
		if not read_only and child.has_signal("slot_clicked"):
			child.slot_clicked.connect(_on_slot_clicked.bind(child))
	_refresh_slots_from_game_state()
	_update_resources_bar()
	_update_idle_display()


func _update_resources_bar(_resource_id: String = "", _amount: int = 0) -> void:
	if not is_instance_valid(_resources_bar):
		return
	for resource_block in _resources_bar.get_children():
		var resource_id: String = resource_block.name
		var icon = resource_block.get_node_or_null("ResourceIcon") as TextureRect
		var amount_label = resource_block.get_node_or_null("AmountLabel") as Label
		if icon:
			var rt = Resources.get_by_id(resource_id)
			icon.tooltip_text = rt.name if rt else resource_id
		if amount_label:
			var amount: int = GameState.get_player_resource(inspected_player_id, resource_id)
			var production: int = GameState.economy.resource_production(inspected_player_id, resource_id)
			if production > 0:
				amount_label.text = "%d (+%d)" % [amount, production]
			else:
				amount_label.text = str(amount)
	# Refresh slot labels (red when active but missing inputs)
	if is_instance_valid(_artboard):
		for child in _artboard.get_children():
			if child.name in ResourceConstants.SLOT_TO_RESOURCE_ID and child.has_method("set_active"):
				child.set_active(_is_inspected_slot_active(child.name))


func _on_slot_clicked(slot_node: Control) -> void:
	if read_only or not GameSession.has_human_player() or inspected_player_id != GameState.get_current_human_player_id():
		return
	GameState.perform_action(inspected_player_id, "langhus_slot_click", {"slot_id": slot_node.name})


func _refresh_slots_from_game_state() -> void:
	if not is_instance_valid(_artboard):
		return
	for child in _artboard.get_children():
		if not child.name in ResourceConstants.SLOT_TO_RESOURCE_ID:
			continue
		if child.has_method("set_active"):
			child.set_active(_is_inspected_slot_active(child.name))
	_update_resources_bar()
	_update_idle_display()
	_update_inspection_label()


func _update_idle_display() -> void:
	if not is_instance_valid(_idle_workers):
		return
	var idle_count: int = GameState.economy.idle_count(inspected_player_id)
	var idx: int = 0
	for child in _idle_workers.get_children():
		child.visible = idx < idle_count
		idx += 1


func _is_inspected_slot_active(slot_id: String) -> bool:
	var p := GameState.get_player(inspected_player_id)
	return p.is_slot_active(slot_id) if p else false

func _on_inspection_turn(_tick: int, _season: int) -> void:
	_refresh_slots_from_game_state()

func _update_inspection_label() -> void:
	if not is_instance_valid(_inspection_label):
		return
	var p := GameState.get_player(inspected_player_id)
	if p:
		_inspection_label.text = "%s%s | Familier: %d | Skip: %d" % [p.display_name, " (observasjon)" if read_only else "", p.langhus_population, p.ships.size()]
