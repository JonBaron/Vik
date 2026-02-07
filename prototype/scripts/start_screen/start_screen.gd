extends Control
## Start screen / main menu. New Game, Load Game, and dev test buttons.

var new_game_btn: Button
var load_game_btn: Button
var ship_test_btn: Button
var figure_test_btn: Button


func _ready() -> void:
	_setup_background()
	_setup_title()
	_setup_buttons()


func _setup_background() -> void:
	var bg_texture = _load_image_texture("res://assets/ui/loading_screen.jpg")
	if not bg_texture:
		bg_texture = _load_image_texture("res://assets/ui/loading_screen.png")
	if bg_texture:
		var tex_rect = TextureRect.new()
		tex_rect.name = "Background"
		tex_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		tex_rect.texture = bg_texture
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_SCALE
		add_child(tex_rect)
		move_child(tex_rect, 0)
	else:
		modulate = Color(0.1, 0.1, 0.15)


func _load_image_texture(path: String) -> ImageTexture:
	var abs_path = ProjectSettings.globalize_path(path)
	var image = Image.new()
	var err = image.load(abs_path)
	if err != OK:
		return null
	return ImageTexture.create_from_image(image)


func _setup_title() -> void:
	var title = Label.new()
	title.name = "TitleLabel"
	title.text = "FJORDS & SHIPS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 86)
	title.add_theme_color_override("font_color", Color(0.85, 0.70, 0.40))
	title.add_theme_color_override("font_shadow_color", Color(0.1, 0.08, 0.05, 0.8))
	title.add_theme_constant_override("shadow_offset_x", 3)
	title.add_theme_constant_override("shadow_offset_y", 3)
	title.add_theme_color_override("font_outline_color", Color(0.2, 0.15, 0.08))
	title.add_theme_constant_override("outline_size", 4)
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.offset_top = 80
	title.offset_bottom = 180
	add_child(title)


func _setup_buttons() -> void:
	var center = CenterContainer.new()
	center.name = "ButtonCenter"
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.offset_top = 200
	center.offset_bottom = -200
	var vbox = VBoxContainer.new()
	vbox.name = "ButtonBox"
	vbox.add_theme_constant_override("separation", 16)
	center.add_child(vbox)
	add_child(center)

	new_game_btn = _make_menu_button("Nytt spill", 220, 55, 26)
	new_game_btn.pressed.connect(_on_new_game)
	vbox.add_child(new_game_btn)

	load_game_btn = _make_menu_button("Last spill", 220, 55, 26)
	load_game_btn.pressed.connect(_on_load_game)
	load_game_btn.disabled = not SaveSystem.save_exists()
	vbox.add_child(load_game_btn)

	var dev_label = Label.new()
	dev_label.text = "Dev"
	dev_label.add_theme_font_size_override("font_size", 18)
	dev_label.add_theme_color_override("font_color", Color(0.7, 0.65, 0.5))
	vbox.add_child(dev_label)

	ship_test_btn = _make_menu_button("Skipstest", 160, 45, 20)
	ship_test_btn.pressed.connect(_on_ship_test)
	vbox.add_child(ship_test_btn)

	figure_test_btn = _make_menu_button("Figurtest", 160, 45, 20)
	figure_test_btn.pressed.connect(_on_figure_test)
	vbox.add_child(figure_test_btn)


func _make_menu_button(text: String, min_w: int, min_h: int, font_size: int) -> Button:
	var btn = Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(min_w, min_h)
	btn.add_theme_font_size_override("font_size", font_size)
	btn.add_theme_color_override("font_color", Color(0.95, 0.90, 0.75))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.95, 0.80))
	btn.add_theme_color_override("font_pressed_color", Color(0.85, 0.75, 0.55))
	var style_normal = StyleBoxFlat.new()
	style_normal.bg_color = Color(0.35, 0.25, 0.15, 0.9)
	style_normal.border_color = Color(0.7, 0.55, 0.35)
	style_normal.set_border_width_all(3)
	style_normal.set_corner_radius_all(8)
	style_normal.content_margin_left = 20
	style_normal.content_margin_right = 20
	style_normal.content_margin_top = 10
	style_normal.content_margin_bottom = 10
	btn.add_theme_stylebox_override("normal", style_normal)
	var style_hover = style_normal.duplicate()
	style_hover.bg_color = Color(0.45, 0.35, 0.20, 0.95)
	style_hover.border_color = Color(0.85, 0.70, 0.45)
	btn.add_theme_stylebox_override("hover", style_hover)
	var style_pressed = style_normal.duplicate()
	style_pressed.bg_color = Color(0.25, 0.18, 0.10, 0.95)
	btn.add_theme_stylebox_override("pressed", style_pressed)
	return btn


func _on_new_game() -> void:
	GameState.pending_action = "new_game"
	get_tree().change_scene_to_file("res://scenes/loading/loading_screen.tscn")


func _on_load_game() -> void:
	GameState.pending_action = "load_game"
	get_tree().change_scene_to_file("res://scenes/loading/loading_screen.tscn")


func _on_ship_test() -> void:
	get_tree().change_scene_to_file("res://scenes/dev_tools/ship_test.tscn")


func _on_figure_test() -> void:
	get_tree().change_scene_to_file("res://scenes/dev_tools/figure_test.tscn")
