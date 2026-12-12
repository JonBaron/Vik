extends "res://tests/test_suite.gd"
## GameSimulation events, JSONL summary, and long-run exploration invariants (R6).


func _run_tests() -> void:
	await _check_events_and_summary()
	await _check_long_exploration()


## Configurable player count, events that agree with the counters, and the JSON lines file.
func _check_events_and_summary() -> void:
	var sim := GameSimulation.new()
	sim.start(self, 3, 0, 3)
	sim.run(60)
	check_eq(GameSession.players.size(), 3, "--players: three settlements")
	var built := 0
	var wrecked := 0
	var complete := 0
	for e in sim.events:
		if e.has("tick") and e.has("year") and e.has("type"):
			complete += 1
		if e.type == "ship_built":
			built += 1
		elif e.type == "shipwrecked":
			wrecked += 1
	check_eq(complete, sim.events.size(), "Every event has tick, year and type")
	check_eq(built, sim.ships_spawned, "One ship_built event per spawned ship")
	check_eq(wrecked, sim.ships_wrecked, "One shipwrecked event per wreck")
	var families_change := 0
	for e in sim.events:
		if e.type == "population" and e.player == "ai_0":
			families_change += int(e.change)
	var summary := sim.summary()
	check_eq(summary.size(), 3, "Summary row per settlement")
	check_eq(int(sim.stats[0].players[0].population) + families_change, int(summary[0].families_end),
		"Population events add up to the final family count")

	var path := "user://test_simulation_events.jsonl"
	check_eq(sim.write_jsonl(path), OK, "Events written as JSON lines")
	var lines := FileAccess.get_file_as_string(path).strip_edges().split("\n")
	check_eq(lines.size(), 1 + sim.events.size() + 3, "Game line, every event and a summary per settlement")
	var types := {}
	var objects := 0
	for line in lines:
		var parsed = JSON.parse_string(line)
		if parsed is Dictionary:
			objects += 1
			types[parsed.type] = int(types.get(parsed.type, 0)) + 1
	check_eq(objects, lines.size(), "Every line is a JSON object")
	check_eq(types.get("game", 0), 1, "One game line")
	check_eq(types.get("summary", 0), 3, "Three summary lines")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	sim.finish()
	await get_tree().process_frame


## Longer run reuses the headless engine and validates exploration every turn.
func _check_long_exploration() -> void:
	var sim := GameSimulation.new()
	sim.start(self, 1, 0, 3)
	sim.run(400)
	check(sim.violations.is_empty(), "400-turn exploration invariants: %s" % "; ".join(sim.violations.slice(0, 5)))
	var last: Dictionary = sim.stats.back()
	var growth := 0
	var contacts := 0
	for i in last.players.size():
		growth += int(last.players[i].explored_tiles) - int(sim.stats[0].players[i].explored_tiles)
		contacts += int(last.players[i].contacts)
	check(growth > 0, "Long game discovers terrain")
	check(contacts % 2 == 0, "Contact totals are reciprocal")
	print("Exploration seed 1, 400 turns: growth=%d, contacts=%d" % [growth, contacts])
	sim.finish()
	await get_tree().process_frame
