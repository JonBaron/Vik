extends "res://tests/test_suite.gd"
## Run: godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_observer_langhus.gd


func _run_tests() -> void:
	var registry := PlayerRegistry.new()
	var a := Player.new("a", false, "A", 0)
	var b := Player.new("b", false, "B", 1)
	registry._players = {"a": a, "b": b}
	a.langhus_population = 3
	b.langhus_population = 6
	var slot := str(PlayerConstants.LanghusSlot.FARMER)
	a.set_slot_active(slot, true)
	var economy := SettlementEconomy.new(registry)
	var before := JSON.stringify([a.to_dict(), b.to_dict()])
	check_eq(economy.slot_production("a", slot), SettlementEconomy.RESOURCES_PER_SLOT_PER_TURN, "Active slot produces for its own player")
	check_eq(economy.slot_production("b", slot), 0, "Other player's inactive slot produces nothing")
	check_eq(economy.slot_production("missing", slot), 0, "Unknown player produces nothing")
	check_eq(economy.idle_count("a"), 2, "Idle households of first player")
	check_eq(economy.idle_count("b"), 6, "Idle households of second player")
	check_eq(JSON.stringify([a.to_dict(), b.to_dict()]), before, "Queries do not change player state")
