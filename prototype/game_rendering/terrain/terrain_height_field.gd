class_name TerrainHeightField
extends RefCounted
## Continuous landscape height derived from the tile grid: smooth Catmull-Rom interpolation between
## tile centres, so the tile lattice doesn't show as terraces or a stair-stepped coastline.
## Pure lookup over WorldGrid; no scene node needed. Create a new instance when the grid changes.

var world_grid: WorldGrid
## Added to raw heights so the mesh mean matches the tile mean.
var offset: float = 0.0
var _grid_size: int
var _tile_size: float
var _tile_heights := PackedFloat32Array()


func _init(p_world_grid: WorldGrid) -> void:
	world_grid = p_world_grid
	_grid_size = world_grid.grid_size
	_tile_size = world_grid.TILE_SIZE
	_tile_heights.resize(_grid_size * _grid_size)
	for ix in range(_grid_size):
		for iy in range(_grid_size):
			_tile_heights[ix * _grid_size + iy] = world_grid.get_height_at(Vector2i(ix, iy))
	offset = _compute_offset()


func height_at(world_x: float, world_z: float) -> float:
	return raw_height_at(world_x, world_z) + offset


## Bicubic (Catmull-Rom) over the 4x4 surrounding tile centres, clamped to the inner 2x2 range
## so steep land/sea steps never overshoot (no bumps rising out of the sea next to cliffs).
func raw_height_at(world_x: float, world_z: float) -> float:
	var tx := world_x / _tile_size - 0.5
	var ty := world_z / _tile_size - 0.5
	var ix := floori(tx)
	var iy := floori(ty)
	var fx := tx - float(ix)
	var fy := ty - float(iy)
	var rows := PackedFloat32Array()
	rows.resize(4)
	for j in range(4):
		var y := iy - 1 + j
		rows[j] = _catmull_rom(_height(ix - 1, y), _height(ix, y), _height(ix + 1, y), _height(ix + 2, y), fx)
	var h := _catmull_rom(rows[0], rows[1], rows[2], rows[3], fy)
	var h00 := _height(ix, iy)
	var h10 := _height(ix + 1, iy)
	var h01 := _height(ix, iy + 1)
	var h11 := _height(ix + 1, iy + 1)
	return clampf(h, minf(minf(h00, h10), minf(h01, h11)), maxf(maxf(h00, h10), maxf(h01, h11)))


static func _catmull_rom(p0: float, p1: float, p2: float, p3: float, t: float) -> float:
	var t2 := t * t
	return 0.5 * ((2.0 * p1) + (p2 - p0) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
		+ (3.0 * p1 - p0 - 3.0 * p2 + p3) * t2 * t)


func _height(tx: int, ty: int) -> float:
	return _tile_heights[clampi(tx, 0, _grid_size - 1) * _grid_size + clampi(ty, 0, _grid_size - 1)]


func _compute_offset() -> float:
	var tile_sum := 0.0
	var mesh_sum := 0.0
	for ix in range(_grid_size):
		for iy in range(_grid_size):
			tile_sum += world_grid.get_height_at(Vector2i(ix, iy))
			mesh_sum += raw_height_at((ix + 0.5) * _tile_size, (iy + 0.5) * _tile_size)
	var n := float(_grid_size * _grid_size)
	return (tile_sum - mesh_sum) / n
