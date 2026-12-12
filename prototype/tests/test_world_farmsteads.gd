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
	check(world.get_node_or_null("Farmstead_0") == null, "no farm until someone founds one")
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
			_check_work(world, village, i, center, tile_size)
			for person in village.get_children():
				var p := Vector2((person as Node3D).global_position.x, (person as Node3D).global_position.z)
				for b in buildings.size():
					if b == 0:
						continue
					check(not _inside_walls(buildings[b], p), "villager not inside %s" % buildings[b].name)
	await _check_ground_ignores_clickables(world, grid)
	_check_spread_rebuild(world)
	await _check_idle_outside(world, grid)
	_check_signs_near_only(world, grid)
	world.queue_free()
	await get_tree().process_frame


## One workplace building in each of the 3x3 tiles where SettlementWorkView puts it, its sign over the
## roof, the longhouse sign, and the workers by their buildings.
func _check_work(world: Node, village: Node3D, index: int, center: Vector2, tile_size: float) -> void:
	var player: Player = GameState.get_player(GameSession.players[index].id)
	var village_people: WorldVillagePeople = world.get("_village_people")
	var ground := func(x: float, z: float) -> float:
		return (village_people.terrain as TerrainRenderer).get_terrain_surface_height_at(x, z)
	var grid: WorldGrid = GameSession.get_tile_world()
	var sea := grid.sea_ring_index(grid.get_settlement_tile(index)) if grid else -1
	if sea < 0:
		sea = SettlementWorkView.sea_tile(ground, center, tile_size)
	var expected := SettlementWorkView.tile_layout(sea)
	var buildings := {}
	var candidates: Array[Node] = world.get_children()
	var farm := world.get_node_or_null("Farmstead_%d" % index)
	if farm:
		candidates.append_array(farm.get_children())
	for node in candidates:
		if node.has_meta("workplace") and node.get_meta("settlement_index", -1) == index:
			buildings[node.get_meta("workplace")] = node
	var tiles := {}
	for w in SettlementWorkView.WORKPLACES:
		var b := buildings.get(w.id) as Node3D
		check(b != null, "settlement %d has a building for %s" % [index, w.id])
		if b == null:
			continue
		var off := (Vector2(b.global_position.x, b.global_position.z) - center) / tile_size
		var tile := Vector2i(roundi(off.x), roundi(off.y))
		check_eq(tile, expected[w.id], "%s of settlement %d in its tile" % [w.id, index])
		tiles[tile] = true
		var sign_name := "Signs/HouseSign" if w.id == SettlementWorkView.LONGHOUSE_WORKPLACE else "Signs/Workplace_%s" % w.id
		var sign := village.get_node_or_null(sign_name) as Label3D
		check(sign != null and Vector2(sign.global_position.x - b.global_position.x, sign.global_position.z - b.global_position.z).length() < 0.1
			and sign.global_position.y > b.global_position.y, "%s sign of settlement %d over its building" % [w.id, index])
	check_eq(tiles.size(), 9, "settlement %d has a building in each of its 3x3 tiles" % index)
	var house := village.get_node_or_null("Signs/HouseSign") as Label3D
	check(house != null and house.text.begins_with(SettlementWorkView.house_text(player.display_name,
		player.langhus_population, player.active_langhus_slots)), "settlement %d shows its chieftain and idle families" % index)
	var workers := village.find_children("Worker", "", true, false)
	var active := 0
	for slot_id in player.active_langhus_slots:
		if player.active_langhus_slots[slot_id]:
			active += 1
	check(active > 0 and workers.size() > 0 and workers.size() <= active,
		"settlement %d has people at work (%d workers, %d active slots)" % [index, workers.size(), active])
	for worker: Node3D in workers:
		var near := 999.0
		for b: Node3D in buildings.values():
			near = minf(near, Vector2(worker.global_position.x - b.global_position.x, worker.global_position.z - b.global_position.z).length())
		check(near < 16.0, "worker of settlement %d by a workplace building (%.1f m)" % [index, near])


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
	(world.get("_village_people") as WorldVillagePeople).flush()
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


## Ground height under a ship's click box is still the terrain, so the sea side of a farm (sampled two
## tiles out, where every settlement's starter boat lies) does not move when a ship is there.
func _check_ground_ignores_clickables(world: Node, grid: WorldGrid) -> void:
	var terrain := world.get_node("TerrainRenderer") as TerrainRenderer
	var tile := grid.get_settlement_tile(0)
	var p := Vector2((tile.x + 0.5) * grid.TILE_SIZE, (tile.y + 2.5) * grid.TILE_SIZE)
	var before := terrain.get_terrain_surface_height_at(p.x, p.y)
	var box := Node3D.new()
	world.add_child(box)
	box.global_position = Vector3(p.x, before, p.y)
	WorldClickableUtils.add_clickable_area(box, Vector3(10.0, 6.0, 10.0))
	await get_tree().physics_frame
	await get_tree().physics_frame
	check(is_equal_approx(terrain.get_terrain_surface_height_at(p.x, p.y), before),
		"a click box does not raise the ground (%.2f)" % terrain.get_terrain_surface_height_at(p.x, p.y))
	box.queue_free()
	await get_tree().physics_frame


