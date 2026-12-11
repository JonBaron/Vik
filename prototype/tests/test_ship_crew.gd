extends "res://tests/test_suite.gd"
## Crew size by rom (ShipCrewSpec, issue #28) and how ShipCrewPlacer puts it on the ship.
## Run: godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_ship_crew.gd

## rom -> [helmsmen, rower pairs, bow, mast]. Helm, bow and mast from issue #28; one manned
## oar pair per rom (#47).
const TABLE: Dictionary = {
	1: [1, 1, 0, 0], 2: [1, 2, 0, 0], 3: [1, 3, 0, 0], 4: [1, 4, 1, 1],
	5: [1, 5, 1, 2], 6: [1, 6, 1, 3], 7: [2, 7, 2, 4], 8: [2, 8, 2, 5],
}


func _run_tests() -> void:
	_test_spec()
	for rom in range(1, 9):
		_test_placement(rom)
	_test_family_roster()


func _test_spec() -> void:
	for rom: int in TABLE:
		var row: Array = TABLE[rom]
		check_eq([ShipCrewSpec.helmsmen(rom), ShipCrewSpec.rower_pairs(rom), ShipCrewSpec.bow_men(rom),
			ShipCrewSpec.mast_men(rom)], row, "rom %d roles" % rom)
	var last := 0
	for rom in range(1, 26):
		var holes := ShipDesignParams.oar_pairs_for_rom(rom)
		check_eq(holes, ShipDesignParams.calculate_dimensions(rom * 2).oar_pairs, "rom %d: oar holes" % rom)
		var pairs := ShipCrewSpec.rower_pairs(rom)
		check(pairs >= rom and pairs <= maxi(holes, rom), "rom %d: %d rower pairs between rom and %d holes" % [rom, pairs, holes])
		var full := ShipCrewSpec.full_complement(rom)
		check(full > last, "rom %d: full complement grows" % rom)
		last = full
		check(ShipCrewSpec.minimum_crew(rom) <= full, "rom %d: minimum within full" % rom)
		check_eq(ShipCrewSpec.stations(rom).size(), full, "rom %d: one station per man" % rom)
		var head := ShipCrewSpec.stations(rom).slice(0, ShipCrewSpec.minimum_crew(rom))
		check_eq(head.count(ShipCrewSpec.HELM), 1, "rom %d: minimum crew has a helmsman" % rom)
		check_eq(head.count(ShipCrewSpec.ROWER), 2 * rom, "rom %d: minimum crew mans every oar pair" % rom)
		check_eq(ShipCrewSpec.stations(rom).slice(0, 2 * rom).count(ShipCrewSpec.ROWER), 2 * rom, "rom %d: oars are manned first" % rom)
	check_eq(ShipCrewSpec.minimum_crew(2), 5, "small boat needs helmsman and two rower pairs")
	check_eq(ShipCrewSpec.full_complement(8), 25, "rom 8 full complement")
	var dims := ShipDesignParams.calculate_dimensions(8)
	check_eq(dims.total_crew, ShipCrewSpec.full_complement(4), "dimensions report spec crew")


func _test_placement(rom: int) -> void:
	var ship := ShipGenerator.create_ship_from_rom(rom, false, true, true)
	var counts := {"Styrmann": 0, "Rower": 0, "Forut": 0, "Mast": 0}
	var stations: Array[int] = []
	for c in ship.get_node("Crew").get_children():
		if not c.has_meta("height"):
			continue
		var kind := String(c.name).split("_")[0]
		check(counts.has(kind), "rom %d: unexpected crew %s" % [rom, c.name])
		counts[kind] = counts.get(kind, 0) + 1
		check(c.has_meta("crew_priority"), "rom %d: %s has a priority" % [rom, c.name])
		if kind == "Rower":
			stations.append(int(String(c.name).split("_")[2]))
	var row: Array = TABLE[rom]
	check_eq([counts.Styrmann, counts.Rower, counts.Forut, counts.Mast], [row[0], row[1] * 2, row[2], row[3]],
		"rom %d placed crew" % rom)
	var oar_pairs: int = ShipGenerator.get_ship_dimensions_from_rom(rom).oar_pairs
	if not stations.is_empty():
		# Rowers fill the central stations; the stations at stern and bow stay empty.
		var spread: float = absf(stations.min() + stations.max() - (oar_pairs - 1))
		check(spread <= 1.0, "rom %d: rowers centred (%s of %d)" % [rom, str(stations), oar_pairs])
	if ship.has_node("Oars"):
		var out := 0
		for o in ship.get_node("Oars").get_children():
			if (o as Node3D).visible:
				out += 1
		check_eq(out, counts.Rower, "rom %d: one oar out per rower" % rom)
	ship.free()


## A ship with a family roster shows only its real crew: helmsman first, then rowers.
func _test_family_roster() -> void:
	var owner := Player.new("roster")
	owner.langhus_population = 12
	owner.sync_families()
	for f in owner.families:
		f.ensure_people(owner.id, 0)
	var unit := ShipUnit.new(1, "R", 4)
	var fleet: Array[ShipUnit] = []
	check(FamilyCrew.assign(unit, owner, fleet, 0), "rom 4 ship can be crewed")
	check_eq(unit.crew_ids.size(), ShipCrewSpec.minimum_crew(4), "rom 4 sails with minimum crew")
	var ship := ShipGenerator.create_ship_from_rom(4, false, true, true)
	add_child(ship)
	ShipCrewPlacer.apply_family_roster(ship, owner, unit.crew_ids, 0)
	var shown: Array[String] = []
	for c in ship.get_node("Crew").get_children():
		if c.has_meta("height") and (c as Node3D).visible:
			shown.append(String(c.name).split("_")[0])
	check_eq(shown.size(), unit.crew_ids.size(), "only the roster is visible")
	check_eq(shown.count("Styrmann"), 1, "roster has the helmsman")
	check_eq(shown.count("Rower"), unit.crew_ids.size() - 1, "rest of roster rows")
	var out := 0
	for o in ship.get_node("Oars").get_children():
		if (o as Node3D).visible:
			out += 1
	check_eq(out, shown.count("Rower"), "oars follow visible rowers")
	ship.queue_free()
