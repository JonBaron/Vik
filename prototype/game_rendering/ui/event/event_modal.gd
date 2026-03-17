extends "res://game_rendering/ui/common/game_modal_overlay.gd"
## Event modal: title, body text, event illustration, Yes/No buttons. Closes only when Yes or No is pressed.

signal yes_pressed()
signal no_pressed()

const EVENT_TEXTURES := {
	"Trade": preload("res://game_rendering/ui/event/assets/event_trade.tres"),
	"WorkSeekers": preload("res://game_rendering/ui/event/assets/event_work_seekers.tres"),
	"Raiders": preload("res://game_rendering/ui/event/assets/event_raiders.tres"),
	"GameOverNoFood": preload("res://game_rendering/ui/event/assets/event_game_over_no_food.tres"),
}

@onready var _title_label: Label = $CenterContainer/MainPanel/EventIllustration/TitleLabel
@onready var _body_label: Label = $CenterContainer/MainPanel/BodyLabel
@onready var _event_illustration: TextureRect = $CenterContainer/MainPanel/EventIllustration
@onready var _yes_button: Button = $CenterContainer/MainPanel/ButtonsContainer/YesButton
@onready var _no_button: Button = $CenterContainer/MainPanel/ButtonsContainer/NoButton


func _ready() -> void:
	super._ready()
	# Close only via Yes/No: disable ESC, overlay click, and X button
	if _modal_overlay and _modal_overlay.gui_input.is_connected(_on_modal_overlay_gui_input):
		_modal_overlay.gui_input.disconnect(_on_modal_overlay_gui_input)
	if _close_button:
		if _close_button.pressed.is_connected(_on_close_pressed):
			_close_button.pressed.disconnect(_on_close_pressed)
		_close_button.visible = false

	if _yes_button:
		_yes_button.pressed.connect(_on_yes_pressed)
	if _no_button:
		_no_button.pressed.connect(_on_no_pressed)


func _input(event: InputEvent) -> void:
	# ESC must not close this modal; consume ui_cancel only
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
	# Y/N keyboard shortcuts for quick event resolution
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_Y:
			_on_yes_pressed()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_N:
			_on_no_pressed()
			get_viewport().set_input_as_handled()


func _on_yes_pressed() -> void:
	yes_pressed.emit()
	close()


func _on_no_pressed() -> void:
	no_pressed.emit()
	close()


func set_title(text: String) -> void:
	if _title_label:
		_title_label.text = text


func set_body(text: String) -> void:
	if _body_label:
		_body_label.text = text


func set_event_type(event_type: String) -> void:
	var tex = EVENT_TEXTURES.get(event_type, EVENT_TEXTURES["Trade"])
	if _event_illustration:
		_event_illustration.texture = tex
