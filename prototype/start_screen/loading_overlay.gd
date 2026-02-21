extends TextureRect
## Loading overlay: same background and progress bar as start screen loading area.
## Used by World when loading; set_progress and fade_out only.
## When progress is 0, the loading bar is hidden.

var progress_bar: ProgressBar
var status_label: Label
var progress_container: Control

signal loading_complete


func _ready() -> void:
	if not texture:
		var bg_texture = _load_image_texture("res://start_screen/loading_screen.png")
		if bg_texture:
			texture = bg_texture
		else:
			modulate = Color(0.1, 0.1, 0.15)
	_setup_progress()
	set_progress(0, "Laster...")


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
		progress_bar.visible = false
		var bg = StyleBoxFlat.new()
		bg.bg_color = Color(0.12, 0.10, 0.08)
		bg.set_corner_radius_all(4)
		bg.set_content_margin_all(2)
		progress_bar.add_theme_stylebox_override("background", bg)
		var fill = StyleBoxFlat.new()
		fill.bg_color = Color(1.0, 0.45, 0.15)
		fill.set_corner_radius_all(4)
		progress_bar.add_theme_stylebox_override("fill", fill)
	if status_label:
		status_label.add_theme_font_size_override("font_size", 18)
		status_label.add_theme_color_override("font_color", Color(0.9, 0.85, 0.75))


func set_progress(percent: float, status: String = "") -> void:
	if progress_bar:
		progress_bar.visible = percent > 0
		progress_bar.value = percent
	if status_label and status != "":
		status_label.text = status


func fade_out(duration: float = 0.5) -> void:
	var tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(self, "modulate:a", 0.0, duration)
	if progress_container:
		tween.tween_property(progress_container, "modulate:a", 0.0, duration)
	await get_tree().create_timer(duration).timeout
	loading_complete.emit()
	get_parent().queue_free()
