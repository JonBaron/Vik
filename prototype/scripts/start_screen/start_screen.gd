extends Control
## Start screen / main menu. New Game, Load Game, and dev test buttons.
## Loading progress is integrated; same background image has the loading area.

@onready var background: TextureRect = $Background
@onready var title_label: Label = $TitleLabel
@onready var menu_buttons: Control = $MenuButtons
@onready var new_game_btn: Button = $MenuButtons/NewGameBtn
@onready var load_game_btn: Button = $MenuButtons/LoadGameBtn
@onready var ship_test_btn: Button = $MenuButtons/ShipTestBtn
@onready var figure_test_btn: Button = $MenuButtons/FigureTestBtn
@onready var ship_movement_test_btn: Button = $MenuButtons/ShipMovementTestBtn
@onready var nature_pack_test_btn: Button = $MenuButtons/NaturePackTestBtn
@onready var progress_container: Control = $ProgressContainer
@onready var progress_bar: ProgressBar = $ProgressContainer/ProgressBar
@onready var status_label: Label = $ProgressContainer/StatusLabel


func _ready() -> void:
	_apply_theme()
	new_game_btn.pressed.connect(_on_new_game)
	load_game_btn.pressed.connect(_on_load_game)
	ship_test_btn.pressed.connect(_on_ship_test)
	figure_test_btn.pressed.connect(_on_figure_test)
	ship_movement_test_btn.pressed.connect(_on_ship_movement_test)
	nature_pack_test_btn.pressed.connect(_on_nature_pack_test)
	load_game_btn.disabled = not SaveSystem.save_exists()


func _apply_theme() -> void:
	# Title
	title_label.add_theme_font_size_override("font_size", 86)
	title_label.add_theme_color_override("font_color", Color(0.85, 0.70, 0.40))
	title_label.add_theme_color_override("font_shadow_color", Color(0.1, 0.08, 0.05, 0.8))
	title_label.add_theme_constant_override("shadow_offset_x", 3)
	title_label.add_theme_constant_override("shadow_offset_y", 3)
	title_label.add_theme_color_override("font_outline_color", Color(0.2, 0.15, 0.08))
	title_label.add_theme_constant_override("outline_size", 4)
	# Menu buttons
	for btn in [new_game_btn, load_game_btn, ship_test_btn, figure_test_btn, ship_movement_test_btn, nature_pack_test_btn]:
		_style_menu_button(btn, 26 if btn == new_game_btn or btn == load_game_btn else 20)
	# Dev label (optional)
	var dev_label = $MenuButtons.get_node_or_null("DevLabel")
	if dev_label:
		dev_label.add_theme_font_size_override("font_size", 18)
		dev_label.add_theme_color_override("font_color", Color(0.7, 0.65, 0.5))
	# Progress
	progress_bar.show_percentage = false
	var bg_style = StyleBoxFlat.new()
	bg_style.bg_color = Color(0.12, 0.10, 0.08)
	bg_style.set_corner_radius_all(4)
	bg_style.set_content_margin_all(2)
	progress_bar.add_theme_stylebox_override("background", bg_style)
	var fill_style = StyleBoxFlat.new()
	fill_style.bg_color = Color(1.0, 0.45, 0.15)
	fill_style.set_corner_radius_all(4)
	progress_bar.add_theme_stylebox_override("fill", fill_style)
	status_label.add_theme_font_size_override("font_size", 18)
	status_label.add_theme_color_override("font_color", Color(0.9, 0.85, 0.75))


func _style_menu_button(btn: Button, font_size: int) -> void:
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", Color(0.95, 0.90, 0.75))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.95, 0.80))
	btn.add_theme_color_override("font_pressed_color", Color(0.85, 0.75, 0.55))
	var style_normal = StyleBoxFlat.new()
	style_normal.bg_color = Color(0.35, 0.25, 0.15, 1.0)
	style_normal.border_color = Color(0.7, 0.55, 0.35)
	style_normal.set_border_width_all(3)
	style_normal.set_corner_radius_all(8)
	style_normal.set_content_margin_all(10)
	style_normal.content_margin_left = 20
	style_normal.content_margin_right = 20
	btn.add_theme_stylebox_override("normal", style_normal)
	var style_hover = style_normal.duplicate()
	style_hover.bg_color = Color(0.45, 0.35, 0.20, 1.0)
	style_hover.border_color = Color(0.85, 0.70, 0.45)
	btn.add_theme_stylebox_override("hover", style_hover)
	var style_pressed = style_normal.duplicate()
	style_pressed.bg_color = Color(0.25, 0.18, 0.10, 1.0)
	btn.add_theme_stylebox_override("pressed", style_pressed)


func _set_loading_visible(loading: bool) -> void:
	menu_buttons.visible = not loading
	if loading:
		progress_bar.value = 0.0
		progress_bar.visible = false
		status_label.text = "Laster..."


func _on_new_game() -> void:
	# Grid size for new game
	GameSession.pending_new_game_grid_size = 24
	GameState.pending_action = "new_game"
	_set_loading_visible(true)
	await get_tree().process_frame
	get_tree().change_scene_to_file("res://scenes/world/world.tscn")


func _on_load_game() -> void:
	GameState.pending_action = "load_game"
	_set_loading_visible(true)
	await get_tree().process_frame
	get_tree().change_scene_to_file("res://scenes/world/world.tscn")


func _on_ship_test() -> void:
	get_tree().change_scene_to_file("res://scenes/dev_tools/ship_test.tscn")


func _on_figure_test() -> void:
	get_tree().change_scene_to_file("res://scenes/dev_tools/figure_test.tscn")


func _on_ship_movement_test() -> void:
	get_tree().change_scene_to_file("res://scenes/dev_tools/ship_movement_test.tscn")


func _on_nature_pack_test() -> void:
	get_tree().change_scene_to_file("res://scenes/dev_tools/nature_pack_test.tscn")
