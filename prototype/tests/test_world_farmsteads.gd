extends "res://tests/support/world_farmstead_harness.gd"
## Farmstead placement in the real world scene: longhouse and yard buildings inside the cleared
## 3×3 tiles (naust may stand on the shore), finished natural surface, no overlap, nobody inside a building.


func _run_tests() -> void:
	var ctx: Dictionary = await _boot_founded_world()
	var world: Node = ctx.world
	var grid: WorldGrid = ctx.grid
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
			var hit: Dictionary = terrain.get_terrain_surface_at(langhus.global_position.x, langhus.global_position.z)
			check(not hit.is_empty(), "longhouse of settlement %d has a terrain raycast hit after remesh" % i)
			var floor_y: float = langhus.global_position.y
			var wall: Vector2 = langhus.get_meta("wall_size") if langhus.has_meta("wall_size") else langhus.get_meta("footprint")
			var basis := langhus.global_transform.basis
			var origin := langhus.global_position
			var local_ground := func(x: float, z: float) -> float:
				var at: Vector3 = origin + basis * Vector3(x, 0.0, z)
				return terrain.get_terrain_surface_height_at(at.x, at.z)
			var site := BuildingSite.evaluate(local_ground, wall.x, wall.y)
			check(site.ok, "longhouse of settlement %d stands on a legal slope (%s)" % [i, site.reason])
			check(absf(floor_y - float(site.origin_y)) < 0.05,
				"longhouse of settlement %d floor is the highest ground under the footprint (Δ=%.2f)" % [
					i, absf(floor_y - float(site.origin_y))])
			_check_yard_cleared_of_terrain_foliage(terrain, tile, tile_size, farm)
		var buildings: Array[Node3D] = [langhus]
		for b in farm.get_children():
			buildings.append(b)
		var naust := world.get_node_or_null("NaustMarker") as Node3D
		if GameSession.players[i].is_human:
			check(naust == null, "a new farm has no naust until SlotShipbuilder is built")
		var workplaces := {}
		for b in buildings:
			if b.has_meta("workplace"):
				workplaces[b.get_meta("workplace")] = true
		check(workplaces.has("sailmaker") and workplaces.has("forest"),
			"settlement %d starts with longhouse and logging" % i)
		check(not workplaces.has("farm") and not workplaces.has("boatwright") and not workplaces.has("smithy"),
			"settlement %d has no paid facilities yet" % i)
		check(buildings.size() >= 2, "settlement %d has %d buildings" % [i, buildings.size()])
		var length_meta: float = float(langhus.get_meta("wall_size").x) if langhus.has_meta("wall_size") else 0.0
		check(length_meta >= LonghouseAppearance.BASE_LENGTH_M - 0.5,
			"settlement %d longhouse is at least level-1 length" % i)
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
	world.queue_free()
	await get_tree().process_frame
