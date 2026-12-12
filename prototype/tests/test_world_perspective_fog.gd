extends "res://tests/test_suite.gd"
## #85: in an AI-only game, following ships with 1–9/0 and leaving with ESC must never drop the fog;
## only choosing «Observer» in the picker shows the whole map.
## #87: the game starts in player 1's perspective, at their farm, and keeps that choice.


func _run_tests() -> void:
	GameSession.pending_action = "ai_only_game"
	var world: Node = load("res://game_rendering/world/world.tscn").instantiate()
	add_child(world)
	for i in 60:
		await get_tree().process_frame
	var auto := world.get_node_or_null("AutoTickTimer") as Timer
	if auto:
		auto.stop()
	var view: ExplorationPerspective = world.get("_exploration_view")
	var terrain := world.get_node("TerrainRenderer") as TerrainRenderer
	var mat := terrain.terrain_mesh_instance.material_override as ShaderMaterial
	var pid := GameState.get_player_id_at_index(0)
	check_eq(view.player_id, pid, "AI-only start shows player 1's knowledge, not observer (#87)")
	check(mat.get_shader_parameter("exploration_enabled"), "AI-only start has fog (#87)")
	var ocean := terrain.water_renderer.ocean_expanse_mesh_instance.material_override as ShaderMaterial
	var tile_world := GameSession.get_tile_world() as WorldGrid
	var map_size: float = float(tile_world.grid_size) * tile_world.TILE_SIZE
	check(ocean.get_shader_parameter("exploration_enabled"), "ocean carries the fog map so the playable area is covered (#174)")
	check_eq(ocean.get_shader_parameter("exploration_extent"), map_size, "ocean fog limited to the playable map (#174)")
	var cam := world.call("_camera_controller") as CameraController
	check(_flat_dist(cam.focus_point, _home(world, 0)) < 1.0, "camera starts at player 1's ship")
	check(cam.get_follow_target() == null, "start stays on that ship instead of picking another")
	world.call("_on_perspective_selected", 2)
	check_eq(view.player_id, GameState.get_player_id_at_index(1), "picker selects player 2")
	await _settle()
	check(_flat_dist(cam.focus_point, _home(world, 1)) < 1.0, "choosing player 2 flies to their ship")
	GameState.advance_turn()
	await _settle()
	check_eq(view.player_id, GameState.get_player_id_at_index(1), "choice kept through a turn (#87)")
	cam.focus_on(Vector3.ZERO)
	var home := InputEventKey.new()
	home.keycode = InputActions.KEY_SETTLEMENT
	home.pressed = true
	world.call("_handle_key", home)
	await _settle()
	check(_flat_dist(cam.focus_point, _home(world, 1)) < 1.0, "settlement key goes to the chosen player's ship")
	world.call("_on_perspective_selected", 1)
	check_eq(view.player_id, pid, "picker selects player 1")
	check(mat.get_shader_parameter("exploration_enabled"), "fog on for player 1")
	_found_player(GameSession.get_tile_world() as WorldGrid, 0)
	# Founding remeshes asynchronously and replaces the terrain material (#171).
	await _wait_for_farmstead(world, 0)
	mat = terrain.terrain_mesh_instance.material_override as ShaderMaterial
	check(mat.get_shader_parameter("exploration_enabled"), "fog survives remesh")
	var visitor := GameState.spawn_outside_ship(0, 2)
	check(visitor != null, "a foreign ship sails in")
	var presenter := world.get("_ship_presenter") as WorldShipPresenter
	check(presenter.is_building(visitor), "a new ship is queued, not built in the turn (#91)")
	var ships_before := get_tree().get_nodes_in_group("world_ships").size()
	for _step in 4:
		presenter.process_pending(0)
	check(presenter.is_building(visitor), "four frames do not finish the ship (#91)")
	check_eq(get_tree().get_nodes_in_group("world_ships").size(), ships_before, "the ship stays out of the world while it is built")
	presenter.flush()
	for i in 5:
		await get_tree().process_frame
	var ships := get_tree().get_nodes_in_group("world_ships")
	var foreign := 0
	for i in ships.size():
		var unit := WorldShipPresenter.get_unit_for_node(ships[i])
		if unit and unit.is_outside:
			foreign += 1
	check(foreign > 0, "the hotkeys include a foreign ship")
	for round in 2:
		for i in mini(ships.size(), 10):
			world.call("_on_ship_hotkey", i)
			check(view.player_id != "", "ship key %d keeps a player's perspective" % (i + 1))
			check(mat.get_shader_parameter("exploration_enabled"), "ship key %d keeps the fog" % (i + 1))
			var esc := InputEventKey.new()
			esc.keycode = InputActions.KEY_CLOSE
			esc.pressed = true
			world.call("_handle_key", esc)
			check(view.player_id != "", "ESC after ship key %d keeps a player's perspective" % (i + 1))
			check(mat.get_shader_parameter("exploration_enabled"), "ESC after ship key %d keeps the fog" % (i + 1))
	GameState.advance_turn()
	for i in 5:
		await get_tree().process_frame
	# Remesh replaces material_override; always read the live mesh material (#171/#199).
	mat = terrain.terrain_mesh_instance.material_override as ShaderMaterial
	check(mat.get_shader_parameter("exploration_enabled"), "fog stays on through a turn")
	world.call("_on_perspective_selected", 0)
	check_eq(view.player_id, "", "observer chosen in the picker")
	# Founding/remesh may have replaced material_override since `mat` was last read (#171/#174).
	mat = terrain.terrain_mesh_instance.material_override as ShaderMaterial
	check(not mat.get_shader_parameter("exploration_enabled"), "observer sees the whole map")
	ocean = terrain.water_renderer.ocean_expanse_mesh_instance.material_override as ShaderMaterial
	check(not ocean.get_shader_parameter("exploration_enabled"), "observer keeps the plain ocean (#174)")
	world.queue_free()
	await get_tree().process_frame


