extends "res://tests/test_suite.gd"
## Collective honor gates new households and settlers. It is not spent, and the founding family stays.


func _run_tests() -> void:
	check(not FamilyDemographics.can_found_household(0), "zero honor blocks a new household")
	check(not FamilyDemographics.can_found_household(2), "two honor is short of the threshold")
	check(FamilyDemographics.can_found_household(3), "three honor founds a household")
	check(FamilyDemographics.can_found_household(4), "honor above the threshold still founds a household")
	_new_household_needs_honor()
	_remarriage_keeps_the_household()
	_siblings_stay_unmarried()
	_known_neighbor_only()
	_loaded_honor()


func _new_household_needs_honor() -> void:
	var matched := false
	for n in range(40):
		var home := "pair%d" % n
		var open := _run_pair(home, FamilyDemographics.NEW_HOUSEHOLD_HONOR, 25)
		if int(open.marriages) <= 0:
			continue
		matched = true
		var shut := _run_pair(home, 0, 25)
		check_eq(int(shut.marriages), 0, "zero honor blocks the marriage that would found a household")
		check(int(open.serial) > int(shut.serial), "enough honor founds the household")
		check(int(shut.population) >= 1, "the founding households are not dissolved")
		check_eq(int(open.honor), FamilyDemographics.NEW_HOUSEHOLD_HONOR, "founding a household does not spend honor")
		break
	check(matched, "enough honor founds a household for some pair")


func _remarriage_keeps_the_household() -> void:
	var matched := false
	for n in range(20):
		var owner := _widower("widow%d" % n)
		var year := TurnClock.TICKS_PER_YEAR
		var marriages := 0
		for y in range(1, 11):
			var events: Array[Dictionary] = FamilyDemographics.advance([owner], y * year, {})
			for event in events:
				if str(event.get("type", "")) == "marriage":
					marriages += 1
		if marriages > 0:
			matched = true
			check(owner.langhus_population >= 1, "the household with the child remains")
			for family in owner.families:
				check(family.family_id == "%s:his" % owner.id or family.family_id == "%s:hers" % owner.id, "remarriage into a household with children founds no new family")
			check_eq(owner.get_resource(ResourceConstants.Id.HONOR), 0, "remarriage into a household with children needs no honor")
			break
	check(matched, "a father with a child can remarry without honor")


func _siblings_stay_unmarried() -> void:
	var owner := Player.new("kin")
	owner.langhus_population = 1
	owner.resources[ResourceConstants.Id.HONOR] = 100
	var year := TurnClock.TICKS_PER_YEAR
	var house := Family.new()
	house.family_id = "kin:1"
	owner.families.append(house)
	house.add_person(-22 * year, "female", owner.id)
	house.add_person(-24 * year, "male", owner.id)
	owner.family_serial = 1
	var marriages := 0
	for y in range(1, 30):
		var events: Array[Dictionary] = FamilyDemographics.advance([owner], y * year, {})
		for event in events:
			if str(event.get("type", "")) == "marriage":
				marriages += 1
	check_eq(marriages, 0, "siblings do not marry")
	check(owner.langhus_population <= 1, "siblings do not found a household")


func _known_neighbor_only() -> void:
	var opened := false
	for n in range(30):
		var known := _cross(n, true, FamilyDemographics.NEW_HOUSEHOLD_HONOR)
		if int(known.marriages) <= 0:
			continue
		opened = true
		var poor := _cross(n, true, 0)
		var hidden := _cross(n, false, FamilyDemographics.NEW_HOUSEHOLD_HONOR)
		check_eq(int(poor.marriages), 0, "the man's settlement needs honor")
		check_eq(int(hidden.marriages), 0, "unknown settlements do not marry")
		check(int(known.serial) > 1, "the known neighbor founds the household")
		check_eq(int(known.honor), FamilyDemographics.NEW_HOUSEHOLD_HONOR, "a marriage abroad does not spend honor")
		break
	check(opened, "a known neighbor founds a household when his settlement has honor")


