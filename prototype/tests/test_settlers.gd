extends "res://tests/test_suite.gd"
## Small settlements grow by settlers on visiting outside ships, and a færing needs one man.


func _run_tests() -> void:
	check_eq(FamilyCrew.required_count(FamilyCrew.STARTER_BOAT_ROM), 1, "a færing is sailed by one man")
	check_eq(FamilyCrew.required_count(2), ShipCrewSpec.crew(2), "bigger ships need their full crew")
	check_eq(BuildingConstants.choose_ai_ship_rom(4, 0, [FamilyCrew.STARTER_BOAT_ROM], 1 + ShipCrewSpec.crew(2)), 2, "the færing takes one man from the crew for a new ship")
	check_eq(BuildingConstants.choose_ai_ship_rom(4, 0, [FamilyCrew.STARTER_BOAT_ROM], ShipCrewSpec.crew(2)), 0, "no new ship without crew beside the færing")

	var pid: String = GameState.players.ids()[0] if not GameState.players.ids().is_empty() else ""
	if pid.is_empty():
		return
	var p: Player = GameState.get_player(pid)
	var saved: Dictionary = p.resources.duplicate()
	var saved_pop: int = p.langhus_population
	p.resources = {"crops": 0}
	var ev: Dictionary = Events._generate_work_seekers_event(pid)
	check_eq(str(ev.get("type", "")), "WorkSeekers", "settlers come even to a settlement with nothing to give")
	var resolver := AiEventResolver.new()
	p.langhus_population = 1
	p.resources = {"crops": 0, "honor": 0}
	check(not resolver._can_feed_one_more(pid), "AI turns settlers away without food")
	p.resources = {"crops": 2 * AiDecisionEngine.FOOD_BUFFER_PER_FAMILY, "honor": 0}
	check(resolver._can_feed_one_more(pid), "food for one more family is unchanged")
	check(not resolver._can_receive_settlers(pid), "AI turns settlers away without honor")
	var unit := ShipUnit.new(99, "Gjest", 2)
	unit.event = ev
	var crops_before: int = p.get_resource("crops")
	Events.apply_event_choice(unit, "yes", pid)
	check_eq(p.langhus_population, 1, "settlers stay away without honor")
	check_eq(p.get_resource("crops"), crops_before, "a refused settler takes no goods")
	check_eq(p.get_resource("honor"), 0, "honor stays at zero")
	p.resources["honor"] = FamilyDemographics.NEW_HOUSEHOLD_HONOR
	p.settlement_founded = true
	p.longhouse_level = 2
	check(resolver._can_receive_settlers(pid), "AI takes settlers in with food and honor")
	var paid := ShipUnit.new(100, "Gjest", 2)
	paid.event = ev.duplicate(true)
	Events.apply_event_choice(paid, "yes", pid)
	check_eq(p.langhus_population, 2, "settlers become a new family")
	check_eq(p.get_resource("honor"), FamilyDemographics.NEW_HOUSEHOLD_HONOR, "honor is not spent on settlers")
	p.resources = saved
	p.langhus_population = saved_pop
	p.sync_families()
