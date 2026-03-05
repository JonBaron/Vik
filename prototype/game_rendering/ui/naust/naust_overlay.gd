extends "res://game_rendering/ui/common/game_modal_overlay.gd"
## Naust (boathouse) UI overlay. Ship size selection, resource display, build ship button.
## Spawns ships via GameState.request_ship_spawn like game_ai.

const BuildingConstants = preload("res://game_engine/buildings/building_constants.gd")
const Resources = preload("res://game_engine/economy/resources.gd")

const SHIP_RESOURCES: Array[String] = ["planks", "iron", "ship_parts", "cloth"]
const ROM_MIN: int = 2
const ROM_MAX: int = 8

@onready var _modal_rect: Control = $CenterContainer
@onready var _resources_bar: HBoxContainer = $CenterContainer/MainPanel/ResourcesBar/ResourcesRow
@onready var _size_minus_btn: Button = $CenterContainer/MainPanel/ShipSizePanel/SizeMinusBtn
@onready var _size_plus_btn: Button = $CenterContainer/MainPanel/ShipSizePanel/SizePlusBtn
@onready var _size_label: Label = $CenterContainer/MainPanel/ShipSizePanel/SizeLabel
@onready var _build_btn: Button = $CenterContainer/MainPanel/BuildShipBtn

var _selected_rom: int = 2


func _ready() -> void:
	super._ready()
	gui_input.connect(_on_root_gui_input)
	GameState.resources_changed.connect(_update_display)
	_size_minus_btn.pressed.connect(_on_size_minus)
	_size_plus_btn.pressed.connect(_on_size_plus)
	_build_btn.pressed.connect(_on_build_ship)
	call_deferred("_update_display")


func _on_root_gui_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if not is_instance_valid(_modal_rect) or not _modal_rect.is_inside_tree():
		return
	var r: Rect2 = _modal_rect.get_global_rect()
	if not r.has_point(event.global_position):
		closed.emit()
		get_viewport().set_input_as_handled()


func _on_size_minus() -> void:
	_selected_rom = maxi(ROM_MIN, _selected_rom - 1)
	_update_display()


func _on_size_plus() -> void:
	_selected_rom = mini(ROM_MAX, _selected_rom + 1)
	_update_display()


func _update_display() -> void:
	if not is_instance_valid(_size_label):
		return
	_size_label.text = BuildingConstants.get_ship_type_name(_selected_rom)
	_size_minus_btn.disabled = _selected_rom <= ROM_MIN
	_size_plus_btn.disabled = _selected_rom >= ROM_MAX

	var cost: Dictionary = BuildingConstants.get_ship_cost(_selected_rom, true)
	var player_id: String = GameState.get_current_human_player_id()
	var res: Dictionary = GameState.get_player(player_id).get("resources", {})

	var can_afford: bool = true
	for resource_block in _resources_bar.get_children():
		var resource_id: String = resource_block.name
		if resource_id not in SHIP_RESOURCES:
			continue
		var icon = resource_block.get_node_or_null("ResourceIcon") as TextureRect
		var amount_label = resource_block.get_node_or_null("AmountLabel") as Label
		if icon:
			var rt = Resources.get_by_id(resource_id)
			icon.tooltip_text = rt.name if rt else resource_id
		if amount_label:
			var have: int = res.get(resource_id, 0)
			var need: int = cost.get(resource_id, 0)
			amount_label.text = "%d / %d" % [have, need]
			if have < need:
				can_afford = false
				amount_label.add_theme_color_override("font_color", Color(1.0, 0.5, 0.5))
			else:
				amount_label.remove_theme_color_override("font_color")

	_build_btn.disabled = not can_afford


func _on_build_ship() -> void:
	var player_id: String = GameState.get_current_human_player_id()
	var res: Dictionary = GameState.get_player(player_id).get("resources", {})
	if BuildingConstants.max_affordable_rom(res, true) < _selected_rom:
		return
	var cost: Dictionary = BuildingConstants.get_ship_cost(_selected_rom, true)
	for rid in cost:
		GameState.remove_player_resource(player_id, rid, cost[rid])
	var human_idx: int = 0
	for i in range(GameSession.players.size()):
		if GameSession.players[i].get("is_human", false):
			human_idx = i
			break
	GameState.request_ship_spawn.emit(human_idx, _selected_rom)
	closed.emit()
