extends "res://tests/test_suite.gd"

const INVALID := ExplorationNavigation.INVALID


func _run_tests() -> void:
	_test_catch()
	_test_task()
	_test_ground()
	_test_food()


func _test_catch() -> void:
	var unit := ShipUnit.new(1, "Fisk", 4)
	unit.task = ShipUnit.TASK_FISH
	check_eq(FishingRules.fish(unit), 4 * FishingRules.FISH_PER_ROM_PER_TURN, "catch grows with rom")
	check(not unit.returning, "keeps fishing after the first month")
	for i in FishingRules.FISHING_TURNS - 1:
		FishingRules.fish(unit)
	check(unit.returning, "heads home after FISHING_TURNS months")
	check_eq(int(unit.cargo.get(ResourceConstants.Id.FISH, 0)), FishingRules.FISHING_TURNS * 4 * FishingRules.FISH_PER_ROM_PER_TURN, "catch is in the hold")
	var small := ShipUnit.new(2, "Liten", 1)
	small.cargo[ResourceConstants.Id.LUMBER] = small.cargo_capacity - 1
	check_eq(FishingRules.fish(small), 1, "catch limited by free cargo space")
	check(small.returning, "a full hold heads home")
	var restored := ShipUnit.from_dict(unit.to_dict())
	check(restored.task == ShipUnit.TASK_FISH and restored.fished_turns == FishingRules.FISHING_TURNS, "task and fishing time are saved")
	check(FishingRules.yearly_catch(4) > FishingRules.yearly_catch(2), "bigger ships bring more fish per year")


func _test_task() -> void:
	var need := 5 * SettlementEconomy.FOOD_PER_FAMILY_PER_YEAR
	check_eq(AiFishing.choose_task(0, 5, 0), ShipUnit.TASK_FISH, "hungry settlement fishes")
	check_eq(AiFishing.choose_task(need, 5, 0), ShipUnit.TASK_TRADE, "a year of food: trade and explore")
	check_eq(AiFishing.choose_task(need / 2, 5, need), ShipUnit.TASK_TRADE, "ships already fishing count")
	check_eq(AiFishing.choose_task(need, 5, 0, true), ShipUnit.TASK_FISH, "rowboat keeps fishing with a small surplus")
	check_eq(AiFishing.choose_task(need * 2, 5, 0, true), ShipUnit.TASK_TRADE, "rowboat trades when food is ample")


func _test_ground() -> void:
	var k := ExplorationKnowledge.new()
	var tiles: Array = []
	for x in range(0, 20):
		tiles.append([x, 5, "coast" if x < 6 else "deep_sea"])
	k.restore({"tiles": tiles}, 20)
	var home := Vector2i(0, 4)
	var ground := AiFishing.choose_ground(k, Vector2i(1, 5), home, [])
	check(ground != INVALID, "finds a fishing ground")
	var d := Vector2(ground - home).length()
	check(d >= FishingRules.MIN_DISTANCE and d <= FishingRules.MAX_DISTANCE, "ground is a short trip from home")
	check_eq(k.terrain_at(ground), "deep_sea", "prefers open sea")
	check_eq(AiFishing.choose_ground(k, Vector2i(1, 5), home, [], Vector2i(4, 5)), Vector2i(4, 5), "keeps its ground")
	check(AiFishing.choose_ground(k, Vector2i(1, 5), home, [ground]) != ground, "avoids a ground another ship holds")
	check_eq(AiFishing.choose_ground(k, Vector2i(1, 5), Vector2i(0, 15), []), INVALID, "no known water near home")


func _test_food() -> void:
	check_eq(SettlementEconomy.food_in({"crops": 3, "fish": 4, "lumber": 9}), 7, "fish and crops are food")
	var pid: String = GameState.players.ids()[0] if not GameState.players.ids().is_empty() else ""
	if pid.is_empty():
		return
	var p: Player = GameState.get_player(pid)
	var saved: Dictionary = p.resources.duplicate()
	var saved_pop: int = p.langhus_population
	p.langhus_population = 12
	p.resources = {"crops": 10, "fish": 5}
	var need := SettlementEconomy.food_needed(12, 0)
	GameState.economy._feed(pid, false, 0)
	check_eq(int(p.resources.get("fish", 0)), maxi(0, 5 - need), "fish is eaten first")
	check_eq(int(p.resources.get("crops", 0)), 10 - maxi(0, need - 5), "then crops")
	p.resources = saved
	p.langhus_population = saved_pop
