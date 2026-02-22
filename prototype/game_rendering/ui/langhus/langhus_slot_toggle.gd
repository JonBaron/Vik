extends Control
## Clickable slot that shows a figure texture (defined in scene); click toggles active state.
## When active: figure visible + green production label. Label shows 0 or +X per turn from GameState.

signal toggled(active: bool)

const Resources = preload("res://game_engine/economy/resources.gd")

@onready var _image: TextureRect = $SlotImage
@onready var _resource_label: Label = $ResourceLabel


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if _image:
		_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _resource_label:
		_resource_label.visible = true
		_refresh_production_label()
	gui_input.connect(_on_gui_input)


func _refresh_production_label() -> void:
	if not _resource_label:
		return
	var resource_id: String = Resources.get_resource_id_for_slot_name(name)
	var rt = Resources.get_by_id(resource_id)
	var resource_name: String = rt.name if rt else resource_id
	var amount: int = GameState.get_langhus_slot_production_per_turn(name) if GameState else 0
	if amount > 0:
		_resource_label.text = "+%d %s" % [amount, resource_name]
	else:
		_resource_label.text = "0 %s" % resource_name


func set_active(active: bool) -> void:
	if _image:
		_image.visible = active
	_refresh_production_label()


func _on_gui_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if _image:
		_image.visible = not _image.visible
		toggled.emit(_image.visible)
		get_viewport().set_input_as_handled()
