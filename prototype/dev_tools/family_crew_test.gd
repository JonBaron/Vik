extends SceneTree
## godot --headless --path prototype --script res://dev_tools/family_crew_test.gd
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
	_check(FamilyCrew.assign(a, owner, fleet, 0), "First boat can be crewed")
	fleet.append(a)
	_check(FamilyCrew.assign(b, owner, fleet, 0), "Second boat can be crewed")
	fleet.append(b)
	_check(FamilyCrew.away_ids(fleet).size() == 4, "Unique sailors")
	var households := {}
	for pid in FamilyCrew.away_ids(fleet):
		var person := FamilyCrew.find_person(owner, str(pid))
		_check(person != null and person.sex == "male", "Real adult male person")
		households[person.household_id] = true
	_check(households.size() == 4, "One man per household across fleet")
	_check(FamilyCrew.select(owner, fleet, 0, 2).is_empty(), "No double booking")
	_check(owner.langhus_population == 4, "Production unit count unchanged")
	var loaded := ShipUnit.from_dict(a.to_dict())
	_check(loaded.crew_ids == a.crew_ids, "Roster survives save/load")
	var previous := a.crew_ids.duplicate()
	FamilyCrew.release(a)
	a.docked = true
	_check(FamilyCrew.select(owner, fleet, 0, 2) == previous, "Same men available on return")
	print("Family crew test: %d failures" % failures)
	quit(1 if failures else 0)

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
