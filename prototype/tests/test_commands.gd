extends "res://tests/test_suite.gd"
## Human and AI share PlayerCommand. A rejection leaves resources, slots and ships as they were.

func _run_tests() -> void:
	_test_spend_rules()
	var grid := WorldGrid.new()
	add_child(grid)
	GameSession.pending_player_count = 2
	GameSession.pending_new_game_grid_size = 40
	GameSession.start_new_game(grid)
	check(GameSession.players.size() >= 2, "a human and an AI settlement")
	var human_id := ""
	var ai_id := ""
	for pl in GameSession.players:
		var player: Player = pl
		if player.is_human:
			human_id = player.id
		elif ai_id.is_empty():
			ai_id = player.id
	check(not human_id.is_empty() and not ai_id.is_empty(), "both seats exist")
	GameState.spawn_starter_boats()
	_establish(grid)
	_test_same_rules(human_id, ai_id)
	_test_slots(human_id)
	_test_replay(human_id)
	_test_build_and_ships(human_id, ai_id)
	_test_events(human_id, ai_id)
	var tick := GameState.tick_count
	check(not GameState.perform_action("nobody", "advance_turn", {}), "unknown player does not advance")
	check(not GameState.perform_action(human_id, "not_a_command", {}), "unknown command is rejected")
	check_eq(GameState.tick_count, tick, "rejected commands do not pass a turn")
	GameState.clear_ships()
	GameSession.clear_tile_world()
	await get_tree().process_frame


## The command checks below are the established farm. A new game is still at sea until this runs.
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


func _test_spend_rules() -> void:
	check_eq(PlayerCommand.check_spend({"planks": 4, "iron": 2}, {"planks": 4, "iron": 2}), PlayerCommand.OK, "exact cost is payable")
	check_eq(PlayerCommand.check_spend({"planks": 4}, {"planks": -1}), PlayerCommand.NEGATIVE_AMOUNT, "negative amount")
	check_eq(PlayerCommand.check_spend({"planks": 1, "iron": 9}, {"planks": 2, "iron": 1}), PlayerCommand.INSUFFICIENT_RESOURCES, "one short resource rejects the whole cost")
	check_eq(PlayerCommand.check_spend({"planks": 4}, {"gold": 1}), PlayerCommand.UNKNOWN_ID, "unknown resource")
	check_eq(PlayerCommand.check_spend({"planks": 4}, {"planks": -1}), PlayerCommand.check_spend({"planks": 4}, {"planks": -1}), "the check does not depend on call order")


func _test_same_rules(human_id: String, ai_id: String) -> void:
	var bad := {"cost": {"planks": -3, "iron": 1}}
	var human := PlayerCommand.apply(human_id, "spend_resources", bad)
	var ai := PlayerCommand.apply(ai_id, "spend_resources", bad)
	check(not human.ok and not ai.ok, "both seats reject a negative spend")
	check_eq(human.reason, ai.reason, "human and AI get the same reason")
	check_eq(human.reason, PlayerCommand.NEGATIVE_AMOUNT, "the reason is a negative amount")
	var closed := {"slot_id": "SlotFarmer8", "active": true}
	check_eq(PlayerCommand.apply(human_id, "langhus_slot_toggle", closed).reason, PlayerCommand.apply(ai_id, "langhus_slot_toggle", closed).reason, "a closed farm is the same for both")


func _test_slots(human_id: String) -> void:
	var player := GameState.get_player(human_id)
	player.langhus_population = 1
	player.active_langhus_slots = {"SlotFarmer": true}
	var before := _slot_key(player)
	check(not GameState.perform_action(human_id, "langhus_slot_toggle", {"slot_id": "SlotNowhere", "active": true}), "unknown slot")
	check(not GameState.perform_action(human_id, "langhus_slot_toggle", {"slot_id": "SlotJarl", "active": true}), "the high seat stays empty")
	check(not GameState.perform_action(human_id, "langhus_slot_toggle", {"slot_id": "SlotFarmer4", "active": true}), "a farm that is not open yet")
	check(not GameState.perform_action(human_id, "langhus_slot_toggle", {"slot_id": "SlotFarmer", "active": true}), "the farm is already worked")
	check(not GameState.perform_action(human_id, "langhus_slot_click", {"slot_id": "SlotFarmer4"}), "a click cannot open a closed farm")
	check_eq(_slot_key(player), before, "rejected slot commands change nothing")
	check(not GameState.perform_action("nobody", "langhus_slot_toggle", {"slot_id": "SlotLumber", "active": true}), "unknown owner")
	check_eq(_slot_key(player), before, "another seat's slots stay put")


func _test_replay(human_id: String) -> void:
	var first := _scripted_slots(human_id)
	var second := _scripted_slots(human_id)
	check_eq(first, second, "the same commands leave the same workplaces")


func _scripted_slots(player_id: String) -> String:
	var player := GameState.get_player(player_id)
	player.langhus_population = 1
	player.active_langhus_slots = {"SlotFarmer": true}
	seed(11)
	GameState.perform_action(player_id, "langhus_slot_click", {"slot_id": "SlotLumber"})
	GameState.perform_action(player_id, "langhus_slot_toggle", {"slot_id": "SlotLumber", "active": true})
	return _slot_key(player)


