extends "res://tests/test_suite.gd"
## Run: godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_ship_progression.gd


func _run_tests() -> void:
	check(BuildingConstants.unlocked_ship_rom(0) == 2, "Smallest class at start")
	check(BuildingConstants.choose_ai_ship_rom(8, 0, [], 6) == 2, "First boat is small")
	check(BuildingConstants.choose_ai_ship_rom(8, 100, [], 20) == 2, "New fleet starts small even late")
	check(BuildingConstants.choose_ai_ship_rom(8, 0, [2, 2], 20) == 2, "Early fleet stays small")
	check(BuildingConstants.choose_ai_ship_rom(8, 30, [2, 2], 20) == 3, "Later fleet grows gradually")
	check(BuildingConstants.choose_ai_ship_rom(1, 100, [], 20) == 0, "Cannot afford ship")
	check(BuildingConstants.choose_ai_ship_rom(8, 100, [2, 2, 2], 6) == 0, "Fleet capacity limit")
	check(BuildingConstants.unlocked_ship_rom(89) < 8, "Largest class remains end-game")
	check(BuildingConstants.unlocked_ship_rom(90) == 8, "Largest class eventually unlocked")

	# The whole fleet must be crewable at once: crew = 2 * rom + 1 households per ship.
	check_eq(BuildingConstants.choose_ai_ship_rom(8, 0, [], 4), 0, "First boat needs five households")
	check_eq(BuildingConstants.choose_ai_ship_rom(8, 0, [2], 9), 0, "Second boat needs ten households")
	check_eq(BuildingConstants.choose_ai_ship_rom(8, 0, [2], 10), 2, "Two crews of five")
	check_eq(BuildingConstants.choose_ai_ship_rom(8, 30, [2, 2], 16), 2, "Too few men for a larger ship: build smaller")
	check_eq(BuildingConstants.choose_ai_ship_rom(8, 30, [2, 2], 17), 3, "Enough men for a rom 3 ship")
	check_eq(BuildingConstants.choose_ai_ship_rom(8, 100, [2, 2], 12), 0, "Twelve households man two boats, not three")
