extends Node
## Visual check for #211: build the start-screen teaser for a few seeds and save orbit shots.
## Run: godot --path prototype res://dev_tools/teaser_farm_shots.tscn -- --out=/tmp/teaser_farm

const SEEDS: Array[int] = [4, 17, 42]
const ANGLES: Array[float] = [0.6, 2.2, 4.0]

var _out_dir: String = "res://../logs/teaser_farm"


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out_dir))
	var teaser := (load("res://start_screen/teaser_world.tscn") as PackedScene).instantiate() as TeaserWorld
	add_child(teaser)
	for world_seed in SEEDS:
		var content: Node3D = await teaser.build(world_seed)
		teaser.content = content
		if content.get_parent() != teaser:
			teaser.add_child(content)
		teaser._focus = content.get_meta("focus", Vector3.ZERO)
		teaser._camera_y = content.get_meta("camera_y", teaser._focus.y + TeaserWorld.ORBIT_HEIGHT)
		teaser.camera.make_current()
		for i in ANGLES.size():
			teaser._angle = ANGLES[i]
			teaser._place_camera()
			for _f in 8:
				await get_tree().process_frame
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			var path := _out_dir.path_join("seed_%d_a%d.png" % [world_seed, i])
			print("teaser_farm: %s -> %s" % [path, img.save_png(path)])
		content.free()
		teaser.content = null
	get_tree().quit()
