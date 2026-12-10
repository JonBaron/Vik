extends SceneTree

func _initialize() -> void:
	var failures := 0
	var expected := [3, 5, 7, 11, 14, 17, 22, 25]
	for rom in range(1, 9):
		var d := ShipDesignParams.calculate_dimensions(rom * 2)
		if d.oar_pairs != rom or d.total_crew != expected[rom - 1]:
			push_error("Incorrect crew layout for rom %d: %s" % [rom, str(d)])
			failures += 1
	var rower := Node3D.new()
	rower.name = "Rower"
	rower.position.y = 0.08
	rower.set_meta("seat_height", 0.35)
	var chest := ShipCrewPlacer._sea_chest(rower, StandardMaterial3D.new(), 0.08)
	var box := chest.mesh as BoxMesh
	if absf(chest.position.y - box.size.y * 0.5) > 0.001 or box.size.y > 0.45:
		push_error("Chest bottom or height incorrect")
		failures += 1
	chest.free()
	rower.free()
	quit(1 if failures else 0)