func _settle() -> void:
	for _i in 240:
		await get_tree().process_frame
	await get_tree().create_timer(3.2).timeout


func _home(world: Node, index: int) -> Vector3:
	var farm := _farm(world, index)
	if farm.x > -1000.0:
		return farm
	var ships := GameState.get_player_ships(index)
	var grid: WorldGrid = GameSession.get_tile_world()
	if ships.is_empty() or grid == null:
		return Vector3(-9999, 0, -9999)
	var tile: Vector2i = ships[0].tile_pos
	return Vector3((float(tile.x) + 0.5) * grid.TILE_SIZE, 0.0, (float(tile.y) + 0.5) * grid.TILE_SIZE)


func _wait_for_farmstead(world: Node, index: int) -> void:
	for _i in 180:
		await get_tree().process_frame
		if world.get_node_or_null("Farmstead_%d" % index) != null:
			await get_tree().process_frame
			return
	check(false, "founded farmstead did not appear after remesh")


func _found_player(grid: WorldGrid, index: int) -> void:
	var owner := GameState.get_player(GameState.get_player_id_at_index(index))
	if owner == null or owner.settlement_founded:
		return
	var ships := GameState.get_player_ships(index)
	if ships.is_empty():
		return
	for center in SettlementSite.packed_centers(grid):
		var landings := SettlementSite.open_landings(grid, center)
		if landings.is_empty():
			continue
		ships[0].tile_pos = landings[0]
		ships[0].docked = false
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				owner.exploration.reveal(grid, center + Vector2i(dx, dy), 0)
		owner.exploration.reveal(grid, landings[0], 1)
		if GameState.perform_action(owner.id, "found_settlement", {"ship_id": ships[0].id, "center": center}):
			return


func _farm(world: Node, index: int) -> Vector3:
	for child in world.get_children():
		if child is Node3D and String(child.name).begins_with("LanghusMarker") and int(child.get_meta("player_index", -1)) == index:
			return (child as Node3D).global_position
	return Vector3(-9999, 0, -9999)


static func _flat_dist(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()
