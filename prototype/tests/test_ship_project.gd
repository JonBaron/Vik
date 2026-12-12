extends "res://tests/test_suite.gd"
## A paid hull is reserved in the naust and launched after its months are up (#135).


func _run_tests() -> void:
	_test_build_turns()
	_test_project_reserves_waits_and_launches()


func _test_build_turns() -> void:
	check_eq(BuildingConstants.ship_build_turns(2), 2, "2 rom takes 2 months")
	check_eq(BuildingConstants.ship_build_turns(3), 2, "3 rom takes 2 months")
	check_eq(BuildingConstants.ship_build_turns(4), 3, "4 rom takes 3 months")
	check_eq(BuildingConstants.ship_build_turns(8), 6, "8 rom takes 6 months")
	check_eq(ShipProject.restore({}).is_empty(), true, "a missing project stays empty")
	check(ShipProject.restore({"rom": 1, "reserved": {"planks": 4}}).is_empty(), "a færing is not a project")


func _test_project_reserves_waits_and_launches() -> void:
	var grid := WorldGrid.new()
	add_child(grid)
	GameSession.create_ai_only_session(grid, 135)
	GameState.spawn_starter_boats()
	_establish(grid)
	var player_id := GameState.get_player_id_at_index(0)
	var player := GameState.get_player(player_id)
	player.langhus_population = 12
	player.built_workplaces[PlayerConstants.LanghusSlot.SHIPBUILDER] = true
	for family in player.get_families():
		family.ensure_people(player_id, GameState.tick_count)
	for ship in GameState.get_player_ships(0):
		ship.docked = true
		ship.tile_pos = Vector2i(-1, -1)
		FamilyCrew.release(ship)
	var cost := BuildingConstants.get_ship_cost(2, true)
	for rid in cost:
		player.resources[str(rid)] = int(cost[rid]) + 40
	var before_ships := GameState.ships.size()
	var stock := player.resources.duplicate()
	check(GameState.perform_action(player_id, "build_ship", {"rom": 2, "with_sail": true}), "the order is accepted")
	check_eq(GameState.ships.size(), before_ships, "no hull on the order turn")
	check_eq(int(player.ship_project.get("turns_left", 0)), 2, "two months remain")
	for rid in cost:
		check_eq(player.get_resource(str(rid)), int(stock[rid]) - int(cost[rid]), "reserved %s" % rid)
	var held := player.resources.duplicate()
	check(not GameState.perform_action(player_id, "build_ship", {"rom": 2, "with_sail": true}), "the yard takes one order")
	check_eq(player.resources, held, "a refused second order spends nothing")
	GameState.advance_ship_projects()
	check_eq(int(player.ship_project.get("turns_left", -1)), 1, "one month of work")
	check_eq(GameState.ships.size(), before_ships, "still on the stocks")
	var saved: Dictionary = SaveSystem._serialize_game_state()
	player.ship_project = {}
	GameState.apply_loaded_state(saved)
	player = GameState.get_player(player_id)
	check_eq(int(player.ship_project.get("turns_left", -1)), 1, "the month count reloads")
	check_eq(GameState.ships.size(), before_ships, "loading does not launch a hull")
	_set_crew_home(player, false)
	GameState.advance_ship_projects()
	check_eq(GameState.ships.size(), before_ships, "no crew means the hull stays")
	check(ShipProject.is_ready(player.ship_project), "the time is up while the crew is away")
	_set_crew_home(player, true)
	GameState.advance_ship_projects()
	check_eq(GameState.ships.size(), before_ships + 1, "the hull launches once")
	check(player.ship_project.is_empty(), "the yard is free")
	GameState.advance_ship_projects()
	check_eq(GameState.ships.size(), before_ships + 1, "another month does not launch a second hull")
	var idle := player.resources.duplicate()
	check(not GameState.perform_action(player_id, "cancel_ship_project"), "nothing to cancel")
	check_eq(player.resources, idle, "a cancel with no order changes nothing")
	for rid in cost:
		player.resources[str(rid)] = int(cost[rid]) + int(player.get_resource(str(rid)))
	check(GameState.perform_action(player_id, "build_ship", {"rom": 2, "with_sail": true}), "a new order starts")
	var busy := GameState.ships.size()
	AiShipBuilder.try_build(0)
	check_eq(GameState.ships.size(), busy, "AI does not start a second hull")
	check(not player.ship_project.is_empty(), "AI leaves the open order")
	var reserved_planks := player.get_resource("planks")
	check(GameState.perform_action(player_id, "cancel_ship_project"), "the order can be cancelled")
	check(player.ship_project.is_empty(), "cancel clears the yard")
	check_eq(GameState.ships.size(), busy, "cancel launches nothing")
	check_eq(player.get_resource("planks"), reserved_planks + int(cost["planks"]), "cancel returns the planks")
	GameState.clear_ships()
	GameSession.clear_tile_world()


func _set_crew_home(player: Player, home: bool) -> void:
	for family in player.families:
		for person in family.people:
			person.return_home_tick = -1 if home else 99999


func _establish(grid: WorldGrid) -> void:
	var sites := SettlementSite.packed_centers(grid)
	for index in GameSession.players.size():
		var ships := GameState.get_player_ships(index)
		var owner := GameState.get_player(GameState.get_player_id_at_index(index))
		if owner == null or ships.is_empty():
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
