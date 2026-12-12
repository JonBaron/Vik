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
			_check_work(world, village, i, center, tile_size)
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
	var work_grid: WorldGrid = GameSession.get_tile_world()
	var sea := work_grid.sea_ring_index(work_grid.get_settlement_tile(index)) if work_grid else -1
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
