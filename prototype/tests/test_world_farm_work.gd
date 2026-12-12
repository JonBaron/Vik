extends "res://tests/support/world_farmstead_harness.gd"
## Farm workplaces, signs, idle families and village rebuild pacing in the real world scene.


func _run_tests() -> void:
	# Setup assertions live in test_world_farmsteads so the split keeps the same check count.
	var ctx: Dictionary = await _boot_founded_world(false)
	var world: Node = ctx.world
	var grid: WorldGrid = ctx.grid
	var tile_size: float = grid.TILE_SIZE
	for i in GameSession.players.size():
		var tile := grid.get_settlement_tile(i)
		var center := Vector2((tile.x + 0.5) * tile_size, (tile.y + 0.5) * tile_size)
		var village := world.get_node_or_null("Village_%d" % i) as Node3D
		if village:
			await _check_work(world, village, i, center, tile_size)
	await _check_ground_ignores_clickables(world, grid)
	_check_spread_rebuild(world)
	await _check_idle_outside(world, grid)
	_check_signs_near_only(world, grid)
	world.queue_free()
	await get_tree().process_frame


## Visible workplaces from built_workplaces, signs over those buildings, workers by them (#124).
func _check_work(world: Node, village: Node3D, index: int, center: Vector2, tile_size: float) -> void:
	var player: Player = GameState.get_player(GameSession.players[index].id)
	var village_people: WorldVillagePeople = world.get("_village_people")
	var ground := func(x: float, z: float) -> float:
		return (village_people.terrain as TerrainRenderer).get_terrain_surface_height_at(x, z)
	var work_grid: WorldGrid = GameSession.get_tile_world()
	var sea := work_grid.sea_ring_index(work_grid.get_settlement_tile(index)) if work_grid else -1
	if sea < 0:
		sea = SettlementWorkView.sea_tile(ground, center, tile_size)
	var expected := SettlementWorkView.tile_layout(sea)
	var plan := SettlementWorkView.building_plan(sea, player)
	var buildings := {}
	var candidates: Array[Node] = world.get_children()
	var farm := world.get_node_or_null("Farmstead_%d" % index)
	if farm:
		candidates.append_array(farm.get_children())
	for node in candidates:
		if node.has_meta("workplace") and node.get_meta("settlement_index", -1) == index:
			buildings[node.get_meta("workplace")] = node
	var tiles := {}
	for item in plan:
		var wid: String = item.workplace
		var b := buildings.get(wid) as Node3D
		check(b != null, "settlement %d has a building for %s" % [index, wid])
		if b == null:
			continue
		var off := (Vector2(b.global_position.x, b.global_position.z) - center) / tile_size
		var tile := Vector2i(roundi(off.x), roundi(off.y))
		check_eq(tile, expected[wid], "%s of settlement %d in its tile" % [wid, index])
		tiles[tile] = true
		var sign_name := "Signs/HouseSign" if wid == SettlementWorkView.LONGHOUSE_WORKPLACE else "Signs/Workplace_%s" % wid
		var sign := village.get_node_or_null(sign_name) as Label3D
		check(sign != null and Vector2(sign.global_position.x - b.global_position.x, sign.global_position.z - b.global_position.z).length() < 0.1
			and sign.global_position.y > b.global_position.y, "%s sign of settlement %d over its building" % [wid, index])
	check_eq(tiles.size(), plan.size(), "settlement %d shows only its visible workplaces" % index)
	check(not buildings.has("farm"), "settlement %d has no field until a farmer slot is built" % index)
	check(not buildings.has("boatwright"), "settlement %d has no naust until the shipbuilder is built" % index)
	var house := village.get_node_or_null("Signs/HouseSign") as Label3D
	check(house != null and house.text.begins_with(SettlementWorkView.house_text(player.display_name,
		player.langhus_population, player.active_langhus_slots)), "settlement %d shows its chieftain and idle families" % index)
	check(not house.text.contains("Seilmaker"), "sail stock is hidden until SlotSailmaker is built")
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
	if index == 0:
		await _check_build_field_appears(world, player, expected)
		await _check_naust_and_save_layout(world, player, expected)
		await _check_longhouse_grows(world, player)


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


