extends Node
## Visual check for #129: logging WorkArea at three capacities.
## Run: godot --path prototype res://dev_tools/logging_site_shots.tscn -- --out=DIR

var _out_dir: String = "res://../logs/logging_site"


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out_dir))
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50, 35, 0)
	add_child(light)
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = Vector3(10, 14, 18)
	cam.look_at(Vector3(8, 1, 0))
	cam.make_current()
	var root := Node3D.new()
	add_child(root)
	var ground := func(_x: float, _z: float) -> float: return 0.0
	for i in 3:
		var site := WorkArea.build("hogst", 42 + i, i + 1, ground, 4)
		site.position = Vector3(float(i) * 16.0, 0.0, 0.0)
		root.add_child(site)
	for _f in 10:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := _out_dir.path_join("hogst_tiers.png")
	print("logging_site: %s -> %s" % [path, img.save_png(path)])
	get_tree().quit()
