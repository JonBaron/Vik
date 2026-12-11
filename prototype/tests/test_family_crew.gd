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
	var seen := {}
	for pid in FamilyCrew.away_ids(fleet):
		var person := FamilyCrew.find_person(owner, str(pid))
		check(person != null and person.age_years(0) > FamilyCrew.MIN_ROWER_AGE, "Rower is over 13")
		check(not seen.has(person.id), "No person rows twice")
		seen[person.id] = true
	check(FamilyCrew.crew_households(owner, 0) > seen.size(), "Crew capacity counts people at sea and those still home")
	var spare := FamilyCrew.select(owner, fleet, 0, 1)
	check(spare.size() == 1 and not seen.has(spare[0]), "Someone else can still row")
	check(owner.langhus_population == 10, "Production unit count unchanged")
	var loaded := ShipUnit.from_dict(a.to_dict())
	check(loaded.crew_ids == a.crew_ids, "Roster survives save/load")
	var previous := a.crew_ids.duplicate()
	FamilyCrew.release(a)
	a.docked = true
	check(FamilyCrew.select(owner, fleet, 0, previous.size()) == previous, "Same people available on return")
	_test_who_can_row()
	_test_mother_at_sea()
	_test_animator_refresh()


## Age, sex and household no longer ration the oars. Being away, dead or 13 still does.
func _test_who_can_row() -> void:
	var owner := Player.new("rowers")
	owner.langhus_population = 1
	var family := Family.new()
	family.family_id = "rowers:1"
	owner.families.append(family)
	var year := TurnClock.TICKS_PER_YEAR
	var child := family.add_person(-13 * year, "male", owner.id)
	var youth := family.add_person(-14 * year, "female", owner.id)
	var elder := family.add_person(-80 * year, "male", owner.id)
	var dead := family.add_person(-40 * year, "female", owner.id)
	dead.death_tick = 0
	check_eq(FamilyCrew.crew_households(owner, 0), 2, "Fourteen and eighty can row; thirteen and the dead cannot")
	var boat := ShipUnit.new(1, "OneHouse", 2)
	var fleet: Array[ShipUnit] = []
	check(not FamilyCrew.assign(boat, owner, fleet, 0), "Five oars need five people over 13")
	family.add_person(-16 * year, "male", owner.id)
	family.add_person(-20 * year, "female", owner.id)
	family.add_person(-30 * year, "male", owner.id)
	check(FamilyCrew.assign(boat, owner, fleet, 0), "One household can fill a rom 2 boat")
	fleet.append(boat)
	check(boat.crew_ids.has(youth.id) and boat.crew_ids.has(elder.id), "Girl and elder both row")
	check(not boat.crew_ids.has(child.id) and not boat.crew_ids.has(dead.id), "Child of 13 and the dead stay ashore")
	var spare := family.add_person(-22 * year, "female", owner.id)
	var left := FamilyCrew.select(owner, fleet, 0, 5)
	check(left.size() == 1 and left[0] == spare.id, "The one person still home is the only spare")
	check(not left.has(youth.id), "No double booking")


func _test_mother_at_sea() -> void:
	var year := TurnClock.TICKS_PER_YEAR
	var birth_tick := -1
	for n in range(1, 40):
		var trial := _couple(n * year)
		var events: Array[Dictionary] = FamilyDemographics.advance([trial["owner"]], n * year, {})
		if _born(events):
			birth_tick = n * year
			break
	check(birth_tick > 0, "A mother at home gives birth in the sample")
	var away_trial := _couple(birth_tick)
	var mother: FamilyPerson = away_trial["mother"]
	var blocked: Array[Dictionary] = FamilyDemographics.advance([away_trial["owner"]], birth_tick, {}, {mother.id: true})
	check(not _born(blocked), "A mother at sea does not give birth")


func _couple(tick: int) -> Dictionary:
	var owner := Player.new("birth-%d" % tick)
	owner.langhus_population = 1
	var family := Family.new()
	family.family_id = "birth:%d" % tick
	owner.families.append(family)
	var year := TurnClock.TICKS_PER_YEAR
	var mother := family.add_person(tick - 30 * year, "female", owner.id)
	var father := family.add_person(tick - 32 * year, "male", owner.id)
	mother.partner_id = father.id
	father.partner_id = mother.id
	return {"owner": owner, "mother": mother}


func _born(events: Array[Dictionary]) -> bool:
	for event in events:
		if str(event.get("type", "")) == "birth":
			return true
	return false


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