## Paying for the first field adds the åker mesh; unstaffing keeps the building (#124).
func _check_build_field_appears(world: Node, player: Player, expected: Dictionary) -> void:
	player.add_resource(ResourceConstants.Id.LUMBER, 4)
	var before_forest: Node3D = null
	var farm_node := world.get_node_or_null("Farmstead_0") as Node3D
	if farm_node:
		for b in farm_node.get_children():
			if b.get_meta("workplace", "") == "forest":
				before_forest = b
				break
	var forest_pos := before_forest.global_position if before_forest else Vector3.ZERO
	check(GameState.perform_action(player.id, "build_workplace", {"slot_id": "SlotFarmer"}), "build first field")
	for _i in 30:
		await get_tree().process_frame
		var found := false
		for node in world.get_children():
			if node.has_meta("workplace") and node.get_meta("workplace") == "farm" and int(node.get_meta("settlement_index", -1)) == 0:
				found = true
				break
			if String(node.name) == "Farmstead_0":
				for b in node.get_children():
					if str(b.get_meta("workplace", "")) == "farm":
						found = true
						break
		if found:
			break
	var field: Node3D = null
	var forest_after: Node3D = null
	var candidates: Array[Node] = world.get_children()
	var farm_after := world.get_node_or_null("Farmstead_0")
	if farm_after:
		candidates.append_array(farm_after.get_children())
	for node in candidates:
		if int(node.get_meta("settlement_index", -1)) != 0:
			continue
		match str(node.get_meta("workplace", "")):
			"farm":
				field = node
			"forest":
				forest_after = node
	check(field != null, "the field appears after it is built")
	if field:
		var grid: WorldGrid = GameSession.get_tile_world()
		var tile_size: float = grid.TILE_SIZE
		var center_tile: Vector2i = grid.get_settlement_tile(0)
		var center := Vector2((center_tile.x + 0.5) * tile_size, (center_tile.y + 0.5) * tile_size)
		var off := (Vector2(field.global_position.x, field.global_position.z) - center) / tile_size
		check_eq(Vector2i(roundi(off.x), roundi(off.y)), expected.farm, "new field keeps the stable farm tile")
	if before_forest and forest_after:
		check(forest_after.global_position.distance_to(forest_pos) < 0.5, "logging stays put when the field is added")
	player.set_slot_active("SlotFarmer", false)
	GameState.langhus_slots_changed.emit()
	(world.get("_village_people") as WorldVillagePeople).flush()
	await get_tree().process_frame
	var still: Node3D = null
	var again: Array[Node] = world.get_children()
	var farm2 := world.get_node_or_null("Farmstead_0")
	if farm2:
		again.append_array(farm2.get_children())
	for node in again:
		if str(node.get_meta("workplace", "")) == "farm" and int(node.get_meta("settlement_index", -1)) == 0:
			still = node
			break
	check(still != null, "an unstaffed field stays built")


