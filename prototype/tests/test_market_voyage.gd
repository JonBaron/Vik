extends "res://tests/test_suite.gd"

func _run_tests() -> void:
	_ensure_session()
	_test_refusals()
	_test_phases()
	_test_market_month()
	_test_departure()


func _test_refusals() -> void:
	var pid: String = GameState.players.ids()[0]
	var owner: Player = GameState.get_player(pid)
	var saved: Dictionary = owner.resources.duplicate()
	owner.resources["fish"] = 2
	owner.resources["crops"] = 0
	owner.resources["lumber"] = 4
	var ship := _docked(pid, 3, true)
	var winter := GameState.tick_count
	GameState.tick_count = 9
	var refused: Dictionary = PlayerCommand.apply(pid, "market_voyage", {"ship_id": ship.id, "export_resource": "lumber", "export_amount": 1, "import_max_amount": 1, "import_resource": "iron"})
	check_eq(str(refused.reason), PlayerCommand.UNAVAILABLE, "winter keeps the ship home")
	check_eq(owner.get_resource("fish"), 2, "a winter refusal keeps the food")
	GameState.tick_count = winter
	var negative: Dictionary = PlayerCommand.apply(pid, "market_voyage", {"ship_id": ship.id, "export_resource": "lumber", "export_amount": -1, "import_resource": "iron", "import_max_amount": 0})
	check_eq(str(negative.reason), PlayerCommand.NEGATIVE_AMOUNT, "a negative cargo is refused")
	var empty: Dictionary = PlayerCommand.apply(pid, "market_voyage", {"ship_id": ship.id, "export_amount": 0, "import_max_amount": 0})
	check(not empty.ok, "a voyage with nothing to trade is refused")
	var unrigged := _docked(pid, 3, false)
	var no_rig: Dictionary = PlayerCommand.apply(pid, "market_voyage", {"ship_id": unrigged.id, "export_resource": "lumber", "export_amount": 1, "import_max_amount": 0})
	check(not no_rig.ok, "an unrigged hull stays home")
	var hungry: Dictionary = PlayerCommand.apply(pid, "market_voyage", {"ship_id": ship.id, "export_resource": "fish", "export_amount": 3, "import_max_amount": 0})
	check_eq(str(hungry.reason), PlayerCommand.INSUFFICIENT_RESOURCES, "exported food still needs two supplies")
	check_eq(owner.get_resource("fish"), 2, "a short store is not touched")
	owner.resources["fish"] = 4
	var no_crew: Dictionary = PlayerCommand.apply(pid, "market_voyage", {"ship_id": ship.id, "export_resource": "lumber", "export_amount": 1, "import_resource": "iron", "import_max_amount": 1})
	check_eq(str(no_crew.reason), PlayerCommand.INSUFFICIENT_CREW, "no crew means no departure")
	check_eq(owner.get_resource("lumber"), 4, "a crew refusal spends nothing")
	check(ship.docked, "the ship is still ashore")
	ship.market_phase = MarketVoyage.PHASE_OUTBOUND
	ship.task = ShipUnit.TASK_MARKET
	var early: Dictionary = Market.execute_sell(pid, ship.id, "lumber", 1)
	check(not early.ok, "the market is closed until the ship arrives")
	check(not VoyageRules.should_turn_home(ship, 40), "a market voyage is not sent home by the season")
	owner.resources = saved
	GameState.fleet.remove(ship)
	GameState.fleet.remove(unrigged)


