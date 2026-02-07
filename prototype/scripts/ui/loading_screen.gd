extends TextureRect
## Loading screen with progress bar

var progress_bar: ProgressBar
var status_label: Label
var new_game_btn: Button
var ship_test_btn: Button
var figure_test_btn: Button
var langhus_btn: Button
var progress_container: Control
var title_label: Label

signal loading_complete
signal new_game_requested
signal langhus_requested


func _ready() -> void:
	# Use scene-assigned texture if present (also shown in 2D editor); otherwise load at runtime
	if not texture:
		var bg_texture = _load_image_texture("res://assets/ui/loading_screen.jpg")
		if not bg_texture:
			bg_texture = _load_image_texture("res://assets/ui/loading_screen.png")
		if bg_texture:
			texture = bg_texture
		else:
			print("LoadingScreen: Using fallback dark background")
			modulate = Color(0.1, 0.1, 0.15)
	
	_setup_progress()
	_setup_title()
	_setup_new_game_button()
	_setup_ship_test_button()
	_setup_figure_test_button()
	_setup_langhus_button()


func _load_image_texture(path: String) -> ImageTexture:
	# Convert res:// path to absolute path for runtime loading
	var abs_path = ProjectSettings.globalize_path(path)
	var image = Image.new()
	var err = image.load(abs_path)
	if err != OK:
		push_warning("Could not load image: %s (error %d)" % [abs_path, err])
		return null
	var tex = ImageTexture.create_from_image(image)
	return tex


func _setup_progress() -> void:
	# Get references
	progress_container = get_parent().get_node_or_null("ProgressContainer")
	progress_bar = get_parent().get_node_or_null("ProgressContainer/ProgressBar")
	status_label = get_parent().get_node_or_null("ProgressContainer/StatusLabel")
	# Bar fills the dark panel; show message in label, not percent on bar
	if progress_bar:
		progress_bar.show_percentage = false
		# Style: dark track, visible fill (golden/amber to match frame)
		var bg = StyleBoxFlat.new()
		bg.bg_color = Color(0.12, 0.10, 0.08)
		bg.set_corner_radius_all(4)
		bg.content_margin_left = 2
		bg.content_margin_right = 2
		bg.content_margin_top = 2
		bg.content_margin_bottom = 2
		progress_bar.add_theme_stylebox_override("background", bg)
		var fill = StyleBoxFlat.new()
		fill.bg_color = Color(1.0, 0.45, 0.15)  # Flame orange
		fill.set_corner_radius_all(4)
		progress_bar.add_theme_stylebox_override("fill", fill)
	if status_label:
		status_label.add_theme_font_size_override("font_size", 18)
		status_label.add_theme_color_override("font_color", Color(0.9, 0.85, 0.75))
	set_progress(0, "Starter...")


func _setup_title() -> void:
	# Create game title with Norse-inspired styling
	title_label = Label.new()
	title_label.name = "TitleLabel"
	title_label.text = "FJORDS & SHIPS"
	
	# Style the title
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	
	# Large font size for title (20% bigger)
	title_label.add_theme_font_size_override("font_size", 86)
	
	# Golden/bronze color for Norse feel
	title_label.add_theme_color_override("font_color", Color(0.85, 0.70, 0.40))
	
	# Add shadow for depth
	title_label.add_theme_color_override("font_shadow_color", Color(0.1, 0.08, 0.05, 0.8))
	title_label.add_theme_constant_override("shadow_offset_x", 3)
	title_label.add_theme_constant_override("shadow_offset_y", 3)
	
	# Add outline for readability
	title_label.add_theme_color_override("font_outline_color", Color(0.2, 0.15, 0.08))
	title_label.add_theme_constant_override("outline_size", 4)
	
	# Position at top center
	title_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title_label.offset_top = 80
	title_label.offset_bottom = 180
	
	get_parent().add_child.call_deferred(title_label)


