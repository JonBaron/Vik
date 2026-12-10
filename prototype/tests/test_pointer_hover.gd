extends "res://tests/test_suite.gd"
## Run: godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_pointer_hover.gd


func _run_tests() -> void:
	var pointer := WorldPointerController.new()
	var ship := Node3D.new()
	pointer._apply_hover_effect(ship, true)
	check(ship.scale.is_equal_approx(Vector3.ONE * WorldClickableUtils.HOVER_SCALE), "Hover scales the node")
	pointer._apply_hover_effect(ship, false)
	check(ship.scale.is_equal_approx(Vector3.ONE), "Leaving hover resets scale")
	pointer._prev_hover_clickable = ship
	ship.free()
	pointer._apply_hover_effect(pointer._prev_hover_clickable, false)
	pointer._apply_hover_effect(null, false)
	check(true, "Freed previous hover target is ignored")
