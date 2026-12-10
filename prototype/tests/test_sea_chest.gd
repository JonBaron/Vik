extends "res://tests/test_suite.gd"
## Run: godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_sea_chest.gd


func _run_tests() -> void:
	var rower := Node3D.new()
	rower.name = "Rower"
	rower.position.y = 0.08
	rower.set_meta("seat_height", 0.35)
	var chest := ShipCrewPlacer._sea_chest(rower, StandardMaterial3D.new(), 0.08)
	var box := chest.mesh as BoxMesh
	check(absf(chest.position.y - box.size.y * 0.5) < 0.001, "Chest bottom rests on the deck")
	check(box.size.y <= 0.45, "Chest no taller than the seat")
	check(box.size.z <= 0.35, "Chest narrow enough to stay inside the hull")
	chest.free()
	rower.free()
