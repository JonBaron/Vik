extends "res://tests/test_suite.gd"
## Engine rules and coarse balance for whole AI-only games, one run per seed.
## New balance or turn rules get their own test_<area>.gd instead of growing this file.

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
