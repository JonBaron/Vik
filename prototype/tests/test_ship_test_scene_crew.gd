extends "res://tests/test_suite.gd"
## Run: godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_ship_test_scene_crew.gd
## Issue #47: the ship test scene shows the full crew, and in "Spill" mode the same crew as a household ship in the game.

const TEST_SCENE := preload("res://dev_tools/ship_test.tscn")


func _run_tests() -> void:
	var owner := Player.new("test")
	owner.langhus_population = 30
	owner.sync_families()
	for f in owner.families:
		f.ensure_people(owner.id, 0)

	for rom in [1, 2, 3, 5, 8, 13]:
		var scene := TEST_SCENE.instantiate()
		scene.current_rom = rom
		add_child(scene)
		var test_ship: Node3D = scene.ship_final

		var game_ship := ShipGenerator.create_ship_from_rom(rom, false, true, false, 7)
		add_child(game_ship)
		var ids := FamilyCrew.select(owner, [], 0, FamilyCrew.required_count(rom))
		check_eq(ids.size(), FamilyCrew.required_count(rom), "%d rom: households supply the crew" % rom)
		ShipCrewPlacer.apply_family_roster(game_ship, owner, ids, 0)

		check_eq(_manned(test_ship).size(), ShipCrewSpec.full_complement(rom), "%d rom: test scene starts with the full crew" % rom)
		scene.call("_on_crew_toggle")
		var in_game := _manned(game_ship)
		check_eq(_manned(test_ship), in_game, "%d rom: test scene mans the same stations as the game" % rom)
		check_eq(_rowers(test_ship), _rowers(game_ship), "%d rom: same rowers" % rom)
		check_eq(_oars_out(test_ship), _oars_out(game_ship), "%d rom: same oars out" % rom)
		check_eq(in_game.size(), FamilyCrew.required_count(rom), "%d rom: one figure per crewman" % rom)

		scene.call("_on_crew_toggle")
		check(not (test_ship.get_node("Crew") as Node3D).visible, "%d rom: crew can be hidden" % rom)

		scene.free()
		game_ship.free()


func _manned(ship: Node3D) -> Array[String]:
	var names: Array[String] = []
	for station in ShipCrewPlacer.crew_stations(ship):
		if station.visible:
			names.append(str(station.name))
	names.sort()
	return names


func _rowers(ship: Node3D) -> int:
	var n := 0
	for station in ShipCrewPlacer.crew_stations(ship):
		if station.visible and station.has_meta("rower"):
			n += 1
	return n


func _oars_out(ship: Node3D) -> int:
	var oars := ship.get_node_or_null("Oars")
	if oars == null:
		return 0
	var n := 0
	for oar in oars.get_children():
		if (oar as Node3D).visible:
			n += 1
	return n