func _test_phases() -> void:
	var ship := _docked(GameState.players.ids()[0], 3, true)
	ship.task = ShipUnit.TASK_MARKET
	ship.market_phase = MarketVoyage.PHASE_OUTBOUND
	ship.docked = false
	ship.tile_pos = Vector2i(-1, -1)
	for _month in 3:
		MarketVoyage.advance(ship)
	check_eq(ship.market_phase, Market.PHASE_AT_MARKET, "three months out, then the market")
	check(not ship.market_done, "the trade has not happened yet")
	var before: Dictionary = ship.to_dict()
	var restored: ShipUnit = ShipUnit.from_dict(before)
	check_eq(restored.market_phase, Market.PHASE_AT_MARKET, "the market month is saved")
	check_eq(restored.market_months, 0, "the month counter is saved")
	MarketVoyage.advance(ship)
	check(ship.market_done, "the market month trades once")
	check_eq(ship.market_phase, Market.PHASE_AT_MARKET, "the ship stays at the market that month")
	var traded: Dictionary = ship.to_dict()
	check(bool(ShipUnit.from_dict(traded).market_done), "the traded flag is saved")
	MarketVoyage.advance(ship)
	check_eq(ship.market_phase, MarketVoyage.PHASE_INBOUND, "the next month starts the voyage home")
	check_eq(ship.market_months, 1, "the first return month is counted")
	MarketVoyage.advance(ship)
	MarketVoyage.advance(ship)
	check_eq(ship.market_phase, MarketVoyage.PHASE_REENTRY, "three months back, then the edge")
	check(MarketVoyage.is_off_map(ship), "the ship is absent until the edge is free")
	check(ship.tile_pos not in GameState.fleet.occupied_tiles(), "an absent ship blocks no tile")
	GameState.fleet.remove(ship)


func _test_market_month() -> void:
	var pid: String = GameState.players.ids()[0]
	var owner: Player = GameState.get_player(pid)
	var saved: Dictionary = owner.resources.duplicate()
	var index := _index_of(pid)
	Market.reset()
	owner.resources["silver"] = 20
	var ship := _docked(pid, 3, true)
	ship.docked = false
	ship.task = ShipUnit.TASK_MARKET
	ship.market_phase = Market.PHASE_AT_MARKET
	ship.market_plan = {"export": "", "export_amount": 0, "import": "planks", "import_max": 10}
	ship.home_player_index = index
	MarketVoyage.advance(ship)
	check_eq(owner.get_resource("silver"), 0, "the purse buys four planks and no more")
	check_eq(int(ship.cargo.get("planks", 0)), 4, "the quote stops when the silver runs out")
	check(ship.voyage_traded, "a purchase is a trade")
	var silver_after: int = owner.get_resource("silver")
	var copy: ShipUnit = ShipUnit.from_dict(ship.to_dict())
	GameState.fleet.remove(ship)
	GameState.fleet.add(copy)
	MarketVoyage.advance(copy)
	check_eq(owner.get_resource("silver"), silver_after, "loading the market month does not buy again")
	check_eq(copy.market_phase, MarketVoyage.PHASE_INBOUND, "the saved month still ends on time")
	owner.resources = saved
	GameState.fleet.remove(copy)


