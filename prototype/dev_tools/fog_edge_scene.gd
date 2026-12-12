extends Node
## Dev tool (#174): fog-of-war at the map edge. Boots an AI-only game, reveals part of the south and east
## edges for player 1 and saves screenshots from several cameras to logs/fog_edge/ (override: --out=DIR).
## Run: godot --path prototype res://dev_tools/fog_edge.tscn -- --out=/tmp/fog

const SHOTS: Array[Dictionary] = [
	{"name": "edge_high", "side": "south", "yaw": 45.0, "pitch": 50.0, "distance": 900.0},
	{"name": "edge_mid", "side": "south", "yaw": 20.0, "pitch": 35.0, "distance": 450.0},
	{"name": "edge_low", "side": "south", "yaw": 0.0, "pitch": 14.0, "distance": 260.0},
	{"name": "corner_east", "side": "east", "yaw": 120.0, "pitch": 30.0, "distance": 600.0},
	{"name": "observer", "side": "south", "yaw": 45.0, "pitch": 40.0, "distance": 700.0, "observer": true},
]

var _out_dir: String = "res://../logs/fog_edge"

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.trim_prefix("--out=")
	GameSession.pending_action = "ai_only_game"
	var world: Node = load("res://game_rendering/world/world.tscn").instantiate()
	add_child(world)
	for i in 40:
		await get_tree().process_frame
	var auto := world.get_node_or_null("AutoTickTimer") as Timer
	if auto:
		auto.stop()
	var grid: WorldGrid = GameSession.get_tile_world()
	var view: ExplorationPerspective = world.get("_exploration_view")
	var k := view.knowledge()
	var n: int = grid.grid_size
	var mid := n / 2
	# South edge: a discovered patch (dimmed memory) next to a visible patch; the rest stays unexplored.
	k.reveal(grid, Vector2i(mid - 12, n - 1), 6)
	k.begin_visibility()
	k.reveal(grid, Vector2i(mid + 4, n - 1), 5)
	k.reveal(grid, Vector2i(n - 1, mid + 12), 7)
	k.begin_visibility()
	k.reveal(grid, Vector2i(n - 1, mid - 6), 4)
	var fog := world.get("_exploration_fog") as WorldExplorationFog
	fog.refresh()
	var cam := world.call("_camera_controller") as CameraController
	cam.set_process(false)
	cam.set_pan_bounds(-5000.0, 5000.0, -5000.0, 5000.0)
	var size := float(n) * grid.TILE_SIZE
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(_out_dir))
	for shot in SHOTS:
		var observer: bool = shot.get("observer", false)
		if observer:
			world.call("_on_perspective_selected", 0)
		var south: bool = shot["side"] == "south"
		var focus := Vector3(size * 0.5 + 100.0, 0.0, size) if south else Vector3(size, 0.0, size * 0.5 + 40.0)
		cam.focus_on(focus)
		cam.yaw = shot["yaw"]
		cam.pitch = shot["pitch"]
		cam.distance = shot["distance"]
		cam.call("_update_camera_position")
		for i in 6:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var path := _out_dir.path_join("%s.png" % shot["name"])
		print("fog_edge: %s -> %s" % [shot["name"], img.save_png(path)])
	get_tree().quit()
