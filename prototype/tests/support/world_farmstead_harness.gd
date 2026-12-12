extends "res://tests/test_suite.gd"
## Shared setup and geometry helpers for world-scene farmstead tests (R6).
## Not discovered by CI (lives under tests/support/, not test_*.gd).


## assert_setup: emit the founding checks once (placement file). Work file boots silently so the
## total check count stays the same after the R6 split.
func _boot_founded_world(assert_setup: bool = true) -> Dictionary:
	GameSession.pending_action = "new_game"
	var world: Node = load("res://game_rendering/world/world.tscn").instantiate()
	add_child(world)
	for i in 60:
		await get_tree().process_frame
	var grid: WorldGrid = GameSession.get_tile_world()
	if assert_setup:
		check(grid != null, "world grid")
		check(world.get_node_or_null("Farmstead_0") == null, "no farm until someone founds one")
	_found_every_player(grid, assert_setup)
	await _wait_for_founded_presentation(world, assert_setup)
	return {"world": world, "grid": grid}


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


## Founding remeshes and clears the yard asynchronously; wait until every farmstead is up.
func _wait_for_founded_presentation(world: Node, assert_setup: bool = true) -> void:
	for _i in 180:
		await get_tree().process_frame
		var ready := true
		for i in GameSession.players.size():
			if world.get_node_or_null("Farmstead_%d" % i) == null:
				ready = false
				break
		if ready:
			await get_tree().process_frame
			return
	if assert_setup:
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
func _found_every_player(grid: WorldGrid, assert_setup: bool = true) -> void:
	var sites := SettlementSite.packed_centers(grid)
	for index in GameSession.players.size():
		if index >= sites.size():
			if assert_setup:
				check(false, "no site for player %d" % index)
			return
		var landings := SettlementSite.open_landings(grid, sites[index])
		var ships := GameState.get_player_ships(index)
		if landings.is_empty() or ships.is_empty():
			if assert_setup:
				check(false, "no landing for player %d" % index)
			return
		ships[0].tile_pos = landings[0]
		var owner := GameState.get_player(GameState.get_player_id_at_index(index))
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				owner.exploration.reveal(grid, sites[index] + Vector2i(dx, dy), 0)
		owner.exploration.reveal(grid, landings[0], 1)
		var ok := GameState.perform_action(owner.id, "found_settlement",
			{"ship_id": ships[0].id, "center": sites[index]})
		if assert_setup:
			check(ok, "player %d founds" % index)