func _loaded_honor() -> void:
	var ids: Array = GameState.players.ids()
	if ids.is_empty():
		return
	var pid := str(ids[0])
	GameState.apply_loaded_state({"tick_count": 12, "settlement_honor": {pid: 4}})
	var loaded: Player = GameState.get_player(pid)
	check_eq(loaded.get_resource(ResourceConstants.Id.HONOR), 4, "saved honor loads")
	check(FamilyDemographics.can_found_household(FamilyDemographics.settlement_honor(loaded)), "loaded honor still opens a household")
	GameState.apply_loaded_state({"tick_count": 24})
	check_eq(GameState.get_player(pid).get_resource(ResourceConstants.Id.HONOR), 0, "a save without settlement honor loads as zero")
	check(not FamilyDemographics.can_found_household(FamilyDemographics.settlement_honor(GameState.get_player(pid))), "zero loaded honor blocks a new household")


func _run_pair(home: String, honor: int, years: int) -> Dictionary:
	var owner := _two_adults(home, honor)
	var year := TurnClock.TICKS_PER_YEAR
	var marriages := 0
	for y in range(1, years + 1):
		var events: Array[Dictionary] = FamilyDemographics.advance([owner], y * year, {})
		for event in events:
			if str(event.get("type", "")) == "marriage":
				marriages += 1
	return {
		"population": owner.langhus_population,
		"honor": owner.get_resource(ResourceConstants.Id.HONOR),
		"serial": owner.family_serial,
		"marriages": marriages,
	}


func _two_adults(home: String, honor: int) -> Player:
	var owner := Player.new(home)
	owner.langhus_population = 2
	owner.settlement_founded = true
	owner.longhouse_level = 8
	owner.resources[ResourceConstants.Id.HONOR] = honor
	var year := TurnClock.TICKS_PER_YEAR
	var hers := Family.new()
	hers.family_id = "%s:w" % home
	owner.families.append(hers)
	hers.add_person(-25 * year, "female", home)
	var his := Family.new()
	his.family_id = "%s:m" % home
	owner.families.append(his)
	his.add_person(-27 * year, "male", home)
	owner.family_serial = 2
	return owner


func _widower(home: String) -> Player:
	var owner := Player.new(home)
	owner.langhus_population = 2
	owner.settlement_founded = true
	owner.longhouse_level = 2
	owner.resources[ResourceConstants.Id.HONOR] = 0
	var year := TurnClock.TICKS_PER_YEAR
	var his := Family.new()
	his.family_id = "%s:his" % home
	owner.families.append(his)
	var man := his.add_person(-30 * year, "male", home)
	his.add_person(-8 * year, "female", home, null, man)
	var hers := Family.new()
	hers.family_id = "%s:hers" % home
	owner.families.append(hers)
	hers.add_person(-24 * year, "female", home)
	owner.family_serial = 2
	return owner


## Same ages and ids; only contact and the man's honor change.
func _cross(n: int, contacts_open: bool, man_honor: int) -> Dictionary:
	var woman_home := "west%d" % n
	var man_home := "east%d" % n
	var woman_side := _one_adult(woman_home, "female", 0)
	var man_side := _one_adult(man_home, "male", man_honor)
	var contacts := {}
	if contacts_open:
		contacts[woman_home] = [man_home]
		contacts[man_home] = [woman_home]
	var year := TurnClock.TICKS_PER_YEAR
	var marriages := 0
	for y in range(1, 20):
		var events: Array[Dictionary] = FamilyDemographics.advance([woman_side, man_side], y * year, contacts)
		for event in events:
			if str(event.get("type", "")) == "marriage":
				marriages += 1
	return {
		"man_pop": man_side.langhus_population,
		"woman_pop": woman_side.langhus_population,
		"honor": man_side.get_resource(ResourceConstants.Id.HONOR),
		"serial": man_side.family_serial,
		"marriages": marriages,
	}


func _one_adult(home: String, sex: String, honor: int) -> Player:
	var owner := Player.new(home)
	owner.langhus_population = 1
	owner.settlement_founded = true
	owner.longhouse_level = 4
	owner.resources[ResourceConstants.Id.HONOR] = honor
	var year := TurnClock.TICKS_PER_YEAR
	var house := Family.new()
	house.family_id = "%s:only" % home
	owner.families.append(house)
	house.add_person(-26 * year, sex, home)
	owner.family_serial = 1
	return owner
