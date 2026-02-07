extends Control
## Base for in-game modal overlay UI. Standard size (1280x850), close button, overlay click, ESC.
## Subscenes extend this scene and put content under CenterContainer/MainPanel/Content.

signal closed()

@onready var _modal_overlay: ColorRect = $ModalOverlay
@onready var _close_button: Button = $CenterContainer/MainPanel/CloseButton


func _ready() -> void:
	_close_button.pressed.connect(_on_close_pressed)
	_modal_overlay.gui_input.connect(_on_modal_overlay_gui_input)


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		closed.emit()
		get_viewport().set_input_as_handled()


func _on_close_pressed() -> void:
	closed.emit()


func _on_modal_overlay_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		closed.emit()


## Call from outside to request close (also emits closed).
func close() -> void:
	closed.emit()
