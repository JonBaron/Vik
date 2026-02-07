extends TextureRect
## Loading screen: progress bar and status only. No buttons.
## When this scene is the current scene, it switches to World after one frame.
## When instantiated as overlay by World, it only shows progress until fade_out.

var progress_bar: ProgressBar
var status_label: Label
var progress_container: Control
var title_label: Label

signal loading_complete


func _ready() -> void:
	if not texture:
		var bg_texture = _load_image_texture("res://assets/ui/loading_screen.jpg")
		if not bg_texture:
			bg_texture = _load_image_texture("res://assets/ui/loading_screen.png")
		if bg_texture:
			texture = bg_texture
		else:
			modulate = Color(0.1, 0.1, 0.15)
	_setup_progress()
	_setup_title()
	set_progress(0, "Laster...")
	# When we are the current scene (came from start screen), switch to World next frame
	if _is_current_scene():
		await get_tree().process_frame
		get_tree().change_scene_to_file("res://scenes/world/world.tscn")


func _is_current_scene() -> bool:
	return get_tree().current_scene == get_parent()


func _load_image_texture(path: String) -> ImageTexture:
	var abs_path = ProjectSettings.globalize_path(path)
	var image = Image.new()
	var err = image.load(abs_path)
	if err != OK:
		return null
	return ImageTexture.create_from_image(image)


func _setup_progress() -> void:
	progress_container = get_parent().get_node_or_null("ProgressContainer")
	progress_bar = get_parent().get_node_or_null("ProgressContainer/ProgressBar")
	status_label = get_parent().get_node_or_null("ProgressContainer/StatusLabel")
	if progress_bar:
		progress_bar.show_percentage = false
		var bg = StyleBoxFlat.new()
		bg.bg_color = Color(0.12, 0.10, 0.08)
		bg.set_corner_radius_all(4)
		bg.content_margin_left = 2
		bg.content_margin_right = 2
		bg.content_margin_top = 2
		bg.content_margin_bottom = 2
		progress_bar.add_theme_stylebox_override("background", bg)
		var fill = StyleBoxFlat.new()
		fill.bg_color = Color(1.0, 0.45, 0.15)
		fill.set_corner_radius_all(4)
		progress_bar.add_theme_stylebox_override("fill", fill)
	if status_label:
		status_label.add_theme_font_size_override("font_size", 18)
		status_label.add_theme_color_override("font_color", Color(0.9, 0.85, 0.75))


func _setup_title() -> void:
	title_label = Label.new()
	title_label.name = "TitleLabel"
	title_label.text = "FJORDS & SHIPS"
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_label.add_theme_font_size_override("font_size", 86)
	title_label.add_theme_color_override("font_color", Color(0.85, 0.70, 0.40))
	title_label.add_theme_color_override("font_shadow_color", Color(0.1, 0.08, 0.05, 0.8))
	title_label.add_theme_constant_override("shadow_offset_x", 3)
	title_label.add_theme_constant_override("shadow_offset_y", 3)
	title_label.add_theme_color_override("font_outline_color", Color(0.2, 0.15, 0.08))
	title_label.add_theme_constant_override("outline_size", 4)
	title_label.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title_label.offset_top = 80
	title_label.offset_bottom = 180
	get_parent().add_child.call_deferred(title_label)


func set_progress(percent: float, status: String = "") -> void:
	if progress_bar:
		progress_bar.value = percent
	if status_label and status != "":
		status_label.text = status


func fade_out(duration: float = 0.5) -> void:
	var tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(self, "modulate:a", 0.0, duration)
	if progress_container:
		tween.tween_property(progress_container, "modulate:a", 0.0, duration)
	if title_label:
		tween.tween_property(title_label, "modulate:a", 0.0, duration)
	await get_tree().create_timer(duration).timeout
	loading_complete.emit()
	get_parent().queue_free()
