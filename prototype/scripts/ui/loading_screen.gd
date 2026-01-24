extends TextureRect
## Loading screen with progress bar

var progress_bar: ProgressBar
var status_label: Label

signal loading_complete


func _ready() -> void:
	# Load background image - check both possible paths
	var bg_texture = load("res://assets/ui/loading_screen.png") as Texture2D
	if not bg_texture:
		bg_texture = load("res://prototype/assets/ui/loading_screen.png") as Texture2D
	if bg_texture:
		texture = bg_texture
	else:
		# Fallback: dark background
		modulate = Color(0.1, 0.1, 0.15)
	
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
	tween.tween_property(get_parent(), "modulate", Color(1, 1, 1, 0), duration)
	await tween.finished
	loading_complete.emit()
	get_parent().queue_free()
