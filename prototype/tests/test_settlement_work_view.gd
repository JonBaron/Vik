extends "res://tests/test_suite.gd"
## SettlementWorkView: workplaces, sign texts and who of a family goes to work.


func _run_tests() -> void:
	check_eq(SettlementWorkView.RING_TILES, WorldGrid.SETTLEMENT_RING, "the boathouse ring is the same in the world and on the farm")
	check_eq(SettlementWorkView.WORKPLACES.size(), 9, "one workplace per kind of slot")
	for slot_id in ResourceConstants.SLOT_TO_RESOURCE_ID:
		check(not SettlementWorkView.workplace_of(slot_id).is_empty(), "%s has a workplace" % slot_id)
	check_eq(SettlementWorkView.workplace_of("SlotFarmer3"), "farm", "farms work the field")
	check_eq(SettlementWorkView.workplace_of("SlotSailmaker"), "sailmaker", "the sailmaker works by the longhouse")
	check_eq(SettlementWorkView.workplace_of("NoSuchSlot"), "", "unknown slot")
	check_eq(SettlementWorkView.slot_index("SlotFarmer"), 0, "first farm")
	check_eq(SettlementWorkView.slot_index("SlotFarmer3"), 2, "third farm")
	check_eq(SettlementWorkView.slot_index("SlotLumber2"), 1, "second lumber slot")
	check_eq(SettlementWorkView.slot_index("SlotSmith"), 0, "only smith")

	for sea in SettlementWorkView.RING_TILES.size():
		var layout := SettlementWorkView.tile_layout(sea)
		var tiles := {}
		for w in SettlementWorkView.WORKPLACES:
			tiles[layout[w.id]] = true
		check_eq(tiles.size(), 9, "every workplace has its own tile of the 3x3 (sea side %d)" % sea)
		check_eq(layout.sailmaker, Vector2i.ZERO, "the sailmaker is in the middle by the longhouse")
		check_eq(layout.boatwright, SettlementWorkView.RING_TILES[sea], "the boatwright is toward the sea")
	check_eq(SettlementWorkView.tile_layout(2).farm, SettlementWorkView.RING_TILES[3], "the field follows clockwise")
	var plan := SettlementWorkView.building_plan(5)
	check_eq(plan.size(), 9, "legacy plan lists every workplace")
	for item in plan:
		check(BuildingGenerator.FUNCTIONS.has(item.function) or WorkArea.is_area(item.function),
			"%s has a known building (%s)" % [item.workplace, item.function])
	check_eq(plan[8].function, "langhus", "the sailmaker uses the longhouse")
	check_eq(plan[7].function, "naust", "the boatwright works in the naust")
	check_eq(plan[7].tile, SettlementWorkView.RING_TILES[5], "the naust toward the sea")
	var slope := func(x: float, z: float) -> float: return x * 0.1 + absf(z) * 0.01
	check_eq(SettlementWorkView.sea_tile(slope, Vector2.ZERO, 32.0), 6, "the sea lies where the ground is lowest (west)")

	var fresh := Player.new("plan_view", false, "Plan", 0)
	fresh.settlement_founded = true
	fresh.longhouse_level = 1
	fresh.built_workplaces.clear()
	var starter := SettlementWorkView.building_plan(5, fresh)
	check_eq(starter.size(), 2, "a new farm shows only logging and the longhouse")
	var starter_ids := {}
	for item in starter:
		starter_ids[item.workplace] = true
	check(starter_ids.has("forest") and starter_ids.has("sailmaker"), "free logging and the house")
	check(not starter_ids.has("farm") and not starter_ids.has("boatwright"), "no paid facilities yet")
	check_eq(float(starter[1].overrides.length), LonghouseAppearance.length_for_level(1), "level 1 house length")
	fresh.built_workplaces["SlotFarmer"] = true
	fresh.built_workplaces["SlotFarmer2"] = true
	fresh.built_workplaces[PlayerConstants.LanghusSlot.SHIPBUILDER] = true
	var grown := SettlementWorkView.building_plan(5, fresh)
	var grown_ids := {}
	for item in grown:
		grown_ids[item.workplace] = item
	check(grown_ids.has("farm") and grown_ids.has("boatwright"), "built field and naust appear")
	check_eq(int(grown_ids.farm.capacity), 2, "the field grows with built farmer slots")
	check_eq(grown_ids.farm.tile, SettlementWorkView.tile_layout(5).farm, "the field keeps its stable tile")
	check_eq(grown_ids.boatwright.tile, SettlementWorkView.RING_TILES[5], "the naust keeps its sea tile")
	check(SettlementWorkView.is_visible_workplace(fresh, "farm"), "built farm is visible")
	check(not SettlementWorkView.sailmaker_established(fresh), "sail work is not established yet")

	var active := {"SlotFarmer": true, "SlotFarmer2": true, "SlotLumber": true, "SlotSmith": false}
	var rows := SettlementWorkView.rows(active, {"crops": 24, "iron": 3})
	check_eq(rows.size(), 9, "a row per workplace")
	check_eq(rows[0].id, "farm", "rows in workplace order")
	check_eq(rows[0].workers, 2, "two at the field")
	check_eq(rows[0].stock, 24, "crops in stock")
	check_eq(rows[1].workers, 1, "one in the forest")
	check_eq(rows[4].workers, 0, "inactive smith slot does not count")
	check_eq(rows[4].stock, 3, "iron in stock")
	check_eq(SettlementWorkView.sign_text(rows[0]), "Åker · 2 i arbeid\nAvling 24", "field sign")
	check_eq(SettlementWorkView.sign_text(rows[4]), "Smie · ingen i arbeid\nJern 3", "empty smithy sign")
	check_eq(SettlementWorkView.house_text("Håkon", 7, active), "Håkon · 7 familier\n4 ledige", "idle families")
	check_eq(SettlementWorkView.house_text("Håkon", 3, active), "Håkon · 3 familier\nIngen ledige", "nobody idle")
	check_eq(SettlementWorkView.house_text("Olav", 1, {}), "Olav · 1 familie\n1 ledige", "one family")

	var year := TurnClock.TICKS_PER_YEAR
	var tick := 40 * year
	var father := FamilyPerson.create("f/0", tick - 35 * year, "male", "f", "home")
	var mother := FamilyPerson.create("f/1", tick - 33 * year, "female", "f", "home")
	var son := FamilyPerson.create("f/2", tick - 16 * year, "male", "f", "home")
	var girl := FamilyPerson.create("f/3", tick - 9 * year, "female", "f", "home")
	var family: Array[FamilyPerson] = [mother, son, father, girl]
	check(SettlementWorkView.worker(family, tick, {}) == father, "the oldest man goes to work")
	check(SettlementWorkView.worker(family, tick, {"f/0": true}) == son, "a grown son when the father is at sea")
	check(SettlementWorkView.worker(family, tick, {"f/0": true, "f/2": true}) == mother, "else the mother")
	check(SettlementWorkView.worker(family, tick, {"f/0": true, "f/1": true, "f/2": true}) == null,
		"no child goes to work")
