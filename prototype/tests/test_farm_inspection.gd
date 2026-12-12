extends "res://tests/test_suite.gd"
## #121: AI-only inspection looks at a farm with the camera and a sign. It does not open the
## longhouse overlay, change whose knowledge is shown, or advance the simulation.
## The human player still gets the overlay.


func _run_tests() -> void:
	await _test_ai_only()
	await _test_human_overlay()


func _test_ai_only() -> void:
	GameSession.pending_action = "ai_only_game"
	var world: Node = load("res://game_rendering/world/world.tscn").instantiate()
	add_child(world)
	for _i in 60:
		await get_tree().process_frame
	var view: ExplorationPerspective = world.get("_exploration_view")
	var before_id := view.player_id
	var hud = world.get("_hud")
	if hud and not hud.is_paused():
		hud.toggle_pause()
	var tick := GameState.tick_count
	var honor := GameState.get_player(before_id).get_resource(ResourceConstants.Id.HONOR)
	check(world.get("langhus_instance") == null, "AI-only starts without the longhouse overlay")
	await _found_two(world)
	var farms := 0
	for child in world.get_children():
		if child is Node3D and child.has_meta("player_index"):
			farms += 1
	check(farms >= 2, "at least two farms")
	var mat := (world.get_node("TerrainRenderer") as TerrainRenderer).terrain_mesh_instance.material_override as ShaderMaterial
	check(mat.get_shader_parameter("exploration_enabled"), "fog is on for the starting player")
	world.call("open_langhus", 0)
	check(world.get("langhus_instance") == null, "a farm click does not open the overlay")
	check_eq(view.player_id, before_id, "the click keeps the knowledge perspective")
	await _settle()
	var cam := world.call("_camera_controller") as CameraController
	check(_flat_dist(cam.focus_point, _farm(world, 0)) < 1.0, "the camera goes to the clicked farm")
	check(mat.get_shader_parameter("exploration_enabled"), "fog stays on after the click")
	var other := _marker(world, 1)
	if other and not other.visible:
		var stayed := cam.focus_point
		world.call("open_langhus", 1)
		await _settle()
		check(_flat_dist(cam.focus_point, stayed) < 1.0, "a hidden farm does not pull the camera")
	world.call("_on_perspective_selected", 0)
	check_eq(view.player_id, "", "observer is selected")
	check(not mat.get_shader_parameter("exploration_enabled"), "the observer sees through the fog")
	world.call("open_langhus", 1)
	check(world.get("langhus_instance") == null, "the observer gets no overlay")
	check_eq(view.player_id, "", "looking at the other farm stays in observer")
	await _settle()
	check(_flat_dist(cam.focus_point, _farm(world, 1)) < 1.0, "the camera goes to the other farm")
	var key := InputEventKey.new()
	key.keycode = InputActions.KEY_SIGN
	key.pressed = true
	world.call("_handle_key", key)
	var signs := world.get_node_or_null("FarmSigns")
	check(signs != null, "the sign key builds the signs")
	check(signs.get_node_or_null("FarmSign_0") != null, "a sign over the first farm")
	check(signs.get_node_or_null("FarmSign_1") != null, "a sign over the second farm")
	var named := GameState.get_player(GameState.get_player_id_at_index(1)).display_name
	check(String(signs.get_node("FarmSign_1").text).contains(named), "the sign names that farm")
	check(String(signs.get_node("FarmSign_1").text).contains("folk"), "the sign shows the household")
	world.call("_on_perspective_selected", 1)
	check_eq(view.player_id, before_id, "back to the first player's knowledge")
	check(mat.get_shader_parameter("exploration_enabled"), "fog returns with the player")
	var shown := _marker(world, 1)
	signs = world.get_node_or_null("FarmSigns")
	if shown and not shown.visible:
		check(signs == null or signs.get_node_or_null("FarmSign_1") == null, "a farm in the fog has no sign")
	check_eq(GameState.tick_count, tick, "inspection does not pass a turn")
	check_eq(GameState.get_player(before_id).get_resource(ResourceConstants.Id.HONOR), honor, "inspection does not change resources")
	world.queue_free()
	await get_tree().process_frame


func _test_human_overlay() -> void:
	GameSession.pending_action = "new_game"
	var world: Node = load("res://game_rendering/world/world.tscn").instantiate()
	add_child(world)
	for _i in 60:
		await get_tree().process_frame
	check(GameSession.has_human_player(), "the human game has a human")
	world.call("open_langhus")
	check(world.get("langhus_instance") != null, "the human still gets the longhouse overlay")
	world.call("close_langhus")
	await get_tree().process_frame
	# Neighbor farms: camera only, no read-only 2D overlay (#123).
	if GameSession.players.size() > 1:
		world.call("open_langhus", 1)
		check(world.get("langhus_instance") == null, "inspecting another farm opens no overlay")
	world.queue_free()
	await get_tree().process_frame


func _settle() -> void:
	for _i in 240:
		await get_tree().process_frame
	await get_tree().create_timer(3.2).timeout


## Farms are founded from the ship. The first is seen by the starting player; the second stays in the fog.
func _found_two(world: Node) -> void:
	var grid: WorldGrid = world.get("world_grid")
	var sites: Array[Vector2i] = SettlementSite.packed_centers(grid)
	check(sites.size() >= 2, "two coastal sites can be founded")
	var viewer := GameState.get_player(GameState.get_player_id_at_index(0))
	for index in [0, 1]:
		var center: Vector2i = sites[index]
		grid.place_founded_settlement(index, center)
		var owner := GameState.get_player(GameState.get_player_id_at_index(index))
		owner.settlement_founded = true
		if index == 0 and viewer:
			viewer.exploration.reveal(grid, center, 1)
		world.call("_on_settlement_founded", index)
	# Remesh + yard clear run asynchronously after founding (#171).
	for _i in 180:
		await get_tree().process_frame
		if world.get_node_or_null("Farmstead_0") != null and world.get_node_or_null("Farmstead_1") != null:
			await get_tree().process_frame
			return
	check(false, "founded farmsteads did not appear after remesh")


func _marker(world: Node, index: int) -> Node3D:
	for child in world.get_children():
		if child is Node3D and child.has_meta("player_index") and int(child.get_meta("player_index")) == index:
			return child
	return null


func _farm(world: Node, index: int) -> Vector3:
	var marker := _marker(world, index)
	return marker.global_position if marker else Vector3(-9999.0, 0.0, -9999.0)


static func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