## Building the shipwright adds a naust; forest and field keep their tiles. Save/load restores the plan (#124).
func _check_naust_and_save_layout(world: Node, player: Player, expected: Dictionary) -> void:
	var positions := {}
	var farm := world.get_node_or_null("Farmstead_0") as Node3D
	var scan: Array[Node] = world.get_children()
	if farm:
		scan.append_array(farm.get_children())
	for node in scan:
		if int(node.get_meta("settlement_index", -1)) != 0:
			continue
		var wid := str(node.get_meta("workplace", ""))
		if wid in ["forest", "farm", "sailmaker"]:
			positions[wid] = (node as Node3D).global_position
	player.add_resource(ResourceConstants.Id.LUMBER, 10)
	player.add_resource(ResourceConstants.Id.PLANKS, 6)
	check(GameState.perform_action(player.id, "build_workplace", {"slot_id": "SlotShipbuilder"}), "build shipwright")
	for _i in 40:
		await get_tree().process_frame
		if world.get_node_or_null("NaustMarker") != null:
			break
	var naust := world.get_node_or_null("NaustMarker") as Node3D
	check(naust != null, "naust appears after SlotShipbuilder is built")
	if naust:
		var grid: WorldGrid = GameSession.get_tile_world()
		var tile_size: float = grid.TILE_SIZE
		var center_tile: Vector2i = grid.get_settlement_tile(0)
		var center := Vector2((center_tile.x + 0.5) * tile_size, (center_tile.y + 0.5) * tile_size)
		var off := (Vector2(naust.global_position.x, naust.global_position.z) - center) / tile_size
		check_eq(Vector2i(roundi(off.x), roundi(off.y)), expected.boatwright, "naust stays on the sea tile")
	var after: Array[Node] = world.get_children()
	var farm2 := world.get_node_or_null("Farmstead_0")
	if farm2:
		after.append_array(farm2.get_children())
	for node in after:
		if int(node.get_meta("settlement_index", -1)) != 0:
			continue
		var wid := str(node.get_meta("workplace", ""))
		if positions.has(wid):
			check((node as Node3D).global_position.distance_to(positions[wid]) < 0.5,
				"%s stays put when the naust is added" % wid)

	var saved: Dictionary = SaveSystem._serialize_game_state()
	player.built_workplaces.clear()
	GameState.apply_loaded_state(saved)
	check(Workplace.is_built(player, "SlotFarmer"), "field rebuilds from save")
	check(Workplace.is_built(player, "SlotShipbuilder"), "shipwright rebuilds from save")
	var grid: WorldGrid = GameSession.get_tile_world()
	var sea: int = grid.sea_ring_index(grid.get_settlement_tile(0))
	var plan: Array = SettlementWorkView.building_plan(sea, player)
	var ids := {}
	for item in plan:
		ids[item.workplace] = true
	check(ids.has("farm") and ids.has("boatwright") and ids.has("forest"), "plan after load keeps built facilities")
	GameState.settlement_facilities_changed.emit()
	for _i in 40:
		await get_tree().process_frame
		if world.get_node_or_null("NaustMarker") != null:
			break
	check(world.get_node_or_null("NaustMarker") != null, "naust returns after save/load rebuild")


## Upgrading longhouse_level lengthens the 3D house; forest stays put (#125).
func _check_longhouse_grows(world: Node, player: Player) -> void:
	var marker_name := "LanghusMarker" if player.is_human else "LanghusMarkerAI_0"
	var before := world.get_node_or_null(marker_name) as Node3D
	check(before != null, "level-1 longhouse marker exists")
	if before == null:
		return
	var length1: float = float(before.get_meta("wall_size").x) if before.has_meta("wall_size") else 0.0
	check(length1 >= LonghouseAppearance.length_for_level(1) - 0.5, "starts near level-1 length")
	var forest_before: Node3D = null
	var farm := world.get_node_or_null("Farmstead_0") as Node3D
	if farm:
		for b in farm.get_children():
			if str(b.get_meta("workplace", "")) == "forest":
				forest_before = b
				break
	var forest_pos := forest_before.global_position if forest_before else Vector3.ZERO
	player.add_resource(ResourceConstants.Id.LUMBER, 10)
	check(GameState.perform_action(player.id, "upgrade_longhouse"), "upgrade to level 2")
	check(GameState.perform_action(player.id, "upgrade_longhouse"), "upgrade to level 3")
	check_eq(player.longhouse_level, 3, "player is at level 3")
	for _i in 40:
		await get_tree().process_frame
		var m := world.get_node_or_null(marker_name) as Node3D
		if m and m.has_meta("wall_size") and float(m.get_meta("wall_size").x) >= LonghouseAppearance.length_for_level(3) - 0.5:
			break
	var after := world.get_node_or_null(marker_name) as Node3D
	check(after != null, "longhouse marker survives upgrade rebuild")
	if after == null:
		return
	var length3: float = float(after.get_meta("wall_size").x) if after.has_meta("wall_size") else 0.0
	check(length3 >= LonghouseAppearance.length_for_level(3) - 0.5,
		"level-3 house is longer (%.1f ≥ %.1f)" % [length3, LonghouseAppearance.length_for_level(3)])
	check(length3 > length1 + 1.0, "upgrade visibly lengthens the house (%.1f → %.1f)" % [length1, length3])
	var forest_after: Node3D = null
	var farm2 := world.get_node_or_null("Farmstead_0") as Node3D
	if farm2:
		for b in farm2.get_children():
			if str(b.get_meta("workplace", "")) == "forest":
				forest_after = b
				break
	if forest_before and forest_after:
		check(forest_after.global_position.distance_to(forest_pos) < 0.5, "logging stays put when the house grows")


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
