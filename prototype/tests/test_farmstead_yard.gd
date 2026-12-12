extends "res://tests/farmstead_scene.gd"
## Yard placement in the world scene: longhouse, naust and the other buildings sit inside the cleared
## 3x3 tiles without overlap, and villagers stand outside the walls. Terrain foliage leaves the yard.


func _run_tests() -> void:
	var world := await open_world()
	var grid: WorldGrid = GameSession.get_tile_world()
	check(grid != null, "world grid")
	check(world.get_node_or_null("Farmstead_0") == null, "no farm until someone founds one")
	if grid == null:
		world.queue_free()
		return
	_found_every_player(grid)
	await _wait_for_founded_presentation(world)
	var tile_size: float = grid.TILE_SIZE
	var terrain: TerrainRenderer = world.get_node_or_null("TerrainRenderer") as TerrainRenderer
	for i in GameSession.players.size():
		var tile := grid.get_settlement_tile(i)
		var center := Vector2((tile.x + 0.5) * tile_size, (tile.y + 0.5) * tile_size)
		var farm := world.get_node_or_null("Farmstead_%d" % i) as Node3D
		check(farm != null, "settlement %d has a farmstead" % i)
		var marker_name := "LanghusMarker" if GameSession.players[i].is_human else "LanghusMarkerAI_%d" % i
		var langhus := world.get_node_or_null(marker_name) as Node3D
		check(langhus != null, "settlement %d has its longhouse marker" % i)
		if farm == null or langhus == null:
			continue
		if terrain:
			var surface_y: float = terrain.get_terrain_surface_height_at(langhus.global_position.x, langhus.global_position.z)
			check(absf(langhus.global_position.y - surface_y) < 1.5,
				"longhouse of settlement %d sits on the remeshed terrace" % i)
			_check_yard_cleared_of_terrain_foliage(terrain, tile, tile_size, farm)
		var buildings: Array[Node3D] = [langhus]
		for b in farm.get_children():
			buildings.append(b)
		if GameSession.players[i].is_human:
			var naust := world.get_node_or_null("NaustMarker") as Node3D
			check(naust != null, "human settlement has a naust marker")
			if naust:
				buildings.append(naust)
		check(buildings.size() >= 3, "settlement %d has %d buildings" % [i, buildings.size()])
		var rects: Array[Rect2] = []
		for b in buildings:
			var r := _wall_rect(b)
			rects.append(r)
			for corner in [r.position, r.end, Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y)]:
				check(absf(corner.x - center.x) <= tile_size * 1.5 and absf(corner.y - center.y) <= tile_size * 1.5,
					"%s of settlement %d inside the cleared tiles" % [b.name, i])
		for a in rects.size():
			for c in range(a + 1, rects.size()):
				check(not _overlap(buildings[a], buildings[c]), "%s and %s do not overlap" % [buildings[a].name, buildings[c].name])
		var village := world.get_node_or_null("Village_%d" % i) as Node3D
		check(village != null, "settlement %d has its people" % i)
		if village:
			for person in village.get_children():
				var p := Vector2((person as Node3D).global_position.x, (person as Node3D).global_position.z)
				for b in buildings.size():
					if b == 0:
						continue
					check(not _inside_walls(buildings[b], p), "villager not inside %s" % buildings[b].name)
	await _check_ground_ignores_clickables(world, grid)
	world.queue_free()
	await get_tree().process_frame
