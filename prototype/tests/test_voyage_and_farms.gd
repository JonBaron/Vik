extends "res://tests/test_suite.gd"
## Run: godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_voyage_and_farms.gd
## Issue #10: crews are away one winter at most, and farms open as a settlement grows.


func _run_tests() -> void:
	_test_seasons()
	_test_turn_home()
	_test_away_all_year()
	_test_farmer_slots()
	_test_farms_follow_population()


func _test_seasons() -> void:
	for tick in 3 * TurnClock.TICKS_PER_YEAR:
		var clock := TurnClock.new()
		for i in tick:
			clock.advance()
		check_eq(VoyageRules.season_at(tick), clock.season, "season_at(%d) matches the turn clock" % tick)
	check(not VoyageRules.can_set_out(VoyageRules.WINTER), "No ship sets out in winter")
	for season in [1, 2, 3]:
		check(VoyageRules.can_set_out(season), "Ships set out in season %d" % season)


func _test_turn_home() -> void:
	var start := _first_tick_of(1)
	var unit := ShipUnit.new(1, "Test", 2)
	unit.launched_tick = start
	var turned := -1
	for tick in range(start, start + 3 * TurnClock.TICKS_PER_YEAR):
		if VoyageRules.should_turn_home(unit, tick):
			turned = tick
			break
	check(turned > 0, "A spring voyage turns home")
	check_eq(VoyageRules.winters_since(start, turned), 1, "The crew has been away one winter when it turns home")
	check_eq(VoyageRules.season_at(turned), VoyageRules.AUTUMN, "It turns home when autumn comes again")
	var autumn_start := _first_tick_of(VoyageRules.AUTUMN)
	unit.launched_tick = autumn_start
	check(not VoyageRules.should_turn_home(unit, autumn_start + 1), "A ship that just set out in autumn keeps going")
	unit.returning = true
	check(not VoyageRules.should_turn_home(unit, autumn_start + 2 * TurnClock.TICKS_PER_YEAR), "Already returning")
	unit.returning = false
	unit.docked = true
	check(not VoyageRules.should_turn_home(unit, autumn_start + 2 * TurnClock.TICKS_PER_YEAR), "Docked ships stay home")


func _test_away_all_year() -> void:
	var fleet: Array[ShipUnit] = []
	var long_trip := ShipUnit.new(1, "Lang", 2)
	long_trip.launched_tick = 0
	long_trip.crew_ids = ["a", "b"]
	var short_trip := ShipUnit.new(2, "Kort", 2)
	short_trip.launched_tick = 5
	short_trip.crew_ids = ["c"]
	var home := ShipUnit.new(3, "Hjemme", 2)
	home.launched_tick = 0
	home.docked = true
	home.crew_ids = ["d"]
	fleet.append_array([long_trip, short_trip, home])
	var away := FamilyCrew.away_all_year_ids(fleet, TurnClock.TICKS_PER_YEAR)
	check(away.has("a") and away.has("b"), "Crew away a whole year counts as away")
	check(not away.has("c"), "Crew that left this year is not away all year")
	check(not away.has("d"), "Crew of a docked ship is home")


func _test_farmer_slots() -> void:
	check_eq(SettlementEconomy.farmer_slots(1).size(), SettlementEconomy.BASE_FARMER_SLOTS, "Small settlements have the base farms")
	var last := 0
	for pop in range(1, 40):
		var farms := SettlementEconomy.farmer_slots(pop)
		check(farms.size() >= last, "Farms never close as population grows (%d)" % pop)
		last = farms.size()
		var food: int = farms.size() * SettlementEconomy.RESOURCES_PER_SLOT_PER_TURN
		if farms.size() < ResourceConstants.FARMER_SLOTS.size():
			check(food >= pop * SettlementEconomy.FOOD_PER_FAMILY, "%d families can be fed by %d farms" % [pop, farms.size()])
		for sid in farms:
			check_eq(ResourceConstants.SLOT_TO_RESOURCE_ID.get(sid, ""), ResourceConstants.Id.CROPS, "%s grows crops" % sid)


func _test_farms_follow_population() -> void:
	var registry := PlayerRegistry.new()
	var p := Player.new("ai_0")
	registry._players["ai_0"] = p
	var economy := SettlementEconomy.new(registry)
	p.langhus_population = 9
	check(not economy.set_slot_active("ai_0", "SlotFarmer4", true), "Fourth farm is closed for 9 families")
	p.langhus_population = 12
	check(economy.set_slot_active("ai_0", "SlotFarmer4", true), "Fourth farm opens at 12 families")
	p.langhus_population = 9
	economy._close_unopened_farms("ai_0")
	check(not p.is_slot_active("SlotFarmer4"), "Farm closes when the settlement shrinks")


func _first_tick_of(season: int) -> int:
	var tick := 1
	while not (VoyageRules.season_at(tick) == season and VoyageRules.season_at(tick - 1) != season):
		tick += 1
	return tick