func _setup_new_game_button() -> void:
	# Create "New Game" button (hidden by default)
	new_game_btn = Button.new()
	new_game_btn.name = "NewGameButton"
	new_game_btn.text = "Nytt Spill"
	new_game_btn.custom_minimum_size = Vector2(220, 55)
	new_game_btn.visible = false
	
	# Style the button with Norse theme
	new_game_btn.add_theme_font_size_override("font_size", 26)
	new_game_btn.add_theme_color_override("font_color", Color(0.95, 0.90, 0.75))
	new_game_btn.add_theme_color_override("font_hover_color", Color(1.0, 0.95, 0.80))
	new_game_btn.add_theme_color_override("font_pressed_color", Color(0.85, 0.75, 0.55))
	
	# Create stylebox for normal state
	var style_normal = StyleBoxFlat.new()
	style_normal.bg_color = Color(0.35, 0.25, 0.15, 0.9)
	style_normal.border_color = Color(0.7, 0.55, 0.35)
	style_normal.set_border_width_all(3)
	style_normal.set_corner_radius_all(8)
	style_normal.content_margin_left = 20
	style_normal.content_margin_right = 20
	style_normal.content_margin_top = 10
	style_normal.content_margin_bottom = 10
	new_game_btn.add_theme_stylebox_override("normal", style_normal)
	
	# Hover state
	var style_hover = style_normal.duplicate()
	style_hover.bg_color = Color(0.45, 0.35, 0.20, 0.95)
	style_hover.border_color = Color(0.85, 0.70, 0.45)
	new_game_btn.add_theme_stylebox_override("hover", style_hover)
	
	# Pressed state
	var style_pressed = style_normal.duplicate()
	style_pressed.bg_color = Color(0.25, 0.18, 0.10, 0.95)
	style_pressed.border_color = Color(0.6, 0.45, 0.30)
	new_game_btn.add_theme_stylebox_override("pressed", style_pressed)
	
	new_game_btn.pressed.connect(_on_new_game_pressed)
	get_parent().add_child.call_deferred(new_game_btn)


func _setup_ship_test_button() -> void:
	ship_test_btn = Button.new()
	ship_test_btn.name = "ShipTestButton"
	ship_test_btn.text = "Skipstest"
	ship_test_btn.custom_minimum_size = Vector2(160, 45)
	
	ship_test_btn.add_theme_font_size_override("font_size", 20)
	ship_test_btn.add_theme_color_override("font_color", Color(0.95, 0.90, 0.75))
	
	var style_normal = StyleBoxFlat.new()
	style_normal.bg_color = Color(0.35, 0.25, 0.15, 0.9)
	style_normal.border_color = Color(0.7, 0.55, 0.35)
	style_normal.set_border_width_all(2)
	style_normal.set_corner_radius_all(6)
	style_normal.content_margin_left = 14
	style_normal.content_margin_right = 14
	style_normal.content_margin_top = 8
	style_normal.content_margin_bottom = 8
	ship_test_btn.add_theme_stylebox_override("normal", style_normal)
	
	var style_hover = style_normal.duplicate()
	style_hover.bg_color = Color(0.45, 0.35, 0.20, 0.95)
	ship_test_btn.add_theme_stylebox_override("hover", style_hover)
	
	ship_test_btn.pressed.connect(_on_ship_test_pressed)
	get_parent().add_child.call_deferred(ship_test_btn)
	ship_test_btn.ready.connect(_position_test_buttons, CONNECT_ONE_SHOT)


func _setup_figure_test_button() -> void:
	figure_test_btn = Button.new()
	figure_test_btn.name = "FigureTestButton"
	figure_test_btn.text = "Figurtest"
	figure_test_btn.custom_minimum_size = Vector2(160, 45)

	figure_test_btn.add_theme_font_size_override("font_size", 20)
	figure_test_btn.add_theme_color_override("font_color", Color(0.95, 0.90, 0.75))

	var style_normal = StyleBoxFlat.new()
	style_normal.bg_color = Color(0.35, 0.25, 0.15, 0.9)
	style_normal.border_color = Color(0.7, 0.55, 0.35)
	style_normal.set_border_width_all(2)
	style_normal.set_corner_radius_all(6)
	style_normal.content_margin_left = 14
	style_normal.content_margin_right = 14
	style_normal.content_margin_top = 8
	style_normal.content_margin_bottom = 8
	figure_test_btn.add_theme_stylebox_override("normal", style_normal)

	var style_hover = style_normal.duplicate()
	style_hover.bg_color = Color(0.45, 0.35, 0.20, 0.95)
	figure_test_btn.add_theme_stylebox_override("hover", style_hover)

	figure_test_btn.pressed.connect(_on_figure_test_pressed)
	get_parent().add_child.call_deferred(figure_test_btn)
	figure_test_btn.ready.connect(_position_test_buttons, CONNECT_ONE_SHOT)


