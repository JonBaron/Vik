extends "res://tests/test_suite.gd"
## Run: godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_teaser_world.gd


func _run_tests() -> void:
	check(not TeaserWorld.USE_CACHE, "Start screen builds a new world every time (#48)")
	var teaser := (load("res://start_screen/teaser_world.tscn") as PackedScene).instantiate() as TeaserWorld
	add_child(teaser)

	var fallback := await teaser.build(TeaserWorld.FALLBACK_SEED)
	check(TeaserWorld.is_centered(fallback), "Fallback seed puts the farm inside the map")
	check(TeaserWorld.is_dry_yard(fallback),
		"Fallback yard clears the default wave crest (#168)")
	var farm: Vector3 = fallback.get_meta("focus")
	check(float(fallback.get_meta("camera_y", -INF)) >= farm.y + TeaserWorld.ORBIT_HEIGHT,
		"Camera orbits at least ORBIT_HEIGHT above the farm")
	check(farm.y >= TeaserWorld.ocean_crest() + TeaserWorld.DRY_YARD_MARGIN - 0.05,
		"Langhus footing sits above peak waves on the menu (#168)")
	fallback.free()

	# A new random world on every visit: each must give the camera a farm inside the map.
	var content: Node3D = null
	var counts := {}
	var focus := Vector3.ZERO
	for world in range(1, 4):
		if content:
			content.free()
		content = await teaser.build_random()
		check(content.has_meta("focus"), "World %d: teaser has a farm to look at" % world)
		focus = content.get_meta("focus", Vector3.ZERO)
		check(TeaserWorld.is_centered(content),
			"World %d: farm lies inside the map so the orbit stays over land and sea" % world)
		check(TeaserWorld.is_dry_yard(content),
			"World %d: showcase yard stays dry at peak waves (#168)" % world)
		counts = {"mesh": 0, "interactive": 0, "scripted": 0}
		_census(content, content, counts)
		check(counts.mesh > 50, "World %d: teaser has terrain, buildings, trees and people" % world)
		check_eq(counts.interactive, 0, "World %d: nothing clickable, no text, viewports or sound" % world)
		check_eq(counts.scripted, 0, "World %d: no game scripts left in the teaser" % world)
		var passing := content.get_node_or_null("PassingShips")
		check(passing != null and passing.get_child_count() >= 1,
			"World %d: decorative ships sail past offshore (#58)" % world)
		check(GameSession.get_tile_world() == null, "World %d: session tile world released after build" % world)
		check(GameSession.players.is_empty(), "World %d: session players released after build" % world)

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
