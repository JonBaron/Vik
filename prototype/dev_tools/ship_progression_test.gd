extends SceneTree
## godot --headless --path prototype --script res://dev_tools/ship_progression_test.gd
var failures := 0

func _initialize() -> void:
	_check(BuildingConstants.unlocked_ship_rom(0) == 2, "Smallest class at start")
	_check(BuildingConstants.choose_ai_ship_rom(8, 0, [], 6) == 2, "First boat is small")
	_check(BuildingConstants.choose_ai_ship_rom(8, 100, [], 20) == 2, "New fleet starts small even late")
	_check(BuildingConstants.choose_ai_ship_rom(8, 0, [2, 2], 10) == 2, "Early fleet stays small")
	_check(BuildingConstants.choose_ai_ship_rom(8, 30, [2, 2], 10) == 3, "Later fleet grows gradually")
	_check(BuildingConstants.choose_ai_ship_rom(1, 100, [], 20) == 0, "Cannot afford ship")
	_check(BuildingConstants.choose_ai_ship_rom(8, 100, [2, 2, 2], 6) == 0, "Fleet capacity limit")
	_check(BuildingConstants.unlocked_ship_rom(89) < 8, "Largest class remains end-game")
	_check(BuildingConstants.unlocked_ship_rom(90) == 8, "Largest class eventually unlocked")
	print("Ship progression failures: %d" % failures)
	quit(1 if failures else 0)

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
