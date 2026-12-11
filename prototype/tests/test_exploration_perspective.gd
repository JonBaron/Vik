extends "res://tests/test_suite.gd"

func _run_tests() -> void:
	var sim := GameSimulation.new()
	sim.start(self, 42)
	var perspective := ExplorationPerspective.new()
	check_eq(ExplorationPerspective.start_player_id(false, "", "p1"), "p1", "AI-only starts as player 1 (#87)")
	check_eq(ExplorationPerspective.start_player_id(true, "me", "p1"), "me", "human game starts as the human")
	var before := GameState.serialize_exploration()
	var owner_id := GameState.get_player_id_at_index(0)
	var owner := GameState.get_player(owner_id)
	var other_id := GameState.get_player_id_at_index(1)
	var a := ShipUnit.new(10000, "A", 2)
	var b := ShipUnit.new(10001, "B", 2)
	a.home_player_index = 0
	b.home_player_index = 0
	perspective.select_ship(a)
	check_eq(perspective.player_id, owner_id, "Select owner of first ship")
	check(perspective.knowledge() == owner.exploration, "Shared farm knowledge")
	perspective.select_ship(b)
	check_eq(perspective.player_id, owner_id, "Second ship shares perspective")
	check(perspective.ship_visible(a), "Own ship visible")
	var unknown := Vector2i(-1, -1)
	for x in sim.grid.grid_size:
		for y in sim.grid.grid_size:
			if not owner.exploration.is_discovered(Vector2i(x, y)):
				unknown = Vector2i(x, y)
				break
		if unknown.x >= 0:
			break
	check(unknown.x >= 0, "Initial map not fully known")
	b.home_player_index = 1
	b.tile_pos = unknown
	check(not perspective.ship_visible(b), "Unknown foreign ship hidden")
	check_eq(perspective.tile_state(unknown), 0, "Unknown terrain hidden")
	perspective.select_ship(b)
	check_eq(perspective.player_id, other_id, "Switch to other farm")
	var foreign := ShipUnit.new(10002, "F", 2)
	foreign.is_outside = true
	foreign.tile_pos = unknown
	perspective.select_ship(foreign)
	check_eq(perspective.player_id, other_id, "Foreign ship keeps the perspective (#85)")
	perspective.select_ship(null)
	check_eq(perspective.player_id, other_id, "Unknown ship keeps the perspective (#85)")
	perspective.player_id = owner_id
	check(not perspective.can_follow(foreign), "Cannot follow an unseen foreign ship")
	check(perspective.can_follow(b), "Can follow another farm's ship (switches to it)")
	perspective.player_id = ""
	check(perspective.can_follow(foreign), "Observer follows anything")
	check_eq(perspective.tile_state(unknown), 2, "Observer sees all")
	check_eq(GameState.serialize_exploration(), before, "No mutation on perspective switching")
	sim.finish()
