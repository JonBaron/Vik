extends SceneTree

func _initialize() -> void:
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
	var failures := 0
	if economy.slot_production("a", slot) != SettlementEconomy.RESOURCES_PER_SLOT_PER_TURN:
		failures += 1
	if economy.slot_production("b", slot) != 0 or economy.slot_production("missing", slot) != 0:
		failures += 1
	if economy.idle_count("a") != 2 or economy.idle_count("b") != 6:
		failures += 1
	if before != JSON.stringify([a.to_dict(), b.to_dict()]):
		failures += 1
	print("Observer langhus test: %d failures" % failures)
	quit(1 if failures else 0)
