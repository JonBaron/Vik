extends "res://tests/farmstead_scene.gd"
## Workplaces, signs and idle families in the world scene, plus the spread-out figure rebuild.
## Founding is repeated so this file can run alone; those founding checks stay in test_farmstead_yard.gd.


func _run_tests() -> void:
	var world := await open_world()
	var grid: WorldGrid = GameSession.get_tile_world()
	if grid == null:
		check(false, "world grid")
		world.queue_free()
		return
	_found_every_player(grid, false)
	await _wait_for_founded_presentation(world)
	var tile_size: float = grid.TILE_SIZE
	for i in GameSession.players.size():
		var tile := grid.get_settlement_tile(i)
		var center := Vector2((tile.x + 0.5) * tile_size, (tile.y + 0.5) * tile_size)
		var village := world.get_node_or_null("Village_%d" % i) as Node3D
		if village:
			_check_work(world, village, i, center, tile_size)
	_check_spread_rebuild(world)
	await _check_idle_outside(world, grid)
	_check_signs_near_only(world, grid)
	world.queue_free()
	await get_tree().process_frame
