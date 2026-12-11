extends "res://tests/test_suite.gd"
## Farmsteads in the real world scene: every settlement gets a longhouse and a few other buildings
## around a yard (SettlementGenerator), all inside the cleared 3x3 settlement tiles (the naust may stand
## on the shore beyond), without overlap, and nobody of the village stands inside a building.


func _run_tests() -> void:
	GameSession.pending_action = "new_game"
	var world: Node = load("res://game_rendering/world/world.tscn").instantiate()
	add_child(world)
	for i in 60:
		await get_tree().process_frame
	var grid: WorldGrid = GameSession.get_tile_world()
	check(grid != null, "world grid")
	var tile_size: float = grid.TILE_SIZE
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
			if b.name == "NaustMarker":
				continue  # may stand on the shore beyond the cleared tiles
			for corner in [r.position, r.end, Vector2(r.position.x, r.end.y), Vector2(r.end.x, r.position.y)]:
				check(absf(corner.x - center.x) <= tile_size * 1.5 and absf(corner.y - center.y) <= tile_size * 1.5,
					"%s of settlement %d inside the cleared tiles" % [b.name, i])
		for a in rects.size():
			for c in range(a + 1, rects.size()):
				check(not _overlap(buildings[a], buildings[c]), "%s and %s do not overlap" % [buildings[a].name, buildings[c].name])
		var village := world.get_node_or_null("Village_%d" % i) as Node3D
		check(village != null, "settlement %d has its people" % i)
		if village:
			_check_work(village, i, center, tile_size)
			for person in village.get_children():
				var p := Vector2((person as Node3D).global_position.x, (person as Node3D).global_position.z)
				for b in buildings.size():
					if b == 0:
						continue
					check(not _inside_walls(buildings[b], p), "villager not inside %s" % buildings[b].name)
	await _check_idle_outside(world, grid)
	_check_signs_near_only(world, grid)
	world.queue_free()
	await get_tree().process_frame


## A workplace sign in each of the 3x3 tiles, the idle families over the house, and one worker per active slot.
func _check_work(village: Node3D, index: int, center: Vector2, tile_size: float) -> void:
	var player: Player = GameState.get_player(GameSession.players[index].id)
	var tiles := {}
	for w in SettlementWorkView.WORKPLACES:
		var sign := village.get_node_or_null("Signs/Workplace_%s" % w.id) as Label3D
		if sign == null:
			continue
		var off := (Vector2(sign.global_position.x, sign.global_position.z) - center) / tile_size
		var tile := Vector2i(roundi(off.x), roundi(off.y))
		check(absi(tile.x) <= 1 and absi(tile.y) <= 1, "%s of settlement %d inside the 3x3 tiles" % [w.id, index])
		tiles[tile] = true
	check(tiles.size() >= 8, "settlement %d has workplaces in their own tiles (%d of 9)" % [index, tiles.size()])
	var house := village.get_node_or_null("Signs/HouseSign") as Label3D
	check(house != null and house.text == SettlementWorkView.house_text(player.display_name, player.langhus_population,
		player.active_langhus_slots), "settlement %d shows its chieftain and idle families" % index)
	var workers := village.find_children("Worker", "", true, false).size()
	var active := 0
	for slot_id in player.active_langhus_slots:
		if player.active_langhus_slots[slot_id]:
			active += 1
	check(active > 0 and workers > 0 and workers <= active,
		"settlement %d has people at work (%d workers, %d active slots)" % [index, workers, active])


## A family that loses its work leaves the yard and stands outside the 3x3 tiles.
func _check_idle_outside(world: Node, grid: WorldGrid) -> void:
	var player: Player = GameState.get_player(GameSession.players[0].id)
	var family: Family = null
	for f in player.get_families():
		if not f.slot_id.is_empty():
			family = f
			break
	check(family != null, "a working family")
	if family == null:
		return
	player.set_slot_active(family.slot_id, false)
	GameState.langhus_slots_changed.emit()
	await get_tree().process_frame
	check(family.slot_id.is_empty(), "the family is idle")
	var node := world.get_node_or_null("Village_0/Family_%d" % family.looks_seed) as Node3D
	check(node != null and node.get_child_count() > 0, "the idle family is still shown")
	if node == null:
		return
	var tile := grid.get_settlement_tile(0)
	var center := Vector2((tile.x + 0.5) * grid.TILE_SIZE, (tile.y + 0.5) * grid.TILE_SIZE)
	for person in node.get_children():
		var p := Vector2((person as Node3D).global_position.x, (person as Node3D).global_position.z) - center
		check(maxf(absf(p.x), absf(p.y)) > grid.TILE_SIZE * 1.5, "idle %s stands outside the 3x3 tiles" % person.name)
	check(node.find_children("Worker", "", true, false).is_empty(), "nobody of an idle family at work")


## Signs show only while the camera is zoomed in on the farm.
func _check_signs_near_only(world: Node, grid: WorldGrid) -> void:
	var signs := world.get_node_or_null("Village_0/Signs") as Node3D
	check(signs != null, "farm signs")
	if signs == null:
		return
	var tile := grid.get_settlement_tile(0)
	var ground := Vector3((tile.x + 0.5) * grid.TILE_SIZE, 0.0, (tile.y + 0.5) * grid.TILE_SIZE)
	var village_people: WorldVillagePeople = world.get("_village_people")
	var cam := Camera3D.new()
	world.add_child(cam)
	ground.y = (village_people.terrain as TerrainRenderer).get_terrain_surface_height_at(ground.x, ground.z)
	cam.global_position = ground + Vector3(30, 25, 25)
	village_people.update_signs(cam)
	check(signs.visible, "signs show when zoomed in on the farm")
	cam.global_position = ground + Vector3(150, 120, 150)
	village_people.update_signs(cam)
	check(not signs.visible, "signs hide when zoomed out")
	village_people.update_signs(null)
	check(not signs.visible, "no camera, no signs")
	cam.queue_free()


## Axis-aligned world rect around the walls (wall_size meta, rotated by the node's yaw).
func _wall_rect(b: Node3D) -> Rect2:
	var ws: Vector2 = b.get_meta("wall_size")
	var r := Rect2(b.global_position.x, b.global_position.z, 0, 0)
	for sx in [-0.5, 0.5]:
		for sz in [-0.5, 0.5]:
			var w := b.global_transform * Vector3(ws.x * sx, 0, ws.y * sz)
			r = r.expand(Vector2(w.x, w.z))
	return r


func _inside_walls(b: Node3D, p: Vector2) -> bool:
	var ws: Vector2 = b.get_meta("wall_size")
	var local := b.global_transform.affine_inverse() * Vector3(p.x, b.global_position.y, p.y)
	return absf(local.x) < ws.x * 0.5 and absf(local.z) < ws.y * 0.5


## Wall rectangles overlap (oriented): any wall corner of one inside the other, or centres inside.
func _overlap(a: Node3D, b: Node3D) -> bool:
	for pair in [[a, b], [b, a]]:
		var x: Node3D = pair[0]
		var y: Node3D = pair[1]
		var ws: Vector2 = x.get_meta("wall_size")
		for sx in [-0.5, 0.0, 0.5]:
			for sz in [-0.5, 0.0, 0.5]:
				var w := x.global_transform * Vector3(ws.x * sx, 0, ws.y * sz)
				if _inside_walls(y, Vector2(w.x, w.z)):
					return true
	return false
