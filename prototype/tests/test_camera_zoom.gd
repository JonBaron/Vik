extends "res://tests/test_suite.gd"
## Mouse-wheel zoom of the orbital camera (#89): small proportional steps, eased, clamped.


func _run_tests() -> void:
	_test_wheel_target()
	_test_smoothing()
	await _test_controller_events()


func _test_wheel_target() -> void:
	var step := CameraController.WHEEL_ZOOM_STEP
	check(is_equal_approx(CameraController.wheel_zoom_target(400.0, 1.0, 30.0, 1500.0), 400.0 * (1.0 + step)),
		"one notch out grows the distance by the step")
	var zin := CameraController.wheel_zoom_target(400.0, -1.0, 30.0, 1500.0)
	check(zin < 400.0 and zin > 400.0 * 0.85, "one notch in is a small step (%.1f)" % zin)
	check(is_equal_approx(CameraController.wheel_zoom_target(zin, 1.0, 30.0, 1500.0), 400.0),
		"in and out are symmetric")
	var near_step := 60.0 - CameraController.wheel_zoom_target(60.0, -1.0, 30.0, 1500.0)
	var far_step := 1200.0 - CameraController.wheel_zoom_target(1200.0, -1.0, 30.0, 1500.0)
	check(near_step < 10.0, "close up, one notch moves only a few metres (%.1f)" % near_step)
	check(far_step > 100.0, "over the map, one notch still moves noticeably (%.1f)" % far_step)
	check_eq(CameraController.wheel_zoom_target(35.0, -5.0, 30.0, 1500.0), 30.0, "clamped to min")
	check_eq(CameraController.wheel_zoom_target(1400.0, 5.0, 30.0, 1500.0), 1500.0, "clamped to max")
	var notches := 0
	var d := 1500.0
	while d > 30.0 and notches < 100:
		d = CameraController.wheel_zoom_target(d, -1.0, 30.0, 1500.0)
		notches += 1
	check(notches >= 25 and notches <= 40, "full range takes %d notches" % notches)


func _test_smoothing() -> void:
	var d := 400.0
	var target := 300.0
	var biggest := 0.0
	for i in 60:
		var next := CameraController.smooth_zoom(d, target, 1.0 / 60.0)
		biggest = maxf(biggest, d - next)
		check(next <= d and next >= target, "eases monotonically towards the target")
		d = next
	check(absf(d - target) < 0.1, "reaches the target within a second (%.2f)" % d)
	check(biggest < 25.0, "no single frame jumps far (%.1f m)" % biggest)
	var at_30 := 400.0
	for i in 30:
		at_30 = CameraController.smooth_zoom(at_30, target, 1.0 / 30.0)
	check(absf(at_30 - d) < 0.5, "frame-rate independent (30 vs 60 fps)")


func _wheel(cam: CameraController, button: MouseButton) -> void:
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = button
		ev.pressed = pressed
		ev.factor = 1.0
		cam._input(ev)


func _test_controller_events() -> void:
	var cam := CameraController.new()
	add_child(cam)
	await get_tree().process_frame
	cam.distance = 400.0
	_wheel(cam, MOUSE_BUTTON_WHEEL_UP)
	check(is_equal_approx(cam.distance, 400.0), "wheel does not jump the distance at once")
	for i in 90:
		cam._process(1.0 / 60.0)
	var one := CameraController.wheel_zoom_target(400.0, -1.0, cam.min_distance, cam.max_distance)
	check(is_equal_approx(cam.distance, one), "press+release is one notch (%.1f vs %.1f)" % [cam.distance, one])
	# Fast scrolling: ten notches within one frame accumulate on the target, not on the eased distance.
	var start := cam.distance
	for i in 10:
		_wheel(cam, MOUSE_BUTTON_WHEEL_DOWN)
	cam._process(1.0 / 60.0)
	check(cam.distance - start < 15.0, "fast scrolling still eases (%.1f m in first frame)" % (cam.distance - start))
	for i in 120:
		cam._process(1.0 / 60.0)
	var ten := CameraController.wheel_zoom_target(start, 10.0, cam.min_distance, cam.max_distance)
	check(absf(cam.distance - ten) < 0.5, "fast scrolling ends at ten notches (%.1f vs %.1f)" % [cam.distance, ten])
	for i in 60:
		_wheel(cam, MOUSE_BUTTON_WHEEL_DOWN)
	for i in 120:
		cam._process(1.0 / 60.0)
	check_eq(cam.distance, cam.max_distance, "zoom out stops at max_distance")
	# Wheel during a fly-to adjusts where the flight ends instead of fighting it.
	cam.distance = 400.0
	cam.fly_to(cam.focus_point + Vector3(500.0, 0.0, 0.0))
	_wheel(cam, MOUSE_BUTTON_WHEEL_UP)
	for i in 240:
		cam._process(1.0 / 60.0)
	check(is_equal_approx(cam.distance, CameraController.wheel_zoom_target(400.0, -1.0, cam.min_distance, cam.max_distance)),
		"wheel during flight changes the flight's end distance (%.1f)" % cam.distance)
	cam.queue_free()
	await get_tree().process_frame
