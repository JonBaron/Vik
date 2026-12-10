extends Control
## Clickable slot. Displays state from GameState only. On click, emits slot_clicked – game engine handles logic.
## Red text when slot is active but lacks input resources (no production).

signal slot_clicked

var inspected_player_id: String = ""
var read_only: bool = false

const Resources = preload("res://game_engine/economy/resources.gd")
const ResourceConstants = preload("res://game_engine/economy/resource_constants.gd")

@onready var _image: TextureRect = $SlotImage
@onready var _resource_label: Label = $ResourceLabel


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_ARROW if read_only else Control.CURSOR_POINTING_HAND
	if _image:
		_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _resource_label:
		_resource_label.visible = true
		_refresh_production_label()
	gui_input.connect(_on_gui_input)


func _refresh_production_label() -> void:
	if not _resource_label or not GameState:
		return
	var resource_id: String = Resources.get_resource_id_for_slot_name(name)
	var rt = Resources.get_by_id(resource_id)
	var resource_name: String = rt.name if rt else resource_id
	var p := GameState.get_player(inspected_player_id)
	var amount: int = GameState.economy.slot_production(inspected_player_id, name)
	var active: bool = p.is_slot_active(name) if p else false
	var missing_inputs: bool = active and amount == 0 and ResourceConstants.SLOT_INPUT.has(name)
	if amount > 0:
		_resource_label.text = "+%d %s" % [amount, resource_name]
		_resource_label.add_theme_color_override("font_color", Color.WHITE)
	elif missing_inputs:
		_resource_label.text = "0 %s (mangler råvarer)" % resource_name
		_resource_label.add_theme_color_override("font_color", Color(1.0, 0.3, 0.3))
	else:
		_resource_label.text = "0 %s" % resource_name
		_resource_label.add_theme_color_override("font_color", Color.WHITE)


func set_active(active: bool) -> void:
	if _image:
		_image.visible = active
	_refresh_production_label()


func _on_gui_input(event: InputEvent) -> void:
	if read_only:
		return
	if not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	slot_clicked.emit()
	get_viewport().set_input_as_handled()


func configure_player(player_id: String, observer: bool) -> void:
	inspected_player_id = player_id
	read_only = observer
	mouse_default_cursor_shape = Control.CURSOR_ARROW if read_only else Control.CURSOR_POINTING_HAND
	_refresh_production_label()
