extends "res://tests/test_suite.gd"
## Integration smoke test: starts a new game with the real world scene and advances 40 turns.
## Catches runtime script errors in the turn engine, AI, ships and village rendering (the CI
## runner fails on any SCRIPT ERROR in the output).
## Run: godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_turn_smoke.gd

const TURNS: int = 40


func _run_tests() -> void:
	GameSession.pending_action = "new_game"
	var world: Node = load("res://game_rendering/world/world.tscn").instantiate()
	add_child(world)
	for i in 60:
		await get_tree().process_frame
	# This integration test owns the clock; real-time auto ticks must not race manual turns.
	var timer := world.get_node_or_null("AutoTickTimer") as Timer
	check(timer != null, "world auto-tick timer initialized")
	if timer == null:
		world.queue_free()
		return
	timer.stop()
	check(GameState.get_local_player() != null, "no local player")
	var start_tick: int = GameState.tick_count
	var moves := [0]
	GameState.unit_moved.connect(func(_u, _o, _n): moves[0] += 1)
	for t in TURNS:
		GameState.advance_turn()
		for i in 3:
			await get_tree().process_frame
	check_eq(GameState.tick_count - start_tick, TURNS, "ticks advanced")
	check(not GameState.ships.is_empty(), "no ships after %d turns" % TURNS)
	check(moves[0] > 0, "no ship moved in %d turns" % TURNS)
	# Ships are built over later frames (#91); finish them before comparing nodes to units.
	(world.get("_ship_presenter") as WorldShipPresenter).flush()
	check_eq(get_tree().get_nodes_in_group("world_ships").size(), GameState.ships.size(), "ship nodes match ships")
	var villages := 0
	for v in world.get_children():
		if String(v.name).begins_with("Village_"):
			villages += 1
	check(villages > 0, "no villages rendered")
	var labels := world.find_children("*", "Label3D", true, false)
	check(labels.all(func(l: Label3D) -> bool: return l.text != "?"), "no question-mark labels in the world (#90)")
	world.queue_free()
	await get_tree().process_frame
