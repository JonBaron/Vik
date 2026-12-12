extends "res://tests/test_suite.gd"
## Family demography: determinism, legacy migration, serialization, genealogy, age morphs.
## Run: godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_family_lifecycle.gd


func _run_tests() -> void:
	var a := _run()
	var b := _run()
	check(a == b, "Identical inputs must reproduce identical family histories")
	var p := Player.new("legacy")
	p.langhus_population = 1
	p.sync_families()
	var f: Family = p.families[0]
	f.ensure_people(p.id, 80)
	check(f.people.size() == f.members.size(), "Legacy migration preserves family size")
	var restored := Family.from_dict(f.to_dict())
	check(JSON.stringify(restored.to_dict(), "", true) == JSON.stringify(f.to_dict(), "", true), "Family serialization round trip")
	var young := HumanBodyParams.for_lifecycle(123, 4, "male")
	var adult := HumanBodyParams.for_lifecycle(123, 30, "male")
	var old := HumanBodyParams.for_lifecycle(123, 80, "male")
	check(young.height < adult.height and old.height < adult.height, "Age changes height")
	check(young.skin_color == adult.skin_color, "Skin identity is stable")

func _run() -> String:
	var players: Array = []
	for i in range(2):
		var p := Player.new("test_%d" % i)
		p.langhus_population = 3
		p.longhouse_level = 40
		p.settlement_founded = true
		p.resources[ResourceConstants.Id.HONOR] = FamilyDemographics.NEW_HOUSEHOLD_HONOR
		p.sync_families()
		for f in p.families:
			f.ensure_people(p.id, 0)
		players.append(p)
	var contacts := {"test_0": ["test_1"], "test_1": ["test_0"]}
	var events: Array = []
	for year in range(1, 101):
		events.append_array(FamilyDemographics.advance(players, year * TurnClock.TICKS_PER_YEAR, contacts))
	var records := {}
	var births := 0
	var marriages := 0
	for event in events:
		if event.type == "birth":
			births += 1
		if event.type == "marriage":
			marriages += 1
	for p in players:
		check(p.langhus_population == p.families.size(), "Household economy count")
		var people: Array = p.departed_people.duplicate()
		for f in p.families:
			people.append_array(f.people)
		for person in people:
			check(not records.has(person.id), "Unique person identity")
			records[person.id] = person.to_dict()
	for id in records:
		var d: Dictionary = records[id]
		for parent_id in [d.mother_id, d.father_id]:
			if not parent_id.is_empty():
				check(records.has(parent_id), "Parent retained in genealogy")
				if records.has(parent_id):
					check(int(records[parent_id].birth_tick) < int(d.birth_tick), "Parent older than child")
	check(births > 0, "At least one birth in 100 years")
	check(marriages > 0, "At least one marriage in 100 years")
	return JSON.stringify({"records": records, "events": events}, "", true)
