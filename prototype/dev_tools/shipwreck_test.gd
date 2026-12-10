extends SceneTree
## godot --headless --path prototype --script res://dev_tools/shipwreck_test.gd
var failures := 0

func _initialize() -> void:
	var unit := ShipUnit.new(7, "Test", 2)
	unit.built_tick = 0
	unit.tile_pos = Vector2i(5, 5)
	unit.cargo["planks"] = 3
	var previous := 0.0
	for age in range(100):
		var risk := ShipwreckRisk.probability(float(age))
		_check(risk >= previous and risk <= 1.0, "Risk monotonic and bounded")
		previous = risk
	_check(ShipwreckRisk.is_exposed(unit), "Sailing ship exposed")
	unit.docked = true
	_check(not ShipwreckRisk.should_wreck(unit, 123, 1000), "Docked ship safe")
	unit.docked = false
	unit.port_turns = 2
	_check(not ShipwreckRisk.is_exposed(unit), "Port safe")
	unit.port_turns = 0
	unit.event = {"type": "arrival"}
	_check(not ShipwreckRisk.is_exposed(unit), "Pending event safe")
	unit.event.clear()
	var young := 0
	var old := 0
	for i in range(20000):
		var roll := ShipwreckRisk.roll(123, i, unit.id)
		_check(roll == ShipwreckRisk.roll(123, i, unit.id), "Deterministic roll")
		if roll < ShipwreckRisk.probability(0.0):
			young += 1
		if roll < ShipwreckRisk.probability(30.0):
			old += 1
	_check(old > young, "Older ships lose more often under identical draws")
	var snapshot := ShipwreckRisk.snapshot(unit, 30 * TurnClock.TICKS_PER_YEAR)
	unit.cargo.clear()
	_check(snapshot.cargo_lost.get("planks", 0) == 3, "Snapshot survives cargo removal")
	_check(snapshot.age_years == 30.0, "Age from simulation calendar")
	print("Shipwreck test: %d failures; young=%d old=%d" % [failures, young, old])
	quit(1 if failures else 0)

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