func _setup_langhus_button() -> void:
	langhus_btn = Button.new()
	langhus_btn.name = "LanghusButton"
	langhus_btn.text = "Langhus"
	langhus_btn.custom_minimum_size = Vector2(160, 45)
	langhus_btn.add_theme_font_size_override("font_size", 20)
	langhus_btn.add_theme_color_override("font_color", Color(0.95, 0.90, 0.75))
	var style_normal = StyleBoxFlat.new()
	style_normal.bg_color = Color(0.35, 0.25, 0.15, 0.9)
	style_normal.border_color = Color(0.7, 0.55, 0.35)
	style_normal.set_border_width_all(2)
	style_normal.set_corner_radius_all(6)
	style_normal.content_margin_left = 14
	style_normal.content_margin_right = 14
	style_normal.content_margin_top = 8
	style_normal.content_margin_bottom = 8
	langhus_btn.add_theme_stylebox_override("normal", style_normal)
	var style_hover = style_normal.duplicate()
	style_hover.bg_color = Color(0.45, 0.35, 0.20, 0.95)
	langhus_btn.add_theme_stylebox_override("hover", style_hover)
	langhus_btn.pressed.connect(_on_langhus_pressed)
	get_parent().add_child.call_deferred(langhus_btn)
	langhus_btn.ready.connect(_position_test_buttons, CONNECT_ONE_SHOT)


func _position_test_buttons() -> void:
	var viewport_size = get_viewport().get_visible_rect().size
	var margin = 20
	var gap = 10
	if ship_test_btn:
		ship_test_btn.position = Vector2(
			viewport_size.x - ship_test_btn.custom_minimum_size.x - margin,
			margin
		)
	if figure_test_btn:
		var fig_x: float
		if ship_test_btn:
			fig_x = viewport_size.x - ship_test_btn.custom_minimum_size.x - margin - figure_test_btn.custom_minimum_size.x - gap
		else:
			fig_x = viewport_size.x - figure_test_btn.custom_minimum_size.x - margin - 170 - gap
		figure_test_btn.position = Vector2(fig_x, margin)
	if langhus_btn:
		var lang_x: float
		if figure_test_btn:
			lang_x = figure_test_btn.position.x - langhus_btn.custom_minimum_size.x - gap
		else:
			lang_x = viewport_size.x - langhus_btn.custom_minimum_size.x - margin - 340 - gap
		langhus_btn.position = Vector2(lang_x, margin)


func _on_ship_test_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/ship_test.tscn")


func _on_figure_test_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/figure_test.tscn")


func _on_langhus_pressed() -> void:
	langhus_requested.emit()


func set_progress(percent: float, status: String = "") -> void:
	if progress_bar:
		progress_bar.value = percent
	if status_label and status != "":
		status_label.text = status


func show_new_game_prompt() -> void:
	# Hide progress bar, show New Game button in same location
	if progress_container:
		progress_container.visible = false
	if new_game_btn:
		new_game_btn.visible = true
		# Position button where the progress bar was (bottom area)
		var viewport_size = get_viewport().get_visible_rect().size
		new_game_btn.position = Vector2(
			(viewport_size.x - new_game_btn.custom_minimum_size.x) * 0.5,
			viewport_size.y * 0.85 - new_game_btn.custom_minimum_size.y * 0.5
		)


func _on_new_game_pressed() -> void:
	# Hide button, show progress
	if new_game_btn:
		new_game_btn.visible = false
	if progress_container:
		progress_container.visible = true
	
	new_game_requested.emit()


func fade_out(duration: float = 0.5) -> void:
	# Fade this TextureRect
	var tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(self, "modulate:a", 0.0, duration)
	
	# Also fade progress container
	if progress_container:
		tween.tween_property(progress_container, "modulate:a", 0.0, duration)
	
	# Fade title
	if title_label:
		tween.tween_property(title_label, "modulate:a", 0.0, duration)
	
	# Fade new game button if visible
	if new_game_btn and new_game_btn.visible:
		tween.tween_property(new_game_btn, "modulate:a", 0.0, duration)
	if ship_test_btn:
		tween.tween_property(ship_test_btn, "modulate:a", 0.0, duration)
	if figure_test_btn:
		tween.tween_property(figure_test_btn, "modulate:a", 0.0, duration)
	if langhus_btn:
		tween.tween_property(langhus_btn, "modulate:a", 0.0, duration)
	
	await get_tree().create_timer(duration).timeout
	loading_complete.emit()
	get_parent().queue_free()
