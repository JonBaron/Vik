extends "res://tests/test_suite.gd"
## Run: godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_teaser_world.gd


func _run_tests() -> void:
	var teaser := (load("res://start_screen/teaser_world.tscn") as PackedScene).instantiate() as TeaserWorld
	add_child(teaser)
	var content := await teaser.build()

	check(content.has_meta("focus"), "Teaser has a farm to look at")
	var focus: Vector3 = content.get_meta("focus", Vector3.ZERO)
	var probe := WorldGrid.new()
	var span := TeaserWorld.GRID_SIZE * probe.TILE_SIZE
	probe.free()
	check(focus.x > span * 0.25 and focus.x < span * 0.75 and focus.z > span * 0.25 and focus.z < span * 0.75,
		"Farm lies inside the map so the orbit stays over land and sea")
	var counts := {"mesh": 0, "interactive": 0, "scripted": 0}
	_census(content, content, counts)
	check(counts.mesh > 50, "Teaser has terrain, buildings, trees and people")
	check_eq(counts.interactive, 0, "Nothing clickable, no text, viewports or sound")
	check_eq(counts.scripted, 0, "No game scripts left in the teaser")

	check(GameSession.get_tile_world() == null, "Session tile world released after build")
	check(GameSession.players.is_empty(), "Session players released after build")

	teaser.remove_child(content)
	TeaserWorld._own(content, content)
	var packed := PackedScene.new()
	check_eq(packed.pack(content), OK, "Teaser packs into a scene")
	var copy := packed.instantiate() as Node3D
	var copy_counts := {"mesh": 0, "interactive": 0, "scripted": 0}
	_census(copy, copy, copy_counts)
	check_eq(copy_counts.mesh, counts.mesh, "Cached scene keeps every mesh")
	check(copy.get_meta("focus", Vector3.ZERO) == focus, "Cached scene keeps the camera focus")
	copy.free()
	content.free()
	teaser.free()


func _census(node: Node, root: Node, counts: Dictionary) -> void:
	if node is MeshInstance3D or node is MultiMeshInstance3D:
		counts.mesh += 1
	if TeaserWorld._is_interactive(node):
		counts.interactive += 1
	if node.get_script() != null:
		counts.scripted += 1
	for child in node.get_children():
		_census(child, root, counts)