func _test_build_and_ships(human_id: String, ai_id: String) -> void:
	var player := GameState.get_player(human_id)
	player.built_workplaces[PlayerConstants.LanghusSlot.SHIPBUILDER] = true
	var cost := BuildingConstants.get_ship_cost(2, true)
	for rid in cost:
		player.resources[rid] = int(cost[rid])
	var funds := player.resources.duplicate()
	var ships := GameState.ships.size()
	check(not GameState.perform_action(human_id, "build_ship", {"rom": 2, "with_sail": true}), "one family cannot crew a two-rom ship")
	check_eq(PlayerCommand.apply(human_id, "build_ship", {"rom": 2, "with_sail": true}).reason, PlayerCommand.INSUFFICIENT_CREW, "the refusal is the crew")
	_check_resources(player, funds, "crew refusal keeps the timber")
	check_eq(GameState.ships.size(), ships, "crew refusal builds nothing")
	check(not GameState.perform_action(human_id, "build_ship", {"rom": 1}), "a færing is not a paid build")
	check(not GameState.perform_action(human_id, "build_ship", {"rom": 9}), "unknown ship size")
	_check_resources(player, funds, "unknown builds spend nothing")
	player.resources["planks"] = 1
	var short := player.resources.duplicate()
	check(not GameState.perform_action(human_id, "spend_resources", {"cost": {"planks": 3, "iron": 1}}), "a short pile is not partly spent")
	_check_resources(player, short, "failed spend is atomic")
	check(not GameState.perform_action(ai_id, "spend_resources", {"cost": {"planks": -1}}), "AI cannot spend a negative amount")
	for rid in cost:
		player.resources[rid] = int(cost[rid])
	player.langhus_population = 4
	for family in player.get_families():
		family.ensure_people(human_id, GameState.tick_count)
	var paid := player.resources.duplicate()
	check(GameState.perform_action(human_id, "build_ship", {"rom": 2, "with_sail": true}), "a crewed ship is ordered and paid for")
	check_eq(GameState.ships.size(), ships, "the order does not launch a hull yet")
	for rid in cost:
		check_eq(player.get_resource(rid), int(paid[rid]) - int(cost[rid]), "paid %s in full" % rid)
	for _month in BuildingConstants.ship_build_turns(2):
		GameState.advance_ship_projects()
	check_eq(GameState.ships.size(), ships + 1, "one ship was added")
	var after := GameState.ships.size()
	check(not GameState.perform_action(human_id, "build_ship", {"rom": 2, "with_sail": true}), "a second ship is not built on empty stores")
	check_eq(GameState.ships.size(), after, "the failed build adds no ship")
	var unit: ShipUnit = null
	for ship in GameState.get_player_ships(_index_of(human_id)):
		if not ship.docked:
			unit = ship
			break
	check(unit != null, "the built ship is at sea")
	if unit == null:
		return
	var tile := unit.tile_pos
	check(not GameState.perform_action(ai_id, "launch_ship", {"ship_id": unit.id, "tile": Vector2i(1, 1)}), "the neighbour does not own the ship")
	check(not GameState.perform_action(human_id, "launch_ship", {"ship_id": unit.id, "tile": Vector2i(1, 1)}), "a ship already at sea is not launched twice")
	check_eq(unit.tile_pos, tile, "a rejected launch stays on its tile")
	check(not GameState.perform_action(human_id, "launch_ship", {"ship_id": 99999, "tile": Vector2i(1, 1)}), "unknown ship")


func _test_events(human_id: String, ai_id: String) -> void:
	var ships := GameState.get_player_ships(_index_of(human_id))
	check(not ships.is_empty(), "the built ship is still there")
	var unit: ShipUnit = ships[0]
	unit.event = {"type": "Trade", "target_player_id": ai_id, "data": {"cargo_resource": "wool", "cargo_amount": 4, "want_resource": "iron", "want_amount": 50}}
	unit.event_resolved = false
	unit.add_cargo("wool", 4)
	var owner := GameState.get_player(ai_id)
	owner.resources["iron"] = 0
	var before := owner.resources.duplicate()
	var wool := int(unit.cargo.get("wool", 0))
	check(not GameState.perform_action(human_id, "resolve_event", {"unit": unit, "choice": "yes"}), "only the visited settlement answers")
	check(not unit.event_resolved and not unit.returning, "the wrong owner does not consume the event")
	check(GameState.perform_action(ai_id, "resolve_event", {"unit": unit, "choice": "yes"}), "the host can answer")
	_check_resources(owner, before, "a trade the host cannot pay does not move goods")
	check_eq(int(unit.cargo.get("wool", 0)), wool, "the cargo stays aboard when the trade is refused")
	check(not GameState.perform_action(ai_id, "resolve_event", {"unit": unit, "choice": "yes"}), "the event is not resolved twice")
	_check_resources(owner, before, "the duplicate answer changes nothing")
	check(not GameState.perform_action(ai_id, "resolve_event", {"ship_id": 99999, "choice": "no"}), "unknown event ship")


func _index_of(player_id: String) -> int:
	for i in GameSession.players.size():
		var pl: Player = GameSession.players[i]
		if pl and pl.id == player_id:
			return i
	return -1


func _slot_key(player: Player) -> String:
	var names: PackedStringArray = PackedStringArray()
	for slot_id in player.active_langhus_slots.keys():
		names.append(str(slot_id))
	names.sort()
	return ",".join(names)


func _check_resources(player: Player, before: Dictionary, message: String) -> void:
	for rid in before:
		check_eq(int(player.resources.get(rid, -1)), int(before[rid]), "%s (%s)" % [message, rid])
	check_eq(player.resources.size(), before.size(), message)