## #91: changed families are rebuilt one person per frame, not all in the turn; old figures stay meanwhile.
func _check_spread_rebuild(world: Node) -> void:
	var vp: WorldVillagePeople = world.get("_village_people")
	var queued := 0
	for v: Dictionary in vp._villages.values():
		for entry: Dictionary in v.families.values():
			entry.signature = ""
			queued += 1
	vp.refresh_families()
	check_eq(vp._pending.size(), queued, "every changed family is queued, none built in the turn")
	var shown := world.find_children("Family_*", "", true, false).size()
	check(shown >= queued, "old figures stay until rebuilt (%d shown)" % shown)
	check_eq(vp.process_pending(0), queued, "the first family is under way")
	check(vp._job.node.get_child_count() <= 1 and not vp._job.node.visible, "one person per frame, hidden until done")
	check_eq(world.find_children("Family_*", "", true, false).size(), shown, "old figures stay while building")
	vp.flush()
	check_eq(vp._pending.size(), 0, "flush builds the rest")
	check_eq(HumanGenerator.visual_age(25.0), HumanGenerator.visual_age(39.0), "adults look the same 18-40")
	check(HumanGenerator.visual_age(7.0) != HumanGenerator.visual_age(8.0), "children change every year")
	check(HumanGenerator.visual_age(44.0) != HumanGenerator.visual_age(46.0), "greying in 5-year steps")


## Founding remeshes and clears the yard asynchronously; wait until every farmstead is up.
func _wait_for_founded_presentation(world: Node) -> void:
	for _i in 180:
		await get_tree().process_frame
		var ready := true
		for i in GameSession.players.size():
			if world.get_node_or_null("Farmstead_%d" % i) == null:
				ready = false
				break
		if ready:
			# One more physics frame so raycasts hit the new mesh.
			await get_tree().process_frame
			return
	check(false, "founded farmsteads did not appear after remesh")


## Terrain foliage must leave the 3×3 yard; WorkArea logging trees under the farmstead may stay.
func _check_yard_cleared_of_terrain_foliage(terrain: TerrainRenderer, center: Vector2i, tile_size: float, farm: Node3D) -> void:
	var foliage: Node3D = terrain.get_node_or_null("Foliage") as Node3D
	if foliage == null:
		return
	var min_x := float(center.x - 1) * tile_size
	var max_x := float(center.x + 2) * tile_size
	var min_z := float(center.y - 1) * tile_size
	var max_z := float(center.y + 2) * tile_size
	var stack: Array[Node] = [foliage]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
			if child is MultiMeshInstance3D:
				continue
			if child is Node3D and child.has_meta("foliage_tile"):
				var tile: Vector2i = child.get_meta("foliage_tile")
				if absi(tile.x - center.x) <= 1 and absi(tile.y - center.y) <= 1:
					check(false, "terrain foliage left the founded yard at tile %s" % tile)
			elif child is MeshInstance3D:
				var p: Vector3 = (child as Node3D).global_position
				if p.x >= min_x and p.x < max_x and p.z >= min_z and p.z < max_z:
					check(false, "loose terrain foliage still in the yard at %s" % p)
	# Intentional logging vegetation lives under the farmstead, not under Foliage.
	var hogst := _find_named(farm, "hogst")
	if hogst:
		check(hogst.get_child_count() > 0, "logging WorkArea kept its trees")


func _find_named(root: Node, name: String) -> Node3D:
	if root == null:
		return null
	if str(root.name) == name and root is Node3D:
		return root as Node3D
	for child in root.get_children():
		var found := _find_named(child, name)
		if found:
			return found
	return null


## The world starts with ships at sea. Put each one on a valid shore and found, so the farm view can be checked.
func _found_every_player(grid: WorldGrid) -> void:
	var sites := SettlementSite.packed_centers(grid)
	for index in GameSession.players.size():
		if index >= sites.size():
			check(false, "no site for player %d" % index)
			return
		var landings := SettlementSite.open_landings(grid, sites[index])
		var ships := GameState.get_player_ships(index)
		if landings.is_empty() or ships.is_empty():
			check(false, "no landing for player %d" % index)
			return
		ships[0].tile_pos = landings[0]
		var owner := GameState.get_player(GameState.get_player_id_at_index(index))
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				owner.exploration.reveal(grid, sites[index] + Vector2i(dx, dy), 0)
		owner.exploration.reveal(grid, landings[0], 1)
		check(GameState.perform_action(owner.id, "found_settlement",
			{"ship_id": ships[0].id, "center": sites[index]}), "player %d founds" % index)
