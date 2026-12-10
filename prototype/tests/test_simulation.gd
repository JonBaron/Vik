extends "res://tests/test_suite.gd"
## Plays whole AI-only games without the world scene (GameSimulation) and checks engine rules every turn,
## that the game is reproducible from its seed, and coarse balance: the economy keeps going and ships
## are built, sail and trade. The CI runner also fails on any SCRIPT ERROR during the turns.

const SEEDS: Array[int] = [1, 42, 182137]
const TURNS: int = 160


func _run_tests() -> void:
	for world_seed in SEEDS:
		var sim := GameSimulation.new()
		sim.start(self, world_seed)
		sim.run(TURNS)
		_check_game(sim)
		sim.finish()
		await get_tree().process_frame
	await _check_reproducible()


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
