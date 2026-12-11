extends "res://tests/test_suite.gd"
## Run: godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_family_crew.gd


func _run_tests() -> void:
	var owner := Player.new("test")
	owner.langhus_population = 10
	owner.sync_families()
	for f in owner.families:
		f.ensure_people(owner.id, 0)
	var fleet: Array[ShipUnit] = []
	var a := ShipUnit.new(1, "A", 2)
	var b := ShipUnit.new(2, "B", 2)
	check(FamilyCrew.assign(a, owner, fleet, 0), "First boat can be crewed")
	fleet.append(a)
	check(FamilyCrew.assign(b, owner, fleet, 0), "Second boat can be crewed")
	fleet.append(b)
	check_eq(FamilyCrew.away_ids(fleet).size(), 2 * ShipCrewSpec.crew(2), "Unique sailors")
	var households := {}
	for pid in FamilyCrew.away_ids(fleet):
		var person := FamilyCrew.find_person(owner, str(pid))
		check(person != null and person.sex == "male", "Real adult male person")
		households[person.household_id] = true
	check_eq(households.size(), 10, "One man per household across fleet")
	check(FamilyCrew.select(owner, fleet, 0, 1).is_empty(), "No double booking")
	check_eq(FamilyCrew.crew_households(owner, 0), 10, "Crew capacity counts men at sea too")
	check(owner.langhus_population == 10, "Production unit count unchanged")
	var loaded := ShipUnit.from_dict(a.to_dict())
	check(loaded.crew_ids == a.crew_ids, "Roster survives save/load")
	var previous := a.crew_ids.duplicate()
	FamilyCrew.release(a)
	a.docked = true
	check(FamilyCrew.select(owner, fleet, 0, previous.size()) == previous, "Same men available on return")
	_test_animator_refresh()


## Same child count, different object identity: regression for freed skeleton references.
func _test_animator_refresh() -> void:
	var ship := Node3D.new()
	var crew := Node3D.new()
	ship.add_child(crew)
	var animator := CrewAnimator.new()
	crew.add_child(animator)
	var old := Node3D.new()
	var old_skeleton := Skeleton3D.new()
	old_skeleton.name = "Skeleton"
	old.add_child(old_skeleton)
	crew.add_child(old)
	animator._collect(crew)
	check(animator._people.size() == 1, "Initial cached crew")
	var count := crew.get_child_count()
	crew.remove_child(old)
	old.free()
	var replacement := Node3D.new()
	var skeleton := Skeleton3D.new()
	skeleton.name = "Skeleton"
	replacement.add_child(skeleton)
	crew.add_child(replacement)
	check(crew.get_child_count() == count, "Replacement preserves child count")
	check(animator._has_invalid_people(), "Freed cache detected")
	animator.refresh()
	check(animator._people.is_empty(), "Explicit refresh clears stale cache")
	animator._collect(crew)
	check(animator._people.size() == 1 and animator._people[0].node == replacement, "New person collected")
	ship.free()
