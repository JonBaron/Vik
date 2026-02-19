extends Control
## Clickable slot that shows a figure texture (defined in scene); click toggles image visibility. No drop zone.

@onready var _image: TextureRect = $SlotImage


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	if _image:
		_image.mouse_filter = Control.MOUSE_FILTER_STOP
	# Click on slot (or image) toggles image visibility
	gui_input.connect(_on_gui_input)


func _on_gui_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if _image:
		_image.visible = not _image.visible
		get_viewport().set_input_as_handled()
