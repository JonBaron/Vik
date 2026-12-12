extends Node
## Visual check for #120: workplace stock heaps at several tiers.
## Run: godot --path prototype res://dev_tools/stockpile_shots.tscn -- --out=DIR

var _out_dir: String = "res://../logs/stockpiles"


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out_dir))
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-55, 25, 0)
	add_child(light)
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = Vector3(8, 10, 14)
	cam.look_at(Vector3(4, 0.5, 2))
	cam.make_current()
	var root := Node3D.new()
	add_child(root)
	var piles := WorkplaceStockpiles.new()
	var player := Player.new("demo", false, "Demo", 3)
	PlayerPaintIdentity.assign_new(player)
	player.resources[ResourceConstants.Id.LUMBER] = 40
	player.resources[ResourceConstants.Id.PLANKS] = 12
	player.resources[ResourceConstants.Id.CROPS] = 8
	player.resources[ResourceConstants.Id.WOOL] = 3
	player.resources[ResourceConstants.Id.IRON] = 70
	var v := {
		"root": root,
		"workplaces": {
			"forest": Vector3(0, 0, 0),
			"carpenter": Vector3(4, 0, 0),
			"farm": Vector3(8, 0, 0),
			"sheep": Vector3(0, 0, 5),
			"smithy": Vector3(4, 0, 5),
		},
		"stockpile_tiers": {},
	}
	var height := func(_x: float, _z: float) -> float: return 0.0
	piles.refresh(v, player, height)
	for _f in 12:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := _out_dir.path_join("heaps_overview.png")
	print("stockpile_shots: %s -> %s" % [path, img.save_png(path)])
	get_tree().quit()
