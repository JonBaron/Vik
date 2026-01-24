extends TextureRect
## Loading screen with progress bar

var progress_bar: ProgressBar
var status_label: Label

signal loading_complete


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
	progress_bar = get_parent().get_node_or_null("ProgressContainer/ProgressBar")
	status_label = get_parent().get_node_or_null("ProgressContainer/StatusLabel")
	set_progress(0, "Starter...")


func set_progress(percent: float, status: String = "") -> void:
	if progress_bar:
		progress_bar.value = percent
	if status_label and status != "":
		status_label.text = status


func fade_out(duration: float = 0.5) -> void:
	var tween = create_tween()
	# Fade this TextureRect instead of parent CanvasLayer
	tween.tween_property(self, "modulate", Color(1, 1, 1, 0), duration)
	# Also fade progress container
	var progress_container = get_parent().get_node_or_null("ProgressContainer")
	if progress_container:
		tween.parallel().tween_property(progress_container, "modulate", Color(1, 1, 1, 0), duration)
	await tween.finished
	loading_complete.emit()
	get_parent().queue_free()
