extends "res://tests/test_suite.gd"
## Run: godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_shipwreck_crew.gd


func _run_tests() -> void:
	var owner := Player.new("test")
	owner.langhus_population = 10
	owner.sync_families()
	for f in owner.families:
		f.ensure_people(owner.id, 0)
	var fleet: Array[ShipUnit] = []
	var a := ShipUnit.new(1, "A", 2)
	var b := ShipUnit.new(2, "B", 2)
	var crew_size := ShipCrewSpec.crew(2)
	check(FamilyCrew.assign(a, owner, fleet, 0), "Crew A assigned")
	fleet.append(a)
	check(FamilyCrew.assign(b, owner, fleet, 0), "Crew B assigned")
	fleet.append(b)
	var dead_id := a.crew_ids[0]
	var dead := FamilyCrew.find_person(owner, dead_id)
	var spouse := FamilyCrew.find_person(owner, dead.partner_id)
	var dead_outcome := ShipwreckCrewOutcomes.resolve(a, owner, 10, 42, 0.0)
	check_eq(dead_outcome.died.size(), crew_size, "Forced casualties")
	check(dead.death_tick == 10 and dead.death_cause == "shipwreck" and dead.death_ship_id == a.id, "Death history recorded")
	check(spouse != null and spouse.partner_id.is_empty(), "Spouse released")
	check(FamilyPerson.from_dict(dead.to_dict()).death_ship_id == a.id, "Death history persists")
	check(ShipwreckCrewOutcomes.resolve(a, owner, 10, 42, 0.0).died.is_empty(), "No repeated casualty")
	fleet.erase(a)
	var survivors := b.crew_ids.duplicate()
	var alive_outcome := ShipwreckCrewOutcomes.resolve(b, owner, 10, 42, 1.0)
	check_eq(alive_outcome.survived.size(), crew_size, "Forced survival")
	fleet.erase(b)
	check(FamilyCrew.select(owner, fleet, 10, 6).is_empty(), "No premature crew availability")
	var rescued := FamilyCrew.find_person(owner, survivors[0])
	check(FamilyPerson.from_dict(rescued.to_dict()).return_home_tick == 10 + ShipwreckCrewOutcomes.RETURN_DELAY_TICKS, "Rescue state persists")
	check(ShipwreckCrewOutcomes.process_returns(owner, 12).is_empty(), "Not returned early")
	check_eq(ShipwreckCrewOutcomes.process_returns(owner, 13).size(), crew_size, "Survivors return")
	check(ShipwreckCrewOutcomes.process_returns(owner, 13).is_empty(), "Return occurs once")
	check(FamilyCrew.select(owner, fleet, 13, crew_size) == survivors, "Same survivors available")
	check(owner.langhus_population == 10, "Family production capacity unchanged")
