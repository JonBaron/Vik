extends "res://tests/test_suite.gd"
## Soft farmland/rocks shading weights must bleed into neighbour tiles so square tile edges
## are not hard albedo cuts (issue #57).


func _run_tests() -> void:
	_test_weight_at_own_centre()
	_test_weight_bleeds_into_neighbour()
	_test_weight_zero_far_away()
	_test_farmland_uv2_mirrors_weight()


func _single_tile_occupancy(tx: int, ty: int, size: int = 5) -> Array:
	var occupancy: Array = []
	occupancy.resize(size)
	for x in range(size):
		var row: Array = []
		row.resize(size)
		for y in range(size):
			row[y] = x == tx and y == ty
		occupancy[x] = row
	return occupancy


func _test_weight_at_own_centre() -> void:
	var occ := _single_tile_occupancy(2, 2)
	var w: float = TerrainMeshBuilder.type_weight_at(occ, 2.5, 2.5,
		TerrainMeshBuilder.FARMLAND_FULL_RADIUS, TerrainMeshBuilder.FARMLAND_FADE_RADIUS)
	check_eq(w, 1.0, "weight is full at farmland tile centre")


func _test_weight_bleeds_into_neighbour() -> void:
	var occ := _single_tile_occupancy(2, 2)
	# Just across the shared edge into the eastern neighbour (tile 3,2).
	var at_edge: float = TerrainMeshBuilder.type_weight_at(occ, 3.0, 2.5,
		TerrainMeshBuilder.FARMLAND_FULL_RADIUS, TerrainMeshBuilder.FARMLAND_FADE_RADIUS)
	check(at_edge > 0.15, "weight still visible on neighbour side of tile edge (got %s)" % at_edge)
	check(at_edge < 0.95, "weight is not full past the tile edge (got %s)" % at_edge)
	var deeper: float = TerrainMeshBuilder.type_weight_at(occ, 3.35, 2.5,
		TerrainMeshBuilder.FARMLAND_FULL_RADIUS, TerrainMeshBuilder.FARMLAND_FADE_RADIUS)
	check(deeper < at_edge, "weight falls off further into the neighbour (%s < %s)" % [deeper, at_edge])


func _test_weight_zero_far_away() -> void:
	var occ := _single_tile_occupancy(2, 2)
	var w: float = TerrainMeshBuilder.type_weight_at(occ, 0.5, 0.5,
		TerrainMeshBuilder.FARMLAND_FULL_RADIUS, TerrainMeshBuilder.FARMLAND_FADE_RADIUS)
	check_eq(w, 0.0, "weight is zero far from farmland")


func _test_farmland_uv2_mirrors_weight() -> void:
	var uv2: Vector2 = TerrainMeshBuilder._farmland_uv2(0.42)
	check(is_equal_approx(uv2.x, 0.42), "UV2.x carries farmland weight")
	check(is_equal_approx(uv2.y, 0.42), "UV2.y mirrors farmland weight")
	var zero: Vector2 = TerrainMeshBuilder._farmland_uv2(0.0)
	check_eq(zero, Vector2.ZERO, "zero weight clears UV2")
