extends "res://tests/test_suite.gd"
## Run: godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_ship_progression.gd


func _run_tests() -> void:
	check(BuildingConstants.unlocked_ship_rom(0) == 2, "Smallest class at start")
	check(BuildingConstants.choose_ai_ship_rom(8, 0, [], 6) == 2, "First boat is small")
	check(BuildingConstants.choose_ai_ship_rom(8, 100, [], 20) == 2, "New fleet starts small even late")
	check(BuildingConstants.choose_ai_ship_rom(8, 0, [2, 2], 10) == 2, "Early fleet stays small")
	check(BuildingConstants.choose_ai_ship_rom(8, 30, [2, 2], 10) == 3, "Later fleet grows gradually")
	check(BuildingConstants.choose_ai_ship_rom(1, 100, [], 20) == 0, "Cannot afford ship")
	check(BuildingConstants.choose_ai_ship_rom(8, 100, [2, 2, 2], 6) == 0, "Fleet capacity limit")
	check(BuildingConstants.unlocked_ship_rom(89) < 8, "Largest class remains end-game")
	check(BuildingConstants.unlocked_ship_rom(90) == 8, "Largest class eventually unlocked")
