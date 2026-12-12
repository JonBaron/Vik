extends "res://tests/test_suite.gd"
## Settlement terrace must sit above default wave crests so the yard stays dry (#168 / #165).


func _run_tests() -> void:
	_test_terrace_clears_default_wave_crest()
	_test_flatten_writes_terrace_height()


func _test_terrace_clears_default_wave_crest() -> void:
	var waves := WaveModel.new()
	var crest: float = WaveModel.WATER_LEVEL + WaveModel.SURFACE_OFFSET + waves.height
	check(WorldGrid.SETTLEMENT_TERRACE > crest,
		"terrace %.2f must clear default crest %.2f" % [WorldGrid.SETTLEMENT_TERRACE, crest])
	# Keep a little headroom for mesh smoothing that pulls toward the beach.
	check(WorldGrid.SETTLEMENT_TERRACE >= crest + 0.5,
		"terrace needs ≥0.5 m margin above crest (got %.2f vs %.2f)" % [
			WorldGrid.SETTLEMENT_TERRACE, crest])


func _test_flatten_writes_terrace_height() -> void:
	var tw := WorldGrid.new()
	tw.set_grid_size(8)
	tw.heightmap.clear()
	tw.terrain.clear()
	for x in range(tw.grid_size):
		var h_row: Array = []
		var t_row: Array = []
		h_row.resize(tw.grid_size)
		t_row.resize(tw.grid_size)
		for y in range(tw.grid_size):
			h_row[y] = -2.0
			t_row[y] = Tiles.Meadow.Id
		tw.heightmap.append(h_row)
		tw.terrain.append(t_row)
	tw.call("_flatten_to_settlement", Vector2i(3, 3))
	var expected: float = tw.get_sea_level_offset() + WorldGrid.SETTLEMENT_TERRACE
	var h: float = float(tw.heightmap[3][3])
	check_eq(h, expected, "settlement center height is sea_level + terrace")
	tw.free()
