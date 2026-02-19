extends Control
## Clickable slot that shows a figure texture (defined in scene); click toggles active state.
## When active: figure visible + green "+1 {resource}" label. State is synced with GameState via overlay.

signal toggled(active: bool)

const Resources = preload("res://scripts/game_engine/economy/resources.gd")

@onready var _image: TextureRect = $SlotImage
@onready var _resource_label: Label = $ResourceLabel


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	if _image:
		_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _resource_label:
		var resource_id: String = Resources.get_resource_id_for_slot_name(name)
		var rt = Resources.get_by_id(resource_id)
		_resource_label.text = "+1 %s" % (rt.name if rt else resource_id)
		_resource_label.visible = false
	gui_input.connect(_on_gui_input)


func set_active(active: bool) -> void:
	if _image:
		_image.visible = active
	if _resource_label:
		_resource_label.visible = active


func _on_gui_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if _image:
		_image.visible = not _image.visible
		if _resource_label:
			_resource_label.visible = _image.visible
		toggled.emit(_image.visible)
		get_viewport().set_input_as_handled()
