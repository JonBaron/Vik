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
	_test_animator_refresh()
	print("Family crew test: %d failures" % failures)
	quit(1 if failures else 0)

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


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
	_check(animator._people.size() == 1, "Initial cached crew")
	var count := crew.get_child_count()
	crew.remove_child(old)
	old.free()
	var replacement := Node3D.new()
	var skeleton := Skeleton3D.new()
	skeleton.name = "Skeleton"
	replacement.add_child(skeleton)
	crew.add_child(replacement)
	_check(crew.get_child_count() == count, "Replacement preserves child count")
	_check(animator._has_invalid_people(), "Freed cache detected")
	animator.refresh()
	_check(animator._people.is_empty(), "Explicit refresh clears stale cache")
	animator._collect(crew)
	_check(animator._people.size() == 1 and animator._people[0].node == replacement, "New person collected")
	ship.free()
