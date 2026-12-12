extends "res://tests/test_suite.gd"
## #188: net production value, reserves and sticky investment goals.


func _run_tests() -> void:
	_test_monthly_net_and_build_score()
	_test_reserves_and_spendable()
	_test_goal_sticky_until_built()
	_test_goal_survives_save()
	_test_full_engine_startup_year()
	_test_market_swap_respects_reserve()


func _values(table: Dictionary) -> Callable:
	return func(rid: String) -> float:
		return float(table.get(rid, 1.0))


func _test_monthly_net_and_build_score() -> void:
	var values := {
		ResourceConstants.Id.LUMBER: 1.0,
		ResourceConstants.Id.PLANKS: 3.0,
		ResourceConstants.Id.WOOL: 1.0,
		ResourceConstants.Id.CLOTH: 2.0,
		ResourceConstants.Id.SAIL: 5.0,
		ResourceConstants.Id.CROPS: 1.0,
	}
	var res := {ResourceConstants.Id.LUMBER: 10}
	# Carpenter: 2 planks out @3 − 2 lumber @1 = 4 net per turn.
	check_eq(AiInvestment.monthly_net_value("SlotCarpenter", res, _values(values)), 4.0, "carpenter net")
	# Build score: 12*4 − cost_of(SlotCarpenter) valued locally.
	var carpenter_cost := Workplace.cost_of("SlotCarpenter")
	var spend := 0.0
	for rid in carpenter_cost:
		spend += float(carpenter_cost[rid]) * float(values.get(str(rid), 1.0))
	check_eq(AiInvestment.build_score("SlotCarpenter", res, _values(values)), 48.0 - spend, "carpenter build score")
	var free_net := AiInvestment.monthly_net_value("SlotLumber", {}, _values(values))
	check_eq(free_net, 2.0, "logging 2 lumber @1")
	check_eq(AiInvestment.build_score("SlotLumber", {}, _values(values)), 24.0, "free slot has no build cost")


func _test_reserves_and_spendable() -> void:
	var p := Player.new("inv", false, "Inv", 0)
	p.settlement_founded = true
	p.longhouse_level = 1
	p.resources[ResourceConstants.Id.LUMBER] = 7
	p.resources[ResourceConstants.Id.PLANKS] = 0
	p.ai_investment_goal = "SlotShipbuilder"
	var mats := AiInvestment.goal_materials(p, "SlotShipbuilder")
	check_eq(int(mats.get(ResourceConstants.Id.LUMBER, 0)), 10, "shipwright reserves 10 lumber")
	check_eq(int(mats.get(ResourceConstants.Id.PLANKS, 0)), 6, "shipwright reserves 6 planks")
	check_eq(AiInvestment.spendable(p, "SlotShipbuilder", ResourceConstants.Id.LUMBER), 0, "7 lumber all reserved")
	p.resources[ResourceConstants.Id.LUMBER] = 15
	check_eq(AiInvestment.spendable(p, "SlotShipbuilder", ResourceConstants.Id.LUMBER), 5, "5 lumber free after 10 reserved")
	p.resources[ResourceConstants.Id.LUMBER] = 3
	p.langhus_population = 1
	p.longhouse_level = 1
	p.ai_investment_goal = AiInvestment.GOAL_LONGHOUSE
	check_eq(int(AiInvestment.goal_materials(p, AiInvestment.GOAL_LONGHOUSE).get(ResourceConstants.Id.LUMBER, 0)), 5,
		"housing reserves five lumber while full")


func _test_goal_sticky_until_built() -> void:
	var grid := _founded_world()
	var pid := GameState.get_player_id_at_index(0)
	var player := GameState.get_player(pid)
	player.built_workplaces["SlotFarmer"] = true
	player.resources[ResourceConstants.Id.LUMBER] = 20
	player.resources[ResourceConstants.Id.PLANKS] = 10
	player.resources[ResourceConstants.Id.CROPS] = 20
	player.ai_investment_goal = "SlotCarpenter"
	var value_of := func(rid: String) -> float:
		return PlayerValueModel.get_subjective_value(pid, rid)
	check_eq(AiInvestment.pick_workplace_goal(player, value_of), "SlotCarpenter", "sticky goal is kept while incomplete")
	AiInvestment.pursue(pid)
	check(Workplace.is_built(player, "SlotCarpenter"), "pursue builds the carpenter")
	check(player.is_slot_active("SlotCarpenter"), "pursue staffs the carpenter")
	check(player.ai_investment_goal.is_empty(), "goal clears when complete")
	_cleanup(grid)


