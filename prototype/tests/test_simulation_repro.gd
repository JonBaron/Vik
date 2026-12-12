extends "res://tests/test_suite.gd"
## The same seed plays the same game, snapshot by snapshot.

func _run_tests() -> void:
	await _check_reproducible()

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
