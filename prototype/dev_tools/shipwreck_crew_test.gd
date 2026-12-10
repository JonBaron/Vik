extends SceneTree
## godot --headless --path prototype --script res://dev_tools/shipwreck_crew_test.gd
var failures := 0

func _initialize() -> void:
	var owner := Player.new("test")
	owner.langhus_population = 4
	owner.sync_families()
	for f in owner.families:
		f.ensure_people(owner.id, 0)
	var fleet: Array[ShipUnit] = []
	var a := ShipUnit.new(1, "A", 2)
	var b := ShipUnit.new(2, "B", 2)
	_check(FamilyCrew.assign(a, owner, fleet, 0), "Crew A assigned")
	fleet.append(a)
	_check(FamilyCrew.assign(b, owner, fleet, 0), "Crew B assigned")
	fleet.append(b)
	var dead_id := a.crew_ids[0]
	var dead := FamilyCrew.find_person(owner, dead_id)
	var spouse := FamilyCrew.find_person(owner, dead.partner_id)
	var dead_outcome := ShipwreckCrewOutcomes.resolve(a, owner, 10, 42, 0.0)
	_check(dead_outcome.died.size() == 2, "Forced casualties")
	_check(dead.death_tick == 10 and dead.death_cause == "shipwreck" and dead.death_ship_id == a.id, "Death history recorded")
	_check(spouse != null and spouse.partner_id.is_empty(), "Spouse released")
	_check(FamilyPerson.from_dict(dead.to_dict()).death_ship_id == a.id, "Death history persists")
	_check(ShipwreckCrewOutcomes.resolve(a, owner, 10, 42, 0.0).died.is_empty(), "No repeated casualty")
	fleet.erase(a)
	var survivors := b.crew_ids.duplicate()
	var alive_outcome := ShipwreckCrewOutcomes.resolve(b, owner, 10, 42, 1.0)
	_check(alive_outcome.survived.size() == 2, "Forced survival")
	fleet.erase(b)
	_check(FamilyCrew.select(owner, fleet, 10, 4).is_empty(), "No premature crew availability")
	var rescued := FamilyCrew.find_person(owner, survivors[0])
	_check(FamilyPerson.from_dict(rescued.to_dict()).return_home_tick == 12, "Rescue state persists")
	_check(ShipwreckCrewOutcomes.process_returns(owner, 11).is_empty(), "Not returned early")
	_check(ShipwreckCrewOutcomes.process_returns(owner, 12).size() == 2, "Survivors return")
	_check(ShipwreckCrewOutcomes.process_returns(owner, 12).is_empty(), "Return occurs once")
	_check(FamilyCrew.select(owner, fleet, 12, 2) == survivors, "Same survivors available")
	_check(owner.langhus_population == 4, "Family production capacity unchanged")
	print("Shipwreck crew test: %d failures" % failures)
	quit(1 if failures else 0)

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
