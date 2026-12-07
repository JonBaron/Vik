class_name TerrainHeightField
extends RefCounted
## Continuous landscape height derived from the tile grid (terrace model with smooth slopes on gentle terrain).
## Pure lookup over WorldGrid; no scene node needed. Create a new instance when the grid changes.

## Terrace model: this fraction of the tile at each edge is transition zone; the centre is flat.
const TRANSITION_MARGIN: float = 0.25
## Below this max neighbor height diff (m): bilinear (smooth slope, no flat center). Above: terrace.
const SMOOTH_HEIGHT_THRESHOLD: float = 6.0

var world_grid: WorldGrid
## Added to raw heights so the mesh mean matches the tile mean.
var offset: float = 0.0
var _grid_size: int
var _tile_size: float


func _init(p_world_grid: WorldGrid) -> void:
	world_grid = p_world_grid
	_grid_size = world_grid.grid_size
	_tile_size = world_grid.TILE_SIZE
	offset = _compute_offset()


func height_at(world_x: float, world_z: float) -> float:
	return raw_height_at(world_x, world_z) + offset


## Corners touching water use the lowest of the four tiles so shorelines don't rise above the sea.
func raw_height_at(world_x: float, world_z: float) -> float:
	var tile_x := world_x / _tile_size
	var tile_y := world_z / _tile_size
	var ix := clampi(int(tile_x), 0, _grid_size - 1)
	var iy := clampi(int(tile_y), 0, _grid_size - 1)
	var fx := clampf(tile_x - float(ix), 0.0, 1.0)
	var fy := clampf(tile_y - float(iy), 0.0, 1.0)

	if _max_neighbor_height_diff(ix, iy) < SMOOTH_HEIGHT_THRESHOLD:
		return _blend_corners(ix, iy, ix + 1, iy + 1, fx, fy)

	var m := TRANSITION_MARGIN
	var in_x := fx >= m and fx <= 1.0 - m
	var in_y := fy >= m and fy <= 1.0 - m
	if in_x and in_y:
		return _height(ix, iy)
	if fx < m and in_y:
		return lerpf(_height(ix - 1, iy), _height(ix, iy), fx / m)
	if fx > 1.0 - m and in_y:
		return lerpf(_height(ix, iy), _height(ix + 1, iy), (fx - (1.0 - m)) / m)
	if fy < m and in_x:
		return lerpf(_height(ix, iy - 1), _height(ix, iy), fy / m)
	if fy > 1.0 - m and in_x:
		return lerpf(_height(ix, iy), _height(ix, iy + 1), (fy - (1.0 - m)) / m)

	var ix0 := ix - 1 if fx < m else ix
	var iy0 := iy - 1 if fy < m else iy
	var u := fx / m if fx < m else (fx - (1.0 - m)) / m
	var v := fy / m if fy < m else (fy - (1.0 - m)) / m
	return _blend_corners(ix0, iy0, ix0 + 1, iy0 + 1, u, v)


func _blend_corners(ix0: int, iy0: int, ix1: int, iy1: int, u: float, v: float) -> float:
	var h00 := _height(ix0, iy0)
	var h10 := _height(ix1, iy0)
	var h01 := _height(ix0, iy1)
	var h11 := _height(ix1, iy1)
	if _is_water(ix0, iy0) or _is_water(ix1, iy0) or _is_water(ix0, iy1) or _is_water(ix1, iy1):
		return minf(minf(h00, h10), minf(h01, h11))
	return lerpf(lerpf(h00, h10, u), lerpf(h01, h11, u), v)


func _clamp_tile(tx: int, ty: int) -> Vector2i:
	return Vector2i(clampi(tx, 0, _grid_size - 1), clampi(ty, 0, _grid_size - 1))


func _height(tx: int, ty: int) -> float:
	return world_grid.get_height_at(_clamp_tile(tx, ty))


func _is_water(tx: int, ty: int) -> bool:
	var t := world_grid.get_terrain_at(_clamp_tile(tx, ty))
	return t == Tiles.DeepSea.Id or t == Tiles.Coast.Id


func _max_neighbor_height_diff(ix: int, iy: int) -> float:
	var h_cur := _height(ix, iy)
	var max_diff := 0.0
	if ix > 0:
		max_diff = maxf(max_diff, absf(h_cur - _height(ix - 1, iy)))
	if ix < _grid_size - 1:
		max_diff = maxf(max_diff, absf(h_cur - _height(ix + 1, iy)))
	if iy > 0:
		max_diff = maxf(max_diff, absf(h_cur - _height(ix, iy - 1)))
	if iy < _grid_size - 1:
		max_diff = maxf(max_diff, absf(h_cur - _height(ix, iy + 1)))
	return max_diff


func _compute_offset() -> float:
	var tile_sum := 0.0
	var mesh_sum := 0.0
	for ix in range(_grid_size):
		for iy in range(_grid_size):
			tile_sum += world_grid.get_height_at(Vector2i(ix, iy))
			mesh_sum += raw_height_at((ix + 0.5) * _tile_size, (iy + 0.5) * _tile_size)
	var n := float(_grid_size * _grid_size)
	return (tile_sum - mesh_sum) / n
