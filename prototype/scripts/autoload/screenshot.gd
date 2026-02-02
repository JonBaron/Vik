extends Node
## Global screenshot utility
## Press F12 anywhere to take a screenshot

func _ready() -> void:
	print("Screenshot: Press F12 to capture screen")


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_SPACE:
		take_screenshot()


func take_screenshot() -> void:
	# Get the viewport image
	var viewport = get_viewport()
	await RenderingServer.frame_post_draw
	var image = viewport.get_texture().get_image()
	
	# Save to project directory (res:// = prototype folder)
	var project_path = ProjectSettings.globalize_path("res://")
	var screenshots_dir = project_path + "../" + "screenshots"
	
	# Create screenshots folder if needed
	var dir = DirAccess.open(project_path)
	if dir and not dir.dir_exists("screenshots"):
		dir.make_dir("screenshots")
	
	# Generate filename with timestamp
	var datetime = Time.get_datetime_dict_from_system()
	var filename = "%s/screenshot_%04d%02d%02d_%02d%02d%02d.png" % [
		screenshots_dir,
		datetime.year, datetime.month, datetime.day,
		datetime.hour, datetime.minute, datetime.second
	]
	
	# Save the image
	var error = image.save_png(filename)
	if error == OK:
		print("Screenshot saved: %s" % filename)
	else:
		print("Screenshot failed: error %d" % error)
