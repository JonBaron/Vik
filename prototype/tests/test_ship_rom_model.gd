extends "res://tests/test_suite.gd"
## Issue #47/#54: what the player sees follows rom. Flat oars from rowers on deck, hull height from
## length, the same numbers in the test scene and the naust, and world ships showing their cargo.
## Run: godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_ship_rom_model.gd

const TEST_SCENE := preload("res://dev_tools/ship_test.tscn")
const NAUST := preload("res://game_rendering/ui/naust/naust.tscn")
const MAX_OAR_ANGLE_DEG := 50.0  ## Raised seats gave 43-73 degrees; rowers on deck give 10-43.
const MAX_OARLOCK_HEIGHT := 1.7  ## Oarlock above the waterline up to 10 rom.


func _run_tests() -> void:
	for rom in range(1, 11):
		_test_oars_and_hull(rom)
	_test_stems_follow_length()
	_test_large_ships_slender()
	_test_info_panels()
	_test_world_ship_cargo()


func _test_oars_and_hull(rom: int) -> void:
	var ship := ShipGenerator.create_ship_from_rom(rom, false, true, true)
	var oar := ship.get_node("Oars").get_child(0) as Node3D
	var rower := ship.get_node("Crew/Rower_S_0") as Node3D
	var grip := ShipCrewPlacer._row_grip(rower)
	var dir := (oar.position - grip).normalized()
	var angle := rad_to_deg(asin(-dir.y))
	check(angle < MAX_OAR_ANGLE_DEG, "rom %d: oar not steep (%.0f deg)" % [rom, angle])
	check(oar.position.y < MAX_OARLOCK_HEIGHT, "rom %d: oarlock %.2f m above the water" % [rom, oar.position.y])
	ship.free()


func _test_stems_follow_length() -> void:
	var last := 0.0
	for rom in range(1, 26):
		var dims := ShipDesignParams.calculate_dimensions(rom * 2)
		var design := ShipDesignParams.new({"length": dims.length, "beam": dims.beam, "rom": rom})
		var cd := ShipCurveData.calculate(design)
		check(cd.stem_height_bow >= last, "rom %d: stems never lower than a shorter ship's" % rom)
		check(cd.stem_height_bow < dims.length * 0.5, "rom %d: stem %.1f m on a %.1f m hull" % [rom, cd.stem_height_bow, dims.length])
		last = cd.stem_height_bow


## #73: small boats keep their beam, ships from 9 rom are 20 % narrower than the karv ratio.
func _test_large_ships_slender() -> void:
	var ratio := func(rom: int) -> float:
		var d := ShipDesignParams.calculate_dimensions(rom * 2)
		return d.beam / d.length
	check(is_equal_approx(ratio.call(2), 0.27), "færing keeps its beam")
	check(is_equal_approx(ratio.call(4), 0.233), "4 rom keeps the karv ratio")
	for rom in range(9, 26):
		check(is_equal_approx(ratio.call(rom), 0.233 * 0.8), "rom %d: 20 %% narrower" % rom)
	var last := 1.0
	for rom in range(3, 26):
		check(ratio.call(rom) <= last + 0.0001, "rom %d: never wider for its length than a smaller ship" % rom)
		last = ratio.call(rom)
	var big := ShipDesignParams.calculate_dimensions(30)
	check(absf(big.beam - 4.0) < 0.05, "15 rom ≈ 21.5 m x 4.0 m (%.2f m)" % big.beam)


func _test_info_panels() -> void:
	for rom in [1, 5, 10]:
		var scene := TEST_SCENE.instantiate()
		scene.current_rom = rom
		add_child(scene)
		var text: String = scene.info_label.text
		check(text.contains("Årepar: %d\n" % rom), "%d rom: test scene shows %d oar pairs" % [rom, rom])
		check(text.contains("Mannskap: %d\n" % (2 * rom + 1)), "%d rom: test scene shows the crew" % rom)
		scene.free()
	var naust := NAUST.instantiate()
	add_child(naust)
	for rom in [2, 5, 8]:
		naust._selected_rom = rom
		naust._update_ship_info()
		var text: String = naust._info_label.text
		check(text.contains("Årepar: %d\n" % rom), "naust %d rom: oar pairs" % rom)
		check(text.contains("Mannskap: %d\n" % (2 * rom + 1)), "naust %d rom: crew" % rom)
		check(text.contains("Lasterom: %d\n" % rom), "naust %d rom: holds" % rom)
		check(text.contains("Last: %d\n" % ShipUnit.cargo_capacity_for(rom)), "naust %d rom: cargo capacity" % rom)
	naust.free()


func _test_world_ship_cargo() -> void:
	var presenter := WorldShipPresenter.new()
	var unit := ShipUnit.new(1, "Last", 4)
	unit.is_outside = true
	var ship := ShipGenerator.create_ship_from_rom(4, false, true, true)
	unit.add_cargo("fish", 25)
	presenter._sync_aboard(unit, ship)
	var shown := 0
	for b in ship.get_node("Cargo").get_children():
		shown += 1 if (b as Node3D).visible else 0
	check_eq(shown, 2, "25 of 80 shows two of four barrels")
	unit.add_cargo("fish", 100)
	presenter._sync_aboard(unit, ship)
	shown = 0
	for b in ship.get_node("Cargo").get_children():
		shown += 1 if (b as Node3D).visible else 0
	check_eq(shown, 4, "a full hold shows one barrel per rom")
	ship.free()
