extends "res://tests/test_suite.gd"
## #122: hunger and wrecks show a short label over the farm. AI-only does not stop in a modal.
## Labels expire, follow fog and distance, and survive a save plus a farm rebuild.


func _run_tests() -> void:
	await _test_ai_only()
	await _test_human_modal()


func _test_ai_only() -> void:
	GameSession.pending_action = "ai_only_game"
	var world: Node = load("res://game_rendering/world/world.tscn").instantiate()
	add_child(world)
	for _i in 60:
		await get_tree().process_frame
	var hud = world.get("_hud")
	if hud and not hud.is_paused():
		hud.toggle_pause()
	_found_players(GameSession.get_tile_world() as WorldGrid)
	for _i in 5:
		await get_tree().process_frame
	world.call("_on_perspective_selected", 0)
	var notices: FarmEventNotices = world.get("_event_notices")
	var tick := GameState.tick_count
	ObserverLog.log("notice-test-line")
	var id0 := GameState.get_player_id_at_index(0)
	world.call("_on_event_no_food", {"player_id": id0, "title": "Mangler mat", "body": "Sult"})
	world.call("_on_event_no_food", {"player_id": id0, "title": "Mangler mat", "body": "Sult igjen"})
	var wreck := ShipUnit.new()
	wreck.home_player_index = 1
	world.call("_on_shipwrecked", wreck, {})
	check(world.get("event_modal_instance") == null, "AI-only hunger does not open a modal")
	check(not world.get("_event_modal_is_no_food"), "AI-only hunger does not mark a modal pause")
	check_eq(GameState.tick_count, tick, "a notice does not pass a turn")
	check(ObserverLog.get_all().contains("notice-test-line"), "the observer log is kept")
	var cam := world.call("_camera_controller") as CameraController
	_park(cam, _marker(world, 0))
	notices.follow(world, false)
	var signs := world.get_node("FarmEventNotices")
	check(signs.get_node_or_null("FarmEvent_0_0") != null, "hunger label on the first farm")
	check(signs.get_node_or_null("FarmEvent_0_1") != null, "a second event stacks on the same farm")
	check_eq(String(signs.get_node("FarmEvent_0_0").text), "Sult", "the label says hunger")
	var arrival := ShipUnit.new()
	arrival.event = {"type": "Trade", "title": "Handel"}
	GameState.ship_arrived.emit(arrival, 0)
	notices.mark_dirty()
	notices.follow(world, false)
	check_eq(String(signs.get_node("FarmEvent_0_2").text), "Handel", "an outside arrival labels the farm")
	_park(cam, _marker(world, 1))
	notices.mark_dirty()
	notices.follow(world, false)
	check(signs.get_node_or_null("FarmEvent_1_0") != null, "wreck label on the other farm")
	check_eq(String(signs.get_node("FarmEvent_1_0").text), "Forlis", "the label says wreck")
	var parked := cam.camera.global_position
	cam.camera.global_position = parked + Vector3(0.0, 0.0, 4000.0)
	notices.mark_dirty()
	notices.follow(world, false)
	check(signs.get_child_count() == 0, "labels hide when the camera is far")
	_park(cam, _marker(world, 0))
	notices.mark_dirty()
	notices.follow(world, false)
	check(signs.get_node_or_null("FarmEvent_0_0") != null, "labels return when the camera is close")
	world.call("_on_perspective_selected", 1)
	notices.follow(world, false)
	var other := _marker(world, 1)
	if other and not other.visible:
		check(signs.get_node_or_null("FarmEvent_1_0") == null, "a farm in the fog has no event label")
	check(signs.get_node_or_null("FarmEvent_0_0") != null, "the home farm keeps its label")
	var saved := notices.to_array()
	check(saved.size() >= 2, "notices are recorded for the save")
	check(SaveSystem.save_game(world.get("world_grid"), "event_notice_test", 0.0, saved), "save writes")
	var loaded: Dictionary = SaveSystem.load_game("user://saves/event_notice_test.json")
	check(loaded.get("farm_notices", []).size() >= 2, "the save keeps the notices")
	notices.restore([])
	notices.follow(world, false)
	check(signs.get_child_count() == 0, "clearing notices removes the labels")
	world.get("_settlement_markers").rebuild(world, world.get("world_grid"), world.get("terrain_renderer"))
	notices.restore(loaded.get("farm_notices", []))
	world.call("_on_perspective_selected", 0)
	notices.follow(world, false)
	check(signs.get_node_or_null("FarmEvent_0_0") != null, "a rebuilt farm shows the saved label")
	var path := ProjectSettings.globalize_path("user://saves/event_notice_test.json")
	DirAccess.remove_absolute(path)
	GameState.advance_turn()
	GameState.advance_turn()
	notices.follow(world, false)
	check(signs.get_node_or_null("FarmEvent_0_0") == null, "the label expires after two turns")
	world.queue_free()
	await get_tree().process_frame


func _test_human_modal() -> void:
	GameSession.pending_action = "new_game"
	var world: Node = load("res://game_rendering/world/world.tscn").instantiate()
	add_child(world)
	for _i in 60:
		await get_tree().process_frame
	var human := GameState.get_current_human_player_id()
	world.call("_on_event_no_food", {"player_id": human, "title": "Mangler mat", "body": "Sult"})
	check(world.get("event_modal_instance") != null, "the human still gets the hunger modal")
	world.queue_free()
	await get_tree().process_frame


func _found_players(grid: WorldGrid) -> void:
	if grid == null:
		return
	var sites := SettlementSite.packed_centers(grid)
	for index in GameSession.players.size():
		var ships := GameState.get_player_ships(index)
		var owner := GameState.get_player(GameState.get_player_id_at_index(index))
		if owner == null or owner.settlement_founded or ships.is_empty():
			continue
		for center in sites:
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
				break


func _park(cam: CameraController, marker: Node3D) -> void:
	if cam and cam.camera and marker:
		cam.camera.global_position = marker.global_position + Vector3(0.0, 40.0, 30.0)


func _marker(world: Node, index: int) -> Node3D:
	for child in world.get_children():
		if child is Node3D and child.has_meta("player_index") and int(child.get_meta("player_index")) == index:
			return child
	return null
