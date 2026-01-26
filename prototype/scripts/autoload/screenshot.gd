extends Node
## Global screenshot utility
## Press F12 anywhere to take a screenshot

func _ready() -> void:
	print("Screenshot: Press F12 to capture screen")


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_F12:
		take_screenshot()


func take_screenshot() -> void:
	# Get the viewport image
	var viewport = get_viewport()
	await RenderingServer.frame_post_draw
	var image = viewport.get_texture().get_image()
	
	# Create screenshots folder if needed
	var dir = DirAccess.open("user://")
	if not dir.dir_exists("screenshots"):
		dir.make_dir("screenshots")
	
	# Generate filename with timestamp
	var datetime = Time.get_datetime_dict_from_system()
	var filename = "user://screenshots/screenshot_%04d%02d%02d_%02d%02d%02d.png" % [
		datetime.year, datetime.month, datetime.day,
		datetime.hour, datetime.minute, datetime.second
	]
	
	# Save the image
	var error = image.save_png(filename)
	if error == OK:
		var global_path = ProjectSettings.globalize_path(filename)
		print("Screenshot saved: %s" % global_path)
	else:
		print("Screenshot failed: error %d" % error)
