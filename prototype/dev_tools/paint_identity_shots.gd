extends Node
## Visual check for #218: three societies side by side with ships and farm paint.
## Run: godot --path prototype res://dev_tools/paint_identity_shots.tscn -- --out=DIR

const PROFILES: Array[Dictionary] = [
	{"id": "p0", "name": "Rød", "color": 4},
	{"id": "p1", "name": "Blå", "color": 8},
	{"id": "p2", "name": "Gull", "color": 1},
]

var _out_dir: String = "res://../logs/paint_identity"


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out_dir))
	var root := Node3D.new()
	root.name = "PaintIdentityRoot"
	add_child(root)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-50, 30, 0)
	add_child(light)
	var cam := Camera3D.new()
	add_child(cam)
	cam.position = Vector3(18, 22, 36)
	cam.look_at(Vector3(18, 2, 0))
	cam.make_current()
	for i in PROFILES.size():
		var prof: Dictionary = PROFILES[i]
		var player := Player.new(str(prof.id), false, str(prof.name), int(prof.color))
		PlayerPaintIdentity.assign_new(player)
		var origin := Vector3(float(i) * 18.0, 0.0, 0.0)
		_place_farm(root, player, origin, 1000 + i * 17)
		_place_ship(root, player, origin + Vector3(0, 0.2, 10.0), i)
		print("paint_identity: %s A=%d B=%d" % [player.display_name, player.paint_color_a, player.paint_color_b])
	for _f in 20:
		await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := _out_dir.path_join("three_societies.png")
	print("paint_identity: %s -> %s" % [path, img.save_png(path)])
	# Close-ups
	for i in PROFILES.size():
		cam.position = Vector3(float(i) * 18.0 + 6.0, 12.0, 16.0)
		cam.look_at(Vector3(float(i) * 18.0, 2.0, 2.0))
		for _f in 8:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		img = get_viewport().get_texture().get_image()
		path = _out_dir.path_join("society_%d.png" % i)
		print("paint_identity: %s -> %s" % [path, img.save_png(path)])
	get_tree().quit()


func _place_farm(root: Node3D, player: Player, origin: Vector3, seed: int) -> void:
	var ground := func(x: float, z: float) -> float: return 0.0
	var plan := SettlementWorkView.building_plan(2, player)
	var entries := SettlementGenerator.layout_tiles(seed, plan, ground, -1.0, Vector2(origin.x, origin.z), 32.0)
	var farm := SettlementGenerator.build_nodes(entries, ground)
	farm.name = "Farm_%s" % player.id
	root.add_child(farm)


func _place_ship(root: Node3D, player: Player, origin: Vector3, idx: int) -> void:
	var look := ShipLook.create_new()
	look.stem_ornament_seed = hash([player.id, "stem"]) & 0x7fffffff
	look.top_strake_color = player.paint_color_a
	look.stem_ornament_color = player.paint_color_b
	look.flag_color = player.paint_color_b
	look.sail_color_1 = player.paint_color_a
	look.sail_color_2 = player.paint_color_b
	look.top_strake_stripes = ShipLook.random_stripes(player.paint_color_a)
	if look.top_strake_stripes.size() >= 2:
		for band in look.top_strake_stripes:
			if int(band[0]) != player.paint_color_a:
				band[0] = player.paint_color_b
				break
	var rom := 4 + idx
	var node: Node3D = load("res://dev_tools/ship_gallery_scene.gd").build_ship(rom, look, false, 2)
	if node == null:
		return
	node.name = "Ship_%s" % player.id
	node.position = origin
	root.add_child(node)
