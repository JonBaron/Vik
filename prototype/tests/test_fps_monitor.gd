extends "res://tests/test_suite.gd"
## Issue #60: FPS measurement in debug runs (FrameStats + FpsMonitor autoload).
## Run: godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_fps_monitor.gd


func _run_tests() -> void:
	var s := FrameStats.new()
	for i in 58:
		check(not s.add(1.0 / 60.0), "60 FPS frame is no hitch")
	check(s.add(0.25), "250 ms frame is a hitch")
	check(not s.add(0.05), "50 ms frame is slow but no hitch")
	check_eq(s.frames, 60, "frames counted")
	check_eq(s.hitches, 1, "one hitch")
	check(absf(s.slowest_ms - 250.0) < 0.01, "slowest frame kept")
	check(absf(s.min_fps() - 4.0) < 0.01, "min FPS from slowest frame")
	check(absf(s.mean_fps() - 60.0 / s.total_sec) < 0.01, "mean FPS over the window")
	check(s.summary().contains("1 heng"), "summary names the hitches")
	s.reset()
	check_eq(s.frames, 0, "reset clears the window")
	check_eq(s.mean_fps(), 0.0, "no frames, no FPS")

	check(not FpsMonitor.is_enabled(), "off in headless runs")
	check(not FpsMonitor.is_processing(), "no per-frame work when off")
	check(FpsMonitor.monitors().contains("draw calls"), "reports Godot's Performance monitors")
	var keys := [InputActions.KEY_PAUSE, InputActions.KEY_NEXT_TURN, InputActions.KEY_HELP, InputActions.KEY_LOG,
		InputActions.KEY_GRID, InputActions.KEY_SETTLEMENT, InputActions.KEY_MINIMAP, InputActions.KEY_ORBITAL,
		InputActions.KEY_SCREENSHOT, InputActions.KEY_CLOSE]
	check(not InputActions.KEY_FPS in keys, "F4 is free")
	check(InputActions.generate_help_bbcode().contains("FPS"), "help lists the FPS key")