func _test_departure() -> void:
	var grid := _founded_world()
	var pid: String = GameState.get_player_id_at_index(0)
	var owner: Player = GameState.get_player(pid)
	owner.exploration.reveal(grid, Vector2i(grid.grid_size / 2, grid.grid_size / 2), 24)
	_add_crew(owner, 8)
	Market.reset()
	owner.resources["fish"] = 2
	owner.resources["crops"] = 3
	owner.resources["lumber"] = 5
	owner.resources["silver"] = 0
	var ship := _docked(pid, 3, true)
	var result: Dictionary = PlayerCommand.apply(pid, "market_voyage", {
		"ship_id": ship.id,
		"export_resource": "lumber",
		"export_amount": 4,
		"import_resource": "crops",
		"import_max_amount": 2,
	})
	check(result.ok, "a rigged ship with food and cargo can leave (%s)" % str(result.reason))
	check_eq(owner.get_resource("fish"), 0, "the supplies are fish first")
	check_eq(owner.get_resource("lumber"), 1, "the export leaves the store")
	check_eq(int(ship.cargo.get("lumber", 0)), 4, "the export is aboard")
	check_eq(ship.crew_ids.size(), ShipCrewSpec.crew(3), "the crew is aboard")
	check_eq(ship.market_phase, MarketVoyage.PHASE_TO_EDGE, "the first task is the known edge")
	check(owner.exploration.is_discovered(ship.market_edge), "the edge was already known")
	var edge: Vector2i = ship.market_edge
	MarketVoyage.leave_map(ship)
	check(MarketVoyage.is_off_map(ship), "past the edge the ship leaves the map")
	check_eq(ship.id, int(ship.to_dict().id), "the ship keeps its id")
	var blocker := _docked(pid, 3, true)
	blocker.docked = false
	blocker.tile_pos = edge
	for _month in 7:
		MarketVoyage.advance(ship)
	check_eq(ship.market_phase, MarketVoyage.PHASE_REENTRY, "seven months off the map, still waiting")
	check(ship.tile_pos.x < 0, "an occupied edge keeps the ship outside")
	blocker.tile_pos = Vector2i(1, 1)
	MarketVoyage.advance(ship)
	check_eq(ship.tile_pos, edge, "a free edge lets the ship back in")
	check(ship.returning, "the ship sails home from the edge")
	check(ship.voyage_traded, "the lumber was sold")
	var crops_before: int = owner.get_resource("crops")
	var honor_before: int = owner.get_resource("honor")
	GameState.dock_ship(ship)
	check(ship.docked, "the ship is home")
	check(ship.crew_ids.is_empty(), "the crew comes ashore only at home")
	check(owner.get_resource("crops") > crops_before, "the purchased grain is unloaded")
	check_eq(owner.get_resource("honor"), honor_before + 3, "a traded voyage pays the usual honor once")
	GameState.dock_ship(ship)
	check_eq(owner.get_resource("honor"), honor_before + 3, "homecoming honor is not paid twice")
	_cleanup(grid)


func _docked(player_id: String, rom: int, rig: bool) -> ShipUnit:
	var unit: ShipUnit = GameState.fleet.create("Knarr", rom, Vector2i(-1, -1), 0.0, -1)
	unit.home_player_index = _index_of(player_id)
	unit.docked = true
	if rig:
		unit.mount_full_rig()
	GameState.fleet.add(unit)
	var owner: Player = GameState.get_player(player_id)
	owner.ships.append(unit.id)
	return unit


func _add_crew(owner: Player, count: int) -> void:
	var home: Family = owner.families[0]
	for i in count:
		home.people.append(FamilyPerson.create("voyage_%d" % i, -240, "male", home.family_id, owner.id))


func _index_of(player_id: String) -> int:
	for i in GameSession.players.size():
		var person: Player = GameSession.players[i]
		if person and person.id == player_id:
			return i
	return -1


func _ensure_session() -> void:
	var owner: Player = GameState.get_player(GameState.players.ids()[0])
	if _index_of(owner.id) < 0:
		GameSession.players.append(owner)


func _founded_world() -> WorldGrid:
	GameState.clear_ships()
	var grid := WorldGrid.new()
	add_child(grid)
	GameSession.create_ai_only_session(grid, 4)
	GameState.spawn_starter_boats()
	var sites := SettlementSite.packed_centers(grid)
	var landings := SettlementSite.open_landings(grid, sites[0])
	var seeker: ShipUnit = GameState.get_player_ships(0)[0]
	var owner := GameState.get_player(GameState.get_player_id_at_index(0))
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			owner.exploration.reveal(grid, sites[0] + Vector2i(dx, dy), 0)
	owner.exploration.reveal(grid, landings[0], 1)
	seeker.tile_pos = landings[0]
	check(PlayerCommand.apply(owner.id, "found_settlement", {"ship_id": seeker.id, "center": sites[0]}).ok, "the farm exists")
	return grid


func _cleanup(grid: WorldGrid) -> void:
	GameState.clear_ships()
	GameSession.clear_tile_world()
	grid.free()
