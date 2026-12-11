extends "res://tests/test_suite.gd"
## Crew size by rom (ShipCrewSpec, issue #28) and how ShipCrewPlacer puts it on the ship.
## Run: godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_ship_crew.gd


func _run_tests() -> void:
	_test_spec()
	for rom in range(1, 11):
		_test_placement(rom)
	_test_family_roster()


func _test_spec() -> void:
	for rom in range(1, 26):
		var dims := ShipDesignParams.calculate_dimensions(rom * 2)
		check_eq(ShipCrewSpec.rower_pairs(rom), rom, "rom %d: one rower pair per rom" % rom)
		check_eq(dims.oar_pairs, rom, "rom %d: one oar pair per rom" % rom)
		check_eq(ShipCrewSpec.crew(rom), 2 * rom + 1, "rom %d: rowers and a helmsman" % rom)
		check_eq(dims.total_crew, ShipCrewSpec.crew(rom), "rom %d: dimensions report spec crew" % rom)
		var stations := ShipCrewSpec.stations(rom)
		check_eq(stations.size(), ShipCrewSpec.crew(rom), "rom %d: one station per man" % rom)
		check_eq(stations.slice(0, 2 * rom).count(ShipCrewSpec.ROWER), 2 * rom, "rom %d: oars are manned first" % rom)
		check_eq(stations[-1], ShipCrewSpec.HELM, "rom %d: helmsman last" % rom)
		check(absf(dims.length - (3.5 + 1.2 * rom)) < 0.01, "rom %d: about a metre per rom (%.1f m)" % [rom, dims.length])
	check(absf(ShipDesignParams.calculate_dimensions(30).length - 21.5) < 0.1, "15 rom is Oseberg's length")


func _test_placement(rom: int) -> void:
	var ship := ShipGenerator.create_ship_from_rom(rom, false, true, true)
	var counts := {"Styrmann": 0, "Rower": 0}
	var stations := {}
	for c in ship.get_node("Crew").get_children():
		if not c.has_meta("height"):
			continue
		var kind := String(c.name).split("_")[0]
		check(counts.has(kind), "rom %d: unexpected crew %s" % [rom, c.name])
		counts[kind] = counts.get(kind, 0) + 1
		check(c.has_meta("crew_priority"), "rom %d: %s has a priority" % [rom, c.name])
		if kind == "Rower":
			stations[int(String(c.name).split("_")[2])] = true
	check_eq([counts.Styrmann, counts.Rower], [1, 2 * rom], "rom %d placed crew" % rom)
	check_eq(stations.size(), rom, "rom %d: a rower pair at every oar station" % rom)
	var oars := ship.get_node("Oars")
	var out := 0
	for o in oars.get_children():
		if (o as Node3D).visible:
			out += 1
	check_eq(out, 2 * rom, "rom %d: every oar is out" % rom)
	for k in range(2, oars.get_child_count(), 2):
		var gap: float = (oars.get_child(k) as Node3D).position.x - (oars.get_child(k - 2) as Node3D).position.x
		check(gap > 0.7 and gap < 1.4, "rom %d: oar pairs about a metre apart (%.2f m)" % [rom, gap])
	ship.free()


## A ship with a family roster shows its real crew on the stations, one figure per man.
func _test_family_roster() -> void:
	var owner := Player.new("roster")
	owner.langhus_population = 12
	owner.sync_families()
	for f in owner.families:
		f.ensure_people(owner.id, 0)
	var unit := ShipUnit.new(1, "R", 4)
	var fleet: Array[ShipUnit] = []
	check(FamilyCrew.assign(unit, owner, fleet, 0), "rom 4 ship can be crewed")
	check_eq(unit.crew_ids.size(), ShipCrewSpec.crew(4), "rom 4 sails with its crew")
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
