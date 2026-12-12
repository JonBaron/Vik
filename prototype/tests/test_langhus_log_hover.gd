extends "res://tests/test_suite.gd"
## #173: longhouse hover shows that player's log; no global Logg UI; no leak via can_inspect.


func _run_tests() -> void:
	_test_log_text_per_player()
	_test_live_update_while_shown()
	await _test_world_has_no_log_button()


func _test_log_text_per_player() -> void:
	ObserverLog.begin_session()
	ObserverLog.log_player("human", "høvdingen ser skip")
	ObserverLog.log_player("ai_0", "naboen hugger tømmer")
	ObserverLog.log_player("human", "ny tur hjemme")
	var human_text := WorldPointerController._get_langhus_log_text("human")
	var neighbor_text := WorldPointerController._get_langhus_log_text("ai_0")
	check(human_text.contains("høvdingen ser skip"), "human log shows human lines")
	check(human_text.contains("ny tur hjemme"), "human log shows the newest line")
	check(not human_text.contains("naboen hugger"), "human log does not show the neighbor")
	check(neighbor_text.contains("naboen hugger"), "neighbor log shows neighbor lines")
	check(not neighbor_text.contains("høvdingen ser skip"), "neighbor log does not show the human")
	check_eq(WorldPointerController._get_langhus_log_text(""), "", "empty id yields no tooltip")


func _test_live_update_while_shown() -> void:
	ObserverLog.begin_session()
	var pointer := WorldPointerController.new()
	var panel := PanelContainer.new()
	var label := Label.new()
	panel.add_child(label)
	add_child(panel)
	pointer._tooltip_panel = panel
	pointer._tooltip_label = label
	pointer._ensure_log_signal()
	pointer._log_player_id = "human"
	panel.visible = true
	label.text = WorldPointerController._get_langhus_log_text("human")
	ObserverLog.log_player("human", "live-linje")
	check(label.text.contains("live-linje"), "hover panel refreshes on player_message_logged")
	ObserverLog.log_player("ai_0", "fremmed-linje")
	check(not label.text.contains("fremmed-linje"), "other players do not rewrite this hover")
	pointer._hide_hover_tooltip()
	check(not panel.visible, "leaving the longhouse hides the panel")
	panel.queue_free()


func _test_world_has_no_log_button() -> void:
	GameSession.pending_action = "ai_only_game"
	var world: Node = load("res://game_rendering/world/world.tscn").instantiate()
	add_child(world)
	for _i in 60:
		await get_tree().process_frame
	var ui := world.get_node_or_null("UI") as CanvasLayer
	check(ui != null, "world has UI")
	check(ui.get_node_or_null("LogToggleBtn") == null, "Logg button is gone")
	check(ui.get_node_or_null("ObserverLogPanel") == null, "global log panel is gone")
	check(ui.get_node_or_null("HoverTooltipPanel") != null, "hover tooltip remains")
	check(not InputActions.generate_help_bbcode().contains("observatørlogg"), "help no longer lists the log key")
	world.queue_free()
	await get_tree().process_frame
