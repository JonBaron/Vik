extends TextureRect
## Loading screen with progress bar

var progress_bar: ProgressBar
var status_label: Label
var new_game_btn: Button
var progress_container: Control
var title_label: Label

signal loading_complete
signal new_game_requested


func _ready() -> void:
	# Load background image using runtime image loading
	# Try JPG first, then PNG
	var bg_texture = _load_image_texture("res://assets/ui/loading_screen.jpg")
	if not bg_texture:
		bg_texture = _load_image_texture("res://assets/ui/loading_screen.png")
	if bg_texture:
		texture = bg_texture
	else:
		# Fallback: dark background
		print("LoadingScreen: Using fallback dark background")
		modulate = Color(0.1, 0.1, 0.15)
	
	_setup_progress()
	_setup_title()
	_setup_new_game_button()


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
	set_progress(0, "Starter...")


func _setup_title() -> void:
	# Create game title with Norse-inspired styling
	title_label = Label.new()
	title_label.name = "TitleLabel"
	title_label.text = "FJORDS & SHIPS"
	
	# Style the title
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	
	# Large font size for title
	title_label.add_theme_font_size_override("font_size", 72)
	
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
	new_game_btn.custom_minimum_size = Vector2(200, 60)
	new_game_btn.add_theme_font_size_override("font_size", 24)
	new_game_btn.visible = false
	
	# Center the button
	new_game_btn.anchors_preset = Control.PRESET_CENTER
	new_game_btn.position = Vector2(-100, 50)  # Offset from center
	
	new_game_btn.pressed.connect(_on_new_game_pressed)
	get_parent().add_child.call_deferred(new_game_btn)


func set_progress(percent: float, status: String = "") -> void:
	if progress_bar:
		progress_bar.value = percent
	if status_label and status != "":
		status_label.text = status


func show_new_game_prompt() -> void:
	# Hide progress bar, show New Game button
	if progress_container:
		progress_container.visible = false
	if new_game_btn:
		new_game_btn.visible = true
		# Center it properly using viewport size
		var viewport_size = get_viewport().get_visible_rect().size
		new_game_btn.position = Vector2(
			(viewport_size.x - new_game_btn.custom_minimum_size.x) * 0.5,
			viewport_size.y * 0.6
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
	
	await get_tree().create_timer(duration).timeout
	loading_complete.emit()
	get_parent().queue_free()