func _test_goal_survives_save() -> void:
	var grid := _founded_world()
	var pid := GameState.get_player_id_at_index(0)
	var player := GameState.get_player(pid)
	player.ai_investment_goal = "SlotWeaver"
	var saved: Dictionary = SaveSystem._serialize_game_state()
	player.ai_investment_goal = ""
	GameState.apply_loaded_state(saved)
	check_eq(GameState.get_player(pid).ai_investment_goal, "SlotWeaver", "goal reloads")
	_cleanup(grid)


## All 12 founding months: full AiDecisionEngine keeps the family alive and plants the field (#188).
func _test_full_engine_startup_year() -> void:
	var engine := AiDecisionEngine.new()
	for month in range(TurnClock.TICKS_PER_YEAR):
		var grid := _founded_world()
		var pid := GameState.get_player_id_at_index(0)
		var player := GameState.get_player(pid)
		check_eq(player.get_resource(ResourceConstants.Id.CROPS), 5, "engine month %d: five crops" % month)
		check_eq(player.get_resource(ResourceConstants.Id.LUMBER), 0, "engine month %d: no lumber yet" % month)
		var alive := true
		for step in range(24):
			engine.process_all_ai_decisions()
			GameState.economy.process_turn(month + step)
			if player.langhus_population < 1:
				alive = false
				break
		check(alive, "engine month %d: family survives two years" % month)
		check(Workplace.is_built(player, "SlotFarmer"), "engine month %d: field built" % month)
		var food := SettlementEconomy.food_in(player.resources)
		var buffer := player.langhus_population * (SettlementEconomy.FOOD_PER_FAMILY_PER_YEAR / 2)
		check(player.is_slot_active("SlotFarmer") or food >= buffer,
			"engine month %d: field staffed or food buffer held (food=%d need=%d)" % [month, food, buffer])
		_cleanup(grid)


## Building another workplace must not spend lumber reserved for the sticky goal.
func _test_market_swap_respects_reserve() -> void:
	var grid := _founded_world()
	var pid := GameState.get_player_id_at_index(0)
	var player := GameState.get_player(pid)
	player.built_workplaces["SlotFarmer"] = true
	player.resources[ResourceConstants.Id.LUMBER] = 10
	player.resources[ResourceConstants.Id.PLANKS] = 2
	player.ai_investment_goal = "SlotShipbuilder"
	var lumber_before := player.get_resource(ResourceConstants.Id.LUMBER)
	check(not AiWorkplace.staff(pid, "SlotCarpenter"), "staff refuses carpenter while shipwright lumber is reserved")
	check(not Workplace.is_built(player, "SlotCarpenter"), "carpenter was not built from reserved stock")
	check_eq(player.get_resource(ResourceConstants.Id.LUMBER), lumber_before, "reserved lumber untouched")
	check_eq(player.ai_investment_goal, "SlotShipbuilder", "goal stays")
	_cleanup(grid)


func _founded_world() -> WorldGrid:
	var grid := WorldGrid.new()
	add_child(grid)
	GameSession.create_ai_only_session(grid, 4)
	GameState.spawn_starter_boats()
	var sites := SettlementSite.packed_centers(grid)
	var landings := SettlementSite.open_landings(grid, sites[0])
	var ship: ShipUnit = GameState.get_player_ships(0)[0]
	var owner := GameState.get_player(GameState.get_player_id_at_index(0))
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			owner.exploration.reveal(grid, sites[0] + Vector2i(dx, dy), 0)
	owner.exploration.reveal(grid, landings[0], 1)
	ship.tile_pos = landings[0]
	check(PlayerCommand.apply(GameState.get_player_id_at_index(0), "found_settlement", {
		"ship_id": ship.id, "center": sites[0]}).ok, "the farm exists")
	return grid


func _cleanup(grid: WorldGrid) -> void:
	GameState.clear_ships()
	GameSession.clear_tile_world()
	grid.free()
