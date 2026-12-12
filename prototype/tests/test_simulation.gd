extends "res://tests/test_suite.gd"
## Plays whole AI-only games without the world scene (GameSimulation) and checks engine rules every turn,
## that the game is reproducible from its seed, and coarse balance: the economy keeps going and ships
## are built, sail and trade. The CI runner also fails on any SCRIPT ERROR during the turns.

const SEEDS: Array[int] = [1, 42, 182137]
const TURNS: int = 20 * TurnClock.TICKS_PER_YEAR


func _run_tests() -> void:
	for world_seed in SEEDS:
		var sim := GameSimulation.new()
		sim.start(self, world_seed)
		sim.run(TURNS)
		_check_game(sim)
		sim.finish()
		await get_tree().process_frame
	await _check_reproducible()
	await _check_events_and_summary()
	await _check_long_exploration()


func _check_game(sim: GameSimulation) -> void:
	var tag := "seed %d" % sim.world_seed
	check_eq(sim.stats.size(), TURNS + 1, "%s: one snapshot per turn" % tag)
	check(sim.violations.is_empty(), "%s: engine rules hold (%s)" % [tag, "; ".join(sim.violations.slice(0, 5))])
	check(sim.game_over_reason.is_empty(), "%s: no game over (%s)" % [tag, sim.game_over_reason])
	var last: Dictionary = sim.stats.back()
	check(last.players.size() >= 2, "%s: several players" % tag)
	for row in last.players:
		check(row.population > 0, "%s: %s still has people after %d turns" % [tag, row.name, TURNS])
	check(sim.ships_spawned > GameSession.players.size(), "%s: ships built (%d)" % [tag, sim.ships_spawned])
	check(last.ships > 0, "%s: ships at sea at the end" % tag)
	var explored_growth := 0
	for i in last.players.size():
		var initial: Dictionary = sim.stats[0].players[i]
		var final: Dictionary = last.players[i]
		check(final.explored_tiles >= initial.explored_tiles, "%s: map memory retained for %s" % [tag, final.id])
		check_eq(initial.contacts, 0, "%s: starts without contacts" % tag)
		explored_growth += int(final.explored_tiles) - int(initial.explored_tiles)
	check(explored_growth > 0, "%s: ships discover new terrain" % tag)
	var with_cargo := 0
	for s in sim.stats:
		if s.cargo > 0:
			with_cargo += 1
	check(with_cargo > TURNS / 4, "%s: ships carry cargo (%d of %d turns)" % [tag, with_cargo, sim.stats.size()])
	var people_start := 0
	var people_end := 0
	for i in last.players.size():
		people_start += int(sim.stats[0].players[i].people)
		people_end += int(last.players[i].people)
	check(people_end >= people_start, "%s: settlements do not shrink over %d turns (%d -> %d people)" % [tag, TURNS, people_start, people_end])
	var stalled := sim.stalled_players(5 * TurnClock.TICKS_PER_YEAR)
	var standing: PackedStringArray = PackedStringArray()
	for id in stalled:
		var lost_at_sea := false
		for row in last.players:
			if row.id == id:
				lost_at_sea = not bool(row.founded) and int(row.ships) == 0
				break
		if not lost_at_sea:
			standing.append(id)
	check(standing.is_empty(), "%s: no AI stands still for 5 years (%s)" % [tag, ", ".join(standing)])
	var idle := 0
	var rows := 0
	for s in sim.stats:
		for row in s.players:
			if not bool(row.get("founded", true)):
				continue
			idle += maxi(0, int(row.population) - int(row.slots))
			rows += 1
	var idle_avg := float(idle) / maxi(rows, 1)
	check(idle_avg < 1.0, "%s: AI puts idle families to work (%.1f idle per settlement and turn)" % [tag, idle_avg])
	_check_measurements(sim)


## Measurements added for the fleet baseline. They read the same game; they do not change it.
func _check_measurements(sim: GameSimulation) -> void:
	var tag := "seed %d" % sim.world_seed
	for row in sim.summary():
		var pid: String = row.player
		var earliest := -1
		var earliest_rom := 0
		var biggest := 0
		var departures := 0
		for e in sim.events:
			if str(e.get("player", "")) != pid:
				continue
			if e.type == "voyage":
				departures += 1
			elif e.type == "ship_built":
				biggest = maxi(biggest, int(e.rom))
				if int(e.tick) > 0 and (earliest < 0 or int(e.tick) < earliest):
					earliest = int(e.tick)
					earliest_rom = int(e.rom)
		check_eq(int(row.max_rom), biggest, "%s: max rom follows the built ships for %s" % [tag, pid])
		check_eq(int(row.first_ship_tick), earliest, "%s: first new ship tick for %s" % [tag, pid])
		check_eq(int(row.first_ship_rom), earliest_rom, "%s: first new ship size for %s" % [tag, pid])
		check_eq(row.fleet_roms.size(), int(row.ships_end), "%s: fleet list matches the ships left for %s" % [tag, pid])
		check_eq(int(row.crew_aboard_end), int(row.crew_seats_end), "%s: seats at sea are filled for %s" % [tag, pid])
		var voyages: Dictionary = row.voyages
		check_eq(int(voyages.fish) + int(voyages.trade) + int(voyages.explore), departures,
			"%s: voyage kinds cover every departure for %s" % [tag, pid])
		var honor_sum := 0
		for key in row.honor:
			honor_sum += int(row.honor[key])
		check_eq(honor_sum, int(row.resources_end.get("honor", 0)), "%s: honor sources add up for %s" % [tag, pid])
		check(int(row.food_min) <= int(row.food_end), "%s: food minimum is within the run for %s" % [tag, pid])
		for rid in row.resources_min:
			check(int(row.resources_min[rid]) >= 0, "%s: %s never went negative for %s" % [tag, rid, pid])
			check(int(row.resources_min[rid]) <= int(row.resources_max[rid]), "%s: %s minimum is within the maximum for %s" % [tag, rid, pid])


## Same seed, same game: equal snapshots turn by turn.
func _check_reproducible() -> void:
	var runs: Array = []
	for i in 2:
		var sim := GameSimulation.new()
		sim.start(self, 7)
		sim.run(40)
		runs.append(sim.stats)
		sim.finish()
		await get_tree().process_frame
	for t in runs[0].size():
		if runs[0][t] != runs[1][t]:
			check(false, "seed 7 not reproducible from tick %d: %s vs %s" % [t, runs[0][t], runs[1][t]])
			return
	check(true, "seed 7 reproducible for 40 turns")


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
