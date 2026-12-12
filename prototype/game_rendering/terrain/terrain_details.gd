class_name TerrainDetails
extends Node
## Quaternius Ultimate Nature Pack: trees, scatter (rocks, grass, crops) and foliage placement.
## Used by TerrainRenderer; holds foliage material lists for season updates.
##
## Units: All distances and sizes in meters. World grid: TILE_SIZE m per tile, grid_size×grid_size tiles.
## Map size = grid_size * TILE_SIZE (e.g. 56×32 = 1792 m).
## Quaternius FBX and billboard dimensions share the NaturePack world scale.
##
## LOD strategy: Godot visibility_range + VISIBILITY_RANGE_FADE_SELF (screen-space dither) on trees/billboards.
##   Full mesh trees: visible until BILLBOARD_START_DISTANCE, fading across TREE_LOD_FADE_M
##   Billboard quads: fade in from BILLBOARD_LOD_BEGIN across the same band, then stay to the map edge
##   Scatter (rocks, grass): visible 0..SCATTER_VISIBILITY_DISTANCE (hard cutoff, no tree LOD fade)
##   BILLBOARD_LOD_BEGIN + TREE_LOD_FADE_M == BILLBOARD_START_DISTANCE, so the two crossfade instead of stacking

const QuaterniusBillboard = preload("res://game_rendering/terrain/quaternius_billboard.gd")
const QuaterniusScale = preload("res://game_rendering/terrain/quaternius_scale.gd")
const QuaterniusSeasonColors = preload("res://game_rendering/terrain/quaternius_season_colors.gd")
const QuaterniusNaturalColors = preload("res://game_rendering/terrain/quaternius_natural_colors.gd")
const _WILLOW_FOLIAGE_SHADER: Shader = preload("res://game_rendering/shaders/willow_foliage.gdshader")

# Quaternius Ultimate Nature Pack (FBX) - two tree types: deciduous (løv) and coniferous (bartre)
const QUATERNIUS_FBX_BASE: String = "res://game_rendering/world/assets/Ultimate Nature Pack by Quaternius/FBX/"
const _QUATERNIUS_DECIDUOUS_SCENES: Array[String] = [
	"CommonTree_1.fbx", "CommonTree_2.fbx", "CommonTree_3.fbx", "CommonTree_4.fbx", "CommonTree_5.fbx",
	"BirchTree_1.fbx", "BirchTree_2.fbx", "BirchTree_3.fbx", "BirchTree_4.fbx", "BirchTree_5.fbx",
	"Willow_1.fbx", "Willow_2.fbx", "Willow_3.fbx", "Willow_4.fbx", "Willow_5.fbx"
]
const _QUATERNIUS_CONIFEROUS_SCENES: Array[String] = [
	"PineTree_1.fbx", "PineTree_2.fbx", "PineTree_3.fbx", "PineTree_4.fbx", "PineTree_5.fbx"
]

# Random scatter on forest tiles: exclude dead trees/logs to avoid "doubled" look with live trees.
const _QUATERNIUS_FOREST_SCATTER_SCENES: Array[String] = [
	"Rock_1.fbx", "Rock_2.fbx", "Rock_3.fbx", "Rock_4.fbx", "Rock_5.fbx", "Rock_6.fbx", "Rock_7.fbx",
	"Rock_Moss_1.fbx", "Rock_Moss_2.fbx", "Rock_Moss_3.fbx", "Rock_Moss_4.fbx", "Rock_Moss_5.fbx", "Rock_Moss_6.fbx", "Rock_Moss_7.fbx",
	"Bush_1.fbx", "Bush_2.fbx", "BushBerries_1.fbx", "BushBerries_2.fbx",
	"Grass.fbx", "Grass_2.fbx", "Grass_Short.fbx",
	"Plant_1.fbx", "Plant_2.fbx", "Plant_3.fbx", "Flowers.fbx"
]
# Random scatter objects (rocks, grass, bushes, plants, etc.) placed on non-forest land tiles
const _QUATERNIUS_OTHER_SCENES: Array[String] = [
	"Rock_1.fbx", "Rock_2.fbx", "Rock_3.fbx", "Rock_4.fbx", "Rock_5.fbx", "Rock_6.fbx", "Rock_7.fbx",
	"Rock_Moss_1.fbx", "Rock_Moss_2.fbx", "Rock_Moss_3.fbx", "Rock_Moss_4.fbx", "Rock_Moss_5.fbx", "Rock_Moss_6.fbx", "Rock_Moss_7.fbx",
	"Bush_1.fbx", "Bush_2.fbx", "BushBerries_1.fbx", "BushBerries_2.fbx",
	"Grass.fbx", "Grass_2.fbx", "Grass_Short.fbx",
	"Plant_1.fbx", "Plant_2.fbx", "Plant_3.fbx",
	"Flowers.fbx", "Corn_1.fbx", "Corn_2.fbx", "Wheat.fbx",
	"TreeStump.fbx", "TreeStump_Moss.fbx", "WoodLog.fbx", "WoodLog_Moss.fbx",
	"CommonTree_Dead_1.fbx", "CommonTree_Dead_2.fbx", "CommonTree_Dead_3.fbx", "CommonTree_Dead_4.fbx", "CommonTree_Dead_5.fbx",
	"BirchTree_Dead_1.fbx", "BirchTree_Dead_2.fbx", "BirchTree_Dead_3.fbx", "BirchTree_Dead_4.fbx", "BirchTree_Dead_5.fbx",
	"Willow_Dead_1.fbx", "Willow_Dead_2.fbx", "Willow_Dead_3.fbx", "Willow_Dead_4.fbx", "Willow_Dead_5.fbx"
]
const QUATERNIUS_RANDOM_PER_TILE_MIN: int = 1
const QUATERNIUS_RANDOM_PER_TILE_MAX: int = 5 # +20% vs 4 (more scatter per tile)

# Subsets for _create_placeholder_foliage (rocks/boulders, dead trees/stumps)
const _QUATERNIUS_ROCK_SCENES: Array[String] = [
	"Rock_1.fbx", "Rock_2.fbx", "Rock_3.fbx", "Rock_4.fbx", "Rock_5.fbx", "Rock_6.fbx", "Rock_7.fbx",
	"Rock_Moss_1.fbx", "Rock_Moss_2.fbx", "Rock_Moss_3.fbx", "Rock_Moss_4.fbx", "Rock_Moss_5.fbx", "Rock_Moss_6.fbx", "Rock_Moss_7.fbx"
]
const _QUATERNIUS_DEAD_TREE_STUMP_SCENES: Array[String] = [
	"TreeStump.fbx", "TreeStump_Moss.fbx",
	"CommonTree_Dead_1.fbx", "CommonTree_Dead_2.fbx", "CommonTree_Dead_3.fbx", "CommonTree_Dead_4.fbx", "CommonTree_Dead_5.fbx",
	"BirchTree_Dead_1.fbx", "BirchTree_Dead_2.fbx", "BirchTree_Dead_3.fbx", "BirchTree_Dead_4.fbx", "BirchTree_Dead_5.fbx",
	"Willow_Dead_1.fbx", "Willow_Dead_2.fbx", "Willow_Dead_3.fbx", "Willow_Dead_4.fbx", "Willow_Dead_5.fbx"
]
const _QUATERNIUS_CROP_SCENES: Array[String] = ["Wheat.fbx", "Corn_1.fbx", "Corn_2.fbx"]
const _QUATERNIUS_GRASS_SCENES: Array[String] = ["Grass.fbx", "Grass_2.fbx", "Grass_Short.fbx"]
const _QUATERNIUS_PLANT_SCENES: Array[String] = ["Plant_1.fbx", "Plant_2.fbx", "Plant_3.fbx"]
const _QUATERNIUS_FLOWERS_SCENE: String = "Flowers.fbx"

# Foliage placement
const FOLIAGE_MIN_HEIGHT_ABOVE_WATER: float = 1.5 # Do not place foliage where terrain surface is below this above water (was 1.0; trees on water)
const FOLIAGE_COAST_MARGIN: float = 0.55 # Tiles adjacent to water: use 35% margin to avoid placing at edge (blend zone)
const FOLIAGE_MAX_SLOPE: float = 0.65 # Max slope for placing FBX/foliage (0=flat, 1=vertical)
## Min horizontal distance (m) between any two tree / crop / scatter samples on the same tile.
## Without this, independent random loops often place a tree, rock, and bush at nearly the same XZ.
const FOLIAGE_MIN_PLACEMENT_SEPARATION_M: float = 4.5
## Trunk spacing for trees. Crowns are two thirds of the old size, so they can stand closer
## and still read as one forest instead of isolated stems.
const TREE_MIN_PLACEMENT_SEPARATION_M: float = 3.0
const FOLIAGE_PLACEMENT_MAX_ATTEMPTS: int = 36
## Scatter, crops and the odd tree on open land.
const FOLIAGE_DENSITY_FACTOR: float = 0.5
## Forest tiles only. Linear size 2/3 leaves 4/9 of the canopy area, so counts rise by (3/2)^2
## over the shared factor. Tree meshes stay at QuaterniusScale.SIZE_FACTOR.
const FOREST_DENSITY_FACTOR: float = 0.5 * (3.0 / 2.0) * (3.0 / 2.0)
## Grid size above which foliage density is scaled down to keep object count manageable.
const DENSITY_SCALE_GRID_THRESHOLD: int = 64
## Grid size above which chunk-based lazy loading is used. Chunk mode = per-chunk billboard visibility.
const CHUNK_MODE_GRID_THRESHOLD: int = 48
## Tiles per chunk (8x8).
const CHUNK_SIZE: int = 8
## Chunk radius around camera (load chunks within this distance).
## Must be >= num_chunks to always load whole map; otherwise distant islands appear naked.
const CHUNK_LOAD_RADIUS: int = 16
## Seconds between chunk update checks (throttle _process).
const CHUNK_UPDATE_INTERVAL: float = 0.5
## Full mesh trees: GeometryInstance3D visibility_range_end (m).
## The default orbit is 400 m, so the forest you are looking at stays a mesh. Beyond this, billboards.
const BILLBOARD_START_DISTANCE: float = 520.0
## Width of the dithered crossfade (m). Mesh end margin and billboard begin margin both use it.
const TREE_LOD_FADE_M: float = 100.0
## Billboard batch visibility_range_begin (m). Meshes are still full here and gone TREE_LOD_FADE_M later.
const BILLBOARD_LOD_BEGIN: float = BILLBOARD_START_DISTANCE - TREE_LOD_FADE_M
## Scatter (rocks, grass, bushes) visibility: shorter than trees but far enough to avoid empty terrain.
const SCATTER_VISIBILITY_DISTANCE: float = 500.0
## Fallback when map size unknown. Normally computed from grid_size * tile_size (map diagonal * 1.5).
const BILLBOARD_FAR_DISTANCE_FALLBACK: float = 5000.0
## Spatial cell size for billboard MultiMeshes (#193). Godot visibility_range uses the MMI node
## origin, so one map-/chunk-wide batch made distant forests vanish (or double-draw near trees)
## when the camera moved relative to that single origin. ~4 tiles keeps cell radius under the fade band.
const BILLBOARD_CELL_SIZE_M: float = 128.0
## Number of batches to spread billboard season updates over (avoids performance spike).
const BILLBOARD_UPDATE_BATCHES: int = 8

# Scene cache: path -> PackedScene. Avoids loading same FBX for every instance.
var _scene_cache: Dictionary = {}

# Chunk-based lazy loading state
var _chunk_mode: bool = false
var _chunks: Dictionary = {} # Vector2i (chunk coord) -> Node3D (container)
var _terrain_renderer: Node = null
var _world_grid: WorldGrid = null
var _foliage_container: Node3D = null
var _last_camera_chunk: Vector2i = Vector2i(-99999, -99999)
var _chunk_update_timer: float = 0.0

# Foliage material lists for season updates (filled during place_foliage)
var deciduous_foliage_materials: Array[StandardMaterial3D] = []
var coniferous_foliage_materials: Array[StandardMaterial3D] = []
var farmland_crops: Array[MeshInstance3D] = []
# Billboard ShaderMaterials: parallel to billboard_foliage_variants. Updated on season change.
var billboard_foliage_materials: Array[ShaderMaterial] = []
var billboard_foliage_variants: Array[String] = []
## Willow leaf surfaces (Green/DarkGreen): shader mats; idx = palette index for get_foliage_color_for_phase.
var willow_leaf_season_materials: Array[Dictionary] = []

# Gradual billboard update state (apply_billboard_season_gradual)
var _billboard_gradual_phase: int = 0
var _billboard_gradual_index: int = 0
var _billboard_gradual_batch_size: int = 1
var _billboard_gradual_interval: float = 0.3
## Cleared ground (e.g. where ships are drawn up on the beach): capsules { "a": Vector2, "b": Vector2, "r": float }
## in world XZ. No foliage is placed there, also when chunks are reloaded.
var _clear_zones: Array[Dictionary] = []
var _clear_zone_keys: Dictionary = {}
var _fog_knowledge: ExplorationKnowledge
var _fog_texture: Texture2D
var _fog_extent: float = 1.0
var _fog_discovered_count: int = -1


## Clear material/crop lists and chunk state (call before regenerating foliage).
func clear_foliage_tracking() -> void:
	deciduous_foliage_materials.clear()
	coniferous_foliage_materials.clear()
	billboard_foliage_materials.clear()
	billboard_foliage_variants.clear()
	willow_leaf_season_materials.clear()
	farmland_crops.clear()
	_clear_zones.clear()
	_clear_zone_keys.clear()
	_fog_knowledge = null
	_fog_texture = null
	_fog_discovered_count = -1
	_chunk_mode = false
	set_process(false)
	_chunks.clear()
	_terrain_renderer = null
	_world_grid = null
	_foliage_container = null


## How many trees a tile asks for before slope, water and spacing reject some.
## Forest uses FOREST_DENSITY_FACTOR. Open land keeps FOLIAGE_DENSITY_FACTOR. A forest tile keeps at least one.
static func scaled_tree_count(terrain_type: String, raw_count: int, density_scale: float) -> int:
	var factor := FOLIAGE_DENSITY_FACTOR
	if terrain_type == Tiles.HardWoodForest.Id or terrain_type == Tiles.SoftWoodForest.Id:
		factor = FOREST_DENSITY_FACTOR
	var count := maxi(0, int(round(float(raw_count) * density_scale * factor)))
	if terrain_type == Tiles.HardWoodForest.Id or terrain_type == Tiles.SoftWoodForest.Id:
		return maxi(1, count)
	return count


## One draw from the tile stream: the unscaled tree count for this terrain.
static func raw_tree_count(terrain_type: String, rng: RandomNumberGenerator, foliage_density: float) -> int:
	if terrain_type == Tiles.SoftWoodForest.Id:
		return rng.randi_range(8, 14)
	if terrain_type == Tiles.HardWoodForest.Id:
		return rng.randi_range(10, 20)
	if terrain_type == Tiles.Meadow.Id:
		return rng.randi_range(1, 5)
	if terrain_type == Tiles.Farmland.Id:
		return rng.randi_range(0, 2)
	if terrain_type == Tiles.Bog.Id:
		return rng.randi_range(2, 5)
	if terrain_type == Tiles.Rocks.Id:
		return 0
	if rng.randf() < foliage_density:
		return rng.randi_range(0, 4)
	return 0


## Same count every time for a world seed and tile. Does not place anything.
static func planned_tree_count(world_seed: int, tile: Vector2i, terrain_type: String, density_scale: float, foliage_density: float = 1.0) -> int:
	var rng := TileFoliageRandom.for_tile(world_seed, tile)
	return scaled_tree_count(terrain_type, raw_tree_count(terrain_type, rng, foliage_density), density_scale)


## Place trees and scatter on land tiles. Requires terrain mesh to exist for raycasts.
## progress_callback: optional Callable(progress_0_to_1: float) called periodically during placement.
## For large worlds (grid_size > CHUNK_MODE_GRID_THRESHOLD), uses chunk-based lazy loading.
func place_foliage(terrain_renderer: Node, world_grid: WorldGrid, foliage_container: Node3D, progress_callback: Callable = Callable()) -> void:
	clear_foliage_tracking()
	_chunk_mode = world_grid.grid_size > CHUNK_MODE_GRID_THRESHOLD
	if _chunk_mode:
		_terrain_renderer = terrain_renderer
		_world_grid = world_grid
		_foliage_container = foliage_container
		_chunks.clear()
		_last_camera_chunk = Vector2i(-99999, -99999)
		_chunk_update_timer = 0.0
		var center_tile := world_grid.get_human_settlement_tile()
		if center_tile.x < 0 or center_tile.y < 0:
			center_tile = Vector2i(world_grid.grid_size / 2, world_grid.grid_size / 2)
		var center_chunk := Vector2i(center_tile.x / CHUNK_SIZE, center_tile.y / CHUNK_SIZE)
		var placed := 0
		for cx in range(center_chunk.x - CHUNK_LOAD_RADIUS, center_chunk.x + CHUNK_LOAD_RADIUS + 1):
			for cy in range(center_chunk.y - CHUNK_LOAD_RADIUS, center_chunk.y + CHUNK_LOAD_RADIUS + 1):
				placed += _place_foliage_for_chunk(terrain_renderer, world_grid, foliage_container, cx, cy)
		_last_camera_chunk = center_chunk
		set_process(true)
		if progress_callback.is_valid():
			progress_callback.call(1.0)
		var total_bb_materials := billboard_foliage_materials.size()
		print("TerrainDetails: Chunk mode - placed %d foliage objects, %d billboard materials, %d chunks loaded" % [placed, total_bb_materials, _chunks.size()])
	else:
		set_process(false)
		await _place_foliage(terrain_renderer, world_grid, foliage_container, progress_callback)


func _process(delta: float) -> void:
	if not _chunk_mode or not _terrain_renderer or not _world_grid or not _foliage_container:
		return
	var cam = get_viewport().get_camera_3d()
	if not cam:
		return
	var cam_pos: Vector3 = cam.global_position
	var tile_size: float = _world_grid.TILE_SIZE
	var cam_chunk := Vector2i(int(cam_pos.x / tile_size) / CHUNK_SIZE, int(cam_pos.z / tile_size) / CHUNK_SIZE)
	_chunk_update_timer += delta
	if _chunk_update_timer < CHUNK_UPDATE_INTERVAL:
		return
	_chunk_update_timer = 0.0
	var num_chunks: int = (_world_grid.grid_size + CHUNK_SIZE - 1) / CHUNK_SIZE
	# When camera is outside map (e.g. terrain test fly-around), clamp to map bounds so we keep all chunks
	var effective_cam_chunk := Vector2i(clampi(cam_chunk.x, 0, num_chunks - 1), clampi(cam_chunk.y, 0, num_chunks - 1))
	if effective_cam_chunk == _last_camera_chunk:
		return
	_last_camera_chunk = effective_cam_chunk
	# Unload chunks outside radius (use effective_cam_chunk so camera outside map doesn't unload everything)
	var to_remove: Array[Vector2i] = []
	for chunk_key in _chunks:
		var dx: int = abs(chunk_key.x - effective_cam_chunk.x)
		var dy: int = abs(chunk_key.y - effective_cam_chunk.y)
		if dx > CHUNK_LOAD_RADIUS or dy > CHUNK_LOAD_RADIUS:
			to_remove.append(chunk_key)
	for key in to_remove:
		var container: Node3D = _chunks[key] as Node3D
		_chunks.erase(key)
		if is_instance_valid(container):
			container.queue_free()
	# Load new chunks (clamped to map bounds; _place_foliage_for_chunk also validates)
	var cx_min := maxi(0, effective_cam_chunk.x - CHUNK_LOAD_RADIUS)
	var cx_max := mini(num_chunks - 1, effective_cam_chunk.x + CHUNK_LOAD_RADIUS)
	var cy_min := maxi(0, effective_cam_chunk.y - CHUNK_LOAD_RADIUS)
	var cy_max := mini(num_chunks - 1, effective_cam_chunk.y + CHUNK_LOAD_RADIUS)
	for cx in range(cx_min, cx_max + 1):
		for cy in range(cy_min, cy_max + 1):
			var key := Vector2i(cx, cy)
			if not _chunks.has(key):
				_place_foliage_for_chunk(_terrain_renderer, _world_grid, _foliage_container, cx, cy)


func _place_foliage_for_chunk(terrain_renderer: Node, world_grid: WorldGrid, foliage_container: Node3D, chunk_cx: int, chunk_cy: int) -> int:
	var key := Vector2i(chunk_cx, chunk_cy)
	if _chunks.has(key):
		return 0
	var num_chunks: int = (world_grid.grid_size + CHUNK_SIZE - 1) / CHUNK_SIZE
	if chunk_cx < 0 or chunk_cy < 0 or chunk_cx >= num_chunks or chunk_cy >= num_chunks:
		return 0
	var tile_start_x := chunk_cx * CHUNK_SIZE
	var tile_start_y := chunk_cy * CHUNK_SIZE
	var tile_end_x := mini(tile_start_x + CHUNK_SIZE, world_grid.grid_size)
	var tile_end_y := mini(tile_start_y + CHUNK_SIZE, world_grid.grid_size)
	if tile_start_x >= tile_end_x or tile_start_y >= tile_end_y:
		return 0
	var tile_size: float = world_grid.TILE_SIZE
	var chunk_center := Vector3((tile_start_x + tile_end_x) / 2.0 * tile_size, 0.0, (tile_start_y + tile_end_y) / 2.0 * tile_size)
	var container := Node3D.new()
	container.name = "Chunk_%d_%d" % [chunk_cx, chunk_cy]
	container.position = chunk_center
	# Billboards go into chunk container (not separate billboard_container) so visibility_range
	# is per-chunk (distance from camera to chunk center). No billboard_target = use container.
	var placed: int = _place_foliage_in_tile_range(terrain_renderer, world_grid, container, tile_start_x, tile_end_x, tile_start_y, tile_end_y, chunk_center)
	foliage_container.add_child(container)
	_chunks[key] = container
	return placed


func _place_foliage(terrain_renderer: Node, world_grid: WorldGrid, foliage_container: Node3D, progress_callback: Callable = Callable()) -> void:
	var placed: int = _place_foliage_in_tile_range(terrain_renderer, world_grid, foliage_container, 0, world_grid.grid_size, 0, world_grid.grid_size)
	if progress_callback.is_valid():
		progress_callback.call(1.0)
	await terrain_renderer.get_tree().process_frame
	var forest_counts = {Tiles.SoftWoodForest.Id: 0, Tiles.HardWoodForest.Id: 0}
	for fx in range(world_grid.grid_size):
		for fy in range(world_grid.grid_size):
			var t = world_grid.get_terrain_at(Vector2i(fx, fy))
			if t in forest_counts:
				forest_counts[t] += 1
	print("TerrainDetails: Forest tiles - barskog: %d, eikeskog: %d" % [forest_counts[Tiles.SoftWoodForest.Id], forest_counts[Tiles.HardWoodForest.Id]])
	print("TerrainDetails: Placed %d foliage objects" % placed)


## Place foliage (trees, crops, scatter) and billboards in a tile range.
## billboard_origin: coordinate offset for local positioning (chunk center in chunk mode, Vector3.ZERO for full map).
## create_meshes: if false, skip full mesh objects (trees, scatter) and only collect billboard data.
## billboard_target: when set (chunk mode), add billboards here at map center so visibility works from any camera pos.
## billboard_origin_for_instances: when billboard_target set, use this (map_center) for instance positions.
func _place_foliage_in_tile_range(terrain_renderer: Node, world_grid: WorldGrid, container: Node3D, tile_start_x: int, tile_end_x: int, tile_start_y: int, tile_end_y: int, billboard_origin: Vector3 = Vector3.ZERO, create_meshes: bool = true, billboard_target: Node3D = null, billboard_origin_for_instances: Vector3 = Vector3.ZERO) -> int:
	var water_level: float = 0.0
	if terrain_renderer.has_method("get_water_level"):
		water_level = terrain_renderer.get_water_level()
	var grid_size: int = world_grid.grid_size
	var tile_size: float = world_grid.TILE_SIZE
	var placed: int = 0

	var density_scale: float = 1.0
	if grid_size > DENSITY_SCALE_GRID_THRESHOLD:
		density_scale = float(DENSITY_SCALE_GRID_THRESHOLD) / float(grid_size)

	var deciduous_data: Array[Dictionary] = []
	var coniferous_data: Array[Dictionary] = []

	for x in range(tile_start_x, tile_end_x):
		for y in range(tile_start_y, tile_end_y):
			if world_grid.is_tile_in_settlement(Vector2i(x, y)):
				continue
			var terrain_type: String = world_grid.get_terrain_at(Vector2i(x, y))
			if terrain_type in [Tiles.DeepSea.Id, Tiles.Coast.Id]:
				continue
			var tile_type = Tiles.get_by_id(terrain_type)
			if not tile_type:
				continue
			# One list per land tile: trees, crops, and scatter share it so they do not stack at the same XZ.
			var tile_rng := TileFoliageRandom.for_tile(world_grid.world_seed, Vector2i(x, y))
			var tile_occupied_xz: Array[Vector2] = []
			var fol_margin: float = tile_size * (FOLIAGE_COAST_MARGIN if _has_adjacent_water(world_grid, x, y) else 0.05)
			var foliage_list = tile_type.Foliage
			var density = tile_type.FoliageDensity

			if not foliage_list.is_empty() and density > 0:
				var density_value: float = density
				var trees_per_tile := scaled_tree_count(terrain_type, raw_tree_count(terrain_type, tile_rng, density_value), density_scale)

				var tree_types: Array = ["oak_tree", "ash_tree", "birch_tree", "pine_tree", "spruce_tree"]
				var filtered_list: Array = []

				if terrain_type in [Tiles.HardWoodForest.Id, Tiles.SoftWoodForest.Id]:
					for f in foliage_list:
						var f_str: String = str(f)
						if tree_types.has(f_str):
							filtered_list.append(f_str)
					if filtered_list.is_empty():
						match terrain_type:
							Tiles.SoftWoodForest.Id:
								filtered_list = ["pine_tree", "birch_tree", "birch_tree"] # Barskog med bjørkeinnslag
							Tiles.HardWoodForest.Id:
								filtered_list = ["oak_tree", "ash_tree"]
							_:
								filtered_list = ["pine_tree"]
				else:
					filtered_list = foliage_list

				for _i in range(trees_per_tile):
					var foliage_type: String = filtered_list[tile_rng.randi() % filtered_list.size()]
					var sample_xz: Vector2 = _sample_tile_xz_avoiding_overlap(tile_occupied_xz, tile_size, fol_margin, TREE_MIN_PLACEMENT_SEPARATION_M, FOLIAGE_PLACEMENT_MAX_ATTEMPTS, tile_rng)
					if is_inf(sample_xz.x):
						continue
					var local_x: float = sample_xz.x
					var local_z: float = sample_xz.y
					var world_x: float = x * tile_size + local_x
					var world_z: float = y * tile_size + local_z
					if is_cleared(world_x, world_z):
						continue

					var surface: Dictionary = _get_terrain_surface_via_renderer(terrain_renderer, world_x, world_z)
					var pos: Vector3
					if surface.is_empty():
						var height: float = _get_height_via_renderer(terrain_renderer, world_x, world_z, grid_size, tile_size)
						if height < water_level + FOLIAGE_MIN_HEIGHT_ABOVE_WATER:
							continue
						pos = Vector3(world_x, height, world_z)
					else:
						var pos_val: Vector3 = surface.position
						if pos_val.y < water_level + FOLIAGE_MIN_HEIGHT_ABOVE_WATER:
							continue
						if _slope_from_normal(surface.normal) > FOLIAGE_MAX_SLOPE:
							continue
						pos = pos_val
					tile_occupied_xz.append(Vector2(local_x, local_z))
					var size_scale: float = tile_rng.randf_range(0.7, 1.3)
					var is_deciduous: bool = foliage_type in ["oak_tree", "ash_tree", "birch_tree"]
					var scene_name: String = _QUATERNIUS_DECIDUOUS_SCENES[tile_rng.randi() % _QUATERNIUS_DECIDUOUS_SCENES.size()] if is_deciduous else _QUATERNIUS_CONIFEROUS_SCENES[tile_rng.randi() % _QUATERNIUS_CONIFEROUS_SCENES.size()]
					var data: Dictionary = {"tile": Vector2i(x, y), "pos": pos, "scale": size_scale, "rotation_y": tile_rng.randf() * TAU, "scene_name": scene_name}
					if foliage_type in tree_types:
						if is_deciduous:
							deciduous_data.append(data)
						else:
							coniferous_data.append(data)
					if create_meshes:
						var local_pos: Vector3 = pos - billboard_origin
						var foliage_obj: Node3D = _create_placeholder_foliage(foliage_type, local_pos, size_scale, scene_name, tile_rng, data.rotation_y)
						if foliage_obj:
							_tag_tile_object(foliage_obj, Vector2i(x, y))
							container.add_child(foliage_obj)
							_apply_visibility_range(foliage_obj, BILLBOARD_START_DISTANCE, true)
							placed += 1

				if create_meshes and terrain_type == Tiles.Farmland.Id:
					var crops_count: int = maxi(1, int(round(tile_rng.randi_range(2, 5) * density_scale * FOLIAGE_DENSITY_FACTOR)))
					for _c in range(crops_count):
						var crop_sample: Vector2 = _sample_tile_xz_avoiding_overlap(tile_occupied_xz, tile_size, fol_margin, FOLIAGE_MIN_PLACEMENT_SEPARATION_M, FOLIAGE_PLACEMENT_MAX_ATTEMPTS, tile_rng)
						if is_inf(crop_sample.x):
							continue
						var local_x: float = crop_sample.x
						var local_z: float = crop_sample.y
						var world_x: float = x * tile_size + local_x
						var world_z: float = y * tile_size + local_z
						if is_cleared(world_x, world_z):
							continue
						var surface: Dictionary = _get_terrain_surface_via_renderer(terrain_renderer, world_x, world_z)
						var pos: Vector3
						if surface.is_empty():
							var height: float = _get_height_via_renderer(terrain_renderer, world_x, world_z, grid_size, tile_size)
							if height < water_level + FOLIAGE_MIN_HEIGHT_ABOVE_WATER:
								continue
							pos = Vector3(world_x, height, world_z)
						else:
							var pos_val: Vector3 = surface.position
							if pos_val.y < water_level + FOLIAGE_MIN_HEIGHT_ABOVE_WATER:
								continue
							if _slope_from_normal(surface.normal) > FOLIAGE_MAX_SLOPE:
								continue
							pos = pos_val
						tile_occupied_xz.append(Vector2(local_x, local_z))
						var scene_name: String = _QUATERNIUS_CROP_SCENES[tile_rng.randi() % _QUATERNIUS_CROP_SCENES.size()]
						var crop_local: Vector3 = pos - billboard_origin
						var crop_obj = _instantiate_quaternius_decoration(scene_name, crop_local, tile_rng.randf_range(0.7, 1.3), tile_rng.randf() * TAU)
						if crop_obj:
							_tag_tile_object(crop_obj, Vector2i(x, y))
							container.add_child(crop_obj)
							_apply_visibility_range(crop_obj, SCATTER_VISIBILITY_DISTANCE)
							_track_farmland_crop(crop_obj)
							placed += 1

			if create_meshes:
				var num_scatter: int = maxi(1, int(round(tile_rng.randi_range(QUATERNIUS_RANDOM_PER_TILE_MIN, QUATERNIUS_RANDOM_PER_TILE_MAX) * density_scale * FOLIAGE_DENSITY_FACTOR)))
				for _k in range(num_scatter):
					var sc_sample: Vector2 = _sample_tile_xz_avoiding_overlap(tile_occupied_xz, tile_size, fol_margin, FOLIAGE_MIN_PLACEMENT_SEPARATION_M, FOLIAGE_PLACEMENT_MAX_ATTEMPTS, tile_rng)
					if is_inf(sc_sample.x):
						continue
					var local_x: float = sc_sample.x
					var local_z: float = sc_sample.y
					var world_x: float = x * tile_size + local_x
					var world_z: float = y * tile_size + local_z
					if is_cleared(world_x, world_z):
						continue
					var surface: Dictionary = _get_terrain_surface_via_renderer(terrain_renderer, world_x, world_z)
					var pos: Vector3
					if surface.is_empty():
						var height: float = _get_height_via_renderer(terrain_renderer, world_x, world_z, grid_size, tile_size)
						if height < water_level + FOLIAGE_MIN_HEIGHT_ABOVE_WATER:
							continue
						pos = Vector3(world_x, height, world_z)
					else:
						var pos_val: Vector3 = surface.position
						if pos_val.y < water_level + FOLIAGE_MIN_HEIGHT_ABOVE_WATER:
							continue
						if _slope_from_normal(surface.normal) > FOLIAGE_MAX_SLOPE:
							continue
						pos = pos_val
					tile_occupied_xz.append(Vector2(local_x, local_z))
					var scatter_scenes: Array = _QUATERNIUS_FOREST_SCATTER_SCENES if terrain_type in [Tiles.SoftWoodForest.Id, Tiles.HardWoodForest.Id] else _QUATERNIUS_OTHER_SCENES
					var scene_name: String = scatter_scenes[tile_rng.randi() % scatter_scenes.size()]
					var scatter_local: Vector3 = pos - billboard_origin
					var scatter_obj = _instantiate_quaternius_decoration(scene_name, scatter_local, tile_rng.randf_range(0.7, 1.3), tile_rng.randf() * TAU)
					if scatter_obj:
						_tag_tile_object(scatter_obj, Vector2i(x, y))
						container.add_child(scatter_obj)
						_apply_visibility_range(scatter_obj, SCATTER_VISIBILITY_DISTANCE)
						placed += 1

	if deciduous_data.size() > 0 or coniferous_data.size() > 0:
		var far_dist: float = _billboard_far_distance(grid_size, tile_size)
		var bb_origin: Vector3 = billboard_origin_for_instances if billboard_target else billboard_origin
		var billboard_nodes: Array = _create_distant_billboard_multimeshes(deciduous_data, coniferous_data, bb_origin, far_dist)
		var target: Node3D = billboard_target if billboard_target else container
		for bb in billboard_nodes:
			target.add_child(bb)
		if billboard_nodes.size() > 0:
			var total_bb_instances: int = 0
			for bb in billboard_nodes:
				if bb is MultiMeshInstance3D:
					total_bb_instances += (bb as MultiMeshInstance3D).multimesh.instance_count
			print("  Billboards: %d MMI nodes, %d instances (%d+%d trees), vis_end=%.0fm, origin=(%.0f,%.0f,%.0f)" % [
				billboard_nodes.size(), total_bb_instances,
				deciduous_data.size(), coniferous_data.size(), far_dist,
				bb_origin.x, bb_origin.y, bb_origin.z])
			if billboard_nodes.size() > 0 and billboard_nodes[0] is MultiMeshInstance3D:
				var first_mmi: MultiMeshInstance3D = billboard_nodes[0] as MultiMeshInstance3D
				print("    First MMI custom_aabb: %s" % str(first_mmi.custom_aabb))

	return placed


## True if tile (tx, ty) has any adjacent (4-neighbor) water tile (Coast or DeepSea).
## Keep the capsule from `a` to `b` (world XZ) with radius `radius` free of foliage: removes what stands
## there now and skips it whenever foliage is placed later.
## Adding a zone that is already there does nothing; only foliage near the new zone is checked, so the
## cost does not grow with the number of zones (people are re-placed often, see #91).
func add_clear_zone(a: Vector2, b: Vector2, radius: float, foliage_root: Node3D) -> void:
	var key := Vector4(a.x, a.y, b.x, b.y)
	if _clear_zone_keys.get(key, -1.0) >= radius:
		return
	_clear_zone_keys[key] = radius
	var zone := {"a": a, "b": b, "r": radius}
	_clear_zones.append(zone)
	if not foliage_root:
		return
	var chunk_reach := -1.0
	if _world_grid:
		chunk_reach = CHUNK_SIZE * _world_grid.TILE_SIZE * 0.5 * sqrt(2.0) + radius
	# Foliage objects are direct children of the root or of its chunk containers
	for child in foliage_root.get_children():
		var n := child as Node3D
		if not n:
			continue
		if n.name.begins_with("Chunk_"):
			if chunk_reach > 0.0 and _zone_distance(zone, Vector2(n.position.x, n.position.z)) > chunk_reach:
				continue
			for obj in n.get_children():
				_free_if_in_zone(obj as Node3D, zone)
		else:
			_free_if_in_zone(n, zone)


## Remove terrain foliage from a founded 3×3 yard (tagged meshes and billboard instances).
## Does not touch WorkArea trees under Farmstead_* — those live outside the foliage root.
func clear_settlement_yard(center: Vector2i, world_grid: WorldGrid, foliage_root: Node3D) -> void:
	if foliage_root == null or world_grid == null or center.x < 0:
		return
	var tile_size: float = world_grid.TILE_SIZE
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var p := Vector2i(center.x + dx, center.y + dy)
			var cx := (float(p.x) + 0.5) * tile_size
			var cz := (float(p.y) + 0.5) * tile_size
			# Slightly past the tile edge so objects on the boundary leave with the yard.
			add_clear_zone(Vector2(cx, cz), Vector2(cx, cz), tile_size * 0.55, foliage_root)
	_free_tagged_in_settlement(foliage_root, center)
	var min_x := float(center.x - 1) * tile_size
	var max_x := float(center.x + 2) * tile_size
	var min_z := float(center.y - 1) * tile_size
	var max_z := float(center.y + 2) * tile_size
	_cull_multimeshes_in_rect(foliage_root, min_x, max_x, min_z, max_z)


func _free_tagged_in_settlement(root: Node, center: Vector2i) -> void:
	for child in root.get_children():
		if child is Node3D and child.has_meta("foliage_tile"):
			var tile: Vector2i = child.get_meta("foliage_tile")
			if absi(tile.x - center.x) <= 1 and absi(tile.y - center.y) <= 1:
				for mi in _find_mesh_instances(child):
					farmland_crops.erase(mi)
				child.queue_free()
		elif child is Node3D and not child is MultiMeshInstance3D:
			_free_tagged_in_settlement(child, center)


func _cull_multimeshes_in_rect(root: Node, min_x: float, max_x: float, min_z: float, max_z: float) -> void:
	for child in root.get_children():
		if child is MultiMeshInstance3D:
			_filter_multimesh_rect(child as MultiMeshInstance3D, min_x, max_x, min_z, max_z)
		elif child is Node3D and str(child.name).begins_with("Chunk_"):
			_cull_multimeshes_in_rect(child, min_x, max_x, min_z, max_z)


func _filter_multimesh_rect(mmi: MultiMeshInstance3D, min_x: float, max_x: float, min_z: float, max_z: float) -> void:
	var mm := mmi.multimesh
	if mm == null or mm.instance_count <= 0:
		return
	var kept: Array[Transform3D] = []
	var to_world := mmi.global_transform
	for i in mm.instance_count:
		var local := mm.get_instance_transform(i)
		var world: Vector3 = to_world * local.origin
		if world.x >= min_x and world.x < max_x and world.z >= min_z and world.z < max_z:
			continue
		kept.append(local)
	if kept.size() == mm.instance_count:
		return
	if kept.is_empty():
		mmi.queue_free()
		return
	mm.instance_count = kept.size()
	var aabb_min := Vector3(INF, INF, INF)
	var aabb_max := Vector3(-INF, -INF, -INF)
	for i in kept.size():
		mm.set_instance_transform(i, kept[i])
		var p: Vector3 = kept[i].origin
		aabb_min.x = minf(aabb_min.x, p.x)
		aabb_min.y = minf(aabb_min.y, p.y)
		aabb_min.z = minf(aabb_min.z, p.z)
		aabb_max.x = maxf(aabb_max.x, p.x)
		aabb_max.y = maxf(aabb_max.y, p.y)
		aabb_max.z = maxf(aabb_max.z, p.z)
	var bb_pad := Vector3(2.0, 4.0, 2.0)
	mmi.custom_aabb = AABB(aabb_min - bb_pad, (aabb_max - aabb_min) + bb_pad * 2.0)


func is_cleared(world_x: float, world_z: float) -> bool:
	var p := Vector2(world_x, world_z)
	for z in _clear_zones:
		if _zone_distance(z, p) < z.r:
			return true
	return false


static func _zone_distance(z: Dictionary, p: Vector2) -> float:
	var a: Vector2 = z.a
	var ab: Vector2 = z.b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _free_if_in_zone(n: Node3D, zone: Dictionary) -> void:
	if n and n.is_inside_tree() and not n is MultiMeshInstance3D \
			and _zone_distance(zone, Vector2(n.global_position.x, n.global_position.z)) < zone.r:
		for mi in _find_mesh_instances(n):
			farmland_crops.erase(mi)
		n.queue_free()


func _has_adjacent_water(world_grid: WorldGrid, tx: int, ty: int) -> bool:
	var grid_size: int = world_grid.grid_size
	for d in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]:
		var n := Vector2i(tx + d.x, ty + d.y)
		if n.x >= 0 and n.x < grid_size and n.y >= 0 and n.y < grid_size:
			var t: String = world_grid.get_terrain_at(n)
			if t in [Tiles.DeepSea.Id, Tiles.Coast.Id]:
				return true
	return false


func _get_terrain_surface_via_renderer(terrain_renderer: Node, world_x: float, world_z: float) -> Dictionary:
	if terrain_renderer.has_method("get_terrain_surface_at"):
		return terrain_renderer.get_terrain_surface_at(world_x, world_z)
	return {}


func _get_height_via_renderer(terrain_renderer: Node, world_x: float, world_z: float, grid_size: int, tile_size: float) -> float:
	if terrain_renderer.has_method("get_terrain_surface_height_at"):
		return terrain_renderer.get_terrain_surface_height_at(world_x, world_z)
	return 0.0


func _slope_from_normal(normal: Vector3) -> float:
	return 1.0 - abs(normal.normalized().dot(Vector3.UP))


## Pick a random (local_x, local_z) inside one tile, at least min_sep meters from existing samples.
## Does not modify occupied — caller appends after terrain height/slope checks succeed.
## On failure returns (INF, INF).
func _sample_tile_xz_avoiding_overlap(occupied: Array[Vector2], tile_size: float, margin: float, min_sep: float, max_attempts: int, rng: RandomNumberGenerator) -> Vector2:
	margin = clampf(margin, 0.0, tile_size * 0.49)
	for _a in range(max_attempts):
		var p := Vector2(rng.randf_range(margin, tile_size - margin), rng.randf_range(margin, tile_size - margin))
		var ok := true
		for q in occupied:
			if p.distance_to(q) < min_sep:
				ok = false
				break
		if ok:
			return p
	return Vector2(INF, INF)


func _track_farmland_crop(node: Node3D) -> void:
	for mesh_inst in _find_mesh_instances(node):
		if mesh_inst.mesh and mesh_inst.mesh.get_surface_count() > 0:
			var mat = mesh_inst.mesh.surface_get_material(0)
			if mat is StandardMaterial3D:
				mesh_inst.material_override = mat.duplicate()
		farmland_crops.append(mesh_inst)


## Quaternius FBX leaf materials are named Green / DarkGreen (see string scan on .fbx). Wood stays on trunk.
func _is_quaternius_named_leaf_material(mat: Material) -> bool:
	if not mat is StandardMaterial3D:
		return false
	var n: String = (mat as StandardMaterial3D).resource_name.to_lower()
	return n.contains("green")


## Detect foliage material: green-dominant colors only.
## Bark/trunk (brown/dark/gray/white like birch) is excluded.
## Threshold: green must dominate by >0.05 and be > 0.22 to catch foliage, exclude white/light materials.
func _is_foliage_material(mat: Material) -> bool:
	if not mat is StandardMaterial3D:
		return false
	var c: Color = (mat as StandardMaterial3D).albedo_color
	var green_dominance: float = c.g - max(c.r, c.b)
	return green_dominance > 0.05 and c.g > 0.22


func _find_mesh_instances(node: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	if node is MeshInstance3D:
		out.append(node as MeshInstance3D)
	for child in node.get_children():
		out.append_array(_find_mesh_instances(child))
	return out


func _get_current_season() -> int:
	return GameState.season


func _get_current_phase() -> int:
	return GameState.get_phase()


func _willow_leaf_hidden_for_phase(phase: int) -> float:
	return 1.0 if SeasonPhase.phase_to_season(clampi(phase, 0, 7)) == 0 else 0.0


func _create_willow_leaf_shader_material(src: StandardMaterial3D, phase: int, foliage_palette_index: int) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = _WILLOW_FOLIAGE_SHADER
	var tint: Color = QuaterniusSeasonColors.get_foliage_color_for_phase(phase, foliage_palette_index, true)
	sm.set_shader_parameter("albedo_tint", tint)
	var tex: Texture2D = src.albedo_texture
	if tex:
		sm.set_shader_parameter("albedo_tex", tex)
		sm.set_shader_parameter("use_texture", true)
	else:
		sm.set_shader_parameter("use_texture", false)
	sm.set_shader_parameter("willow_foliage_hidden", _willow_leaf_hidden_for_phase(phase))
	return sm


## Sync Willow leaf shader (winter = no draw) and tint. phase 0-7.
func apply_willow_leaf_season(phase: int) -> void:
	phase = clampi(phase, 0, 7)
	var hidden: float = _willow_leaf_hidden_for_phase(phase)
	for entry in willow_leaf_season_materials:
		var sm: ShaderMaterial = entry.get("mat") as ShaderMaterial
		var idx: int = int(entry.get("idx", 0))
		if not is_instance_valid(sm):
			continue
		sm.set_shader_parameter("willow_foliage_hidden", hidden)
		sm.set_shader_parameter("albedo_tint", QuaterniusSeasonColors.get_foliage_color_for_phase(phase, idx, true))


func _apply_willow_leaf_surface(mesh_instance: MeshInstance3D, surface_idx: int, src: StandardMaterial3D, phase: int, foliage_palette_index: int) -> ShaderMaterial:
	var sm := _create_willow_leaf_shader_material(src, phase, foliage_palette_index)
	mesh_instance.set_surface_override_material(surface_idx, sm)
	willow_leaf_season_materials.append({"mat": sm, "idx": foliage_palette_index})
	return sm


func _apply_foliage_season_to_instance(instance: Node, is_deciduous: bool, materials_out: Array, tree_scene_basename: String = "") -> void:
	var phase: int = _get_current_phase()
	var is_willow: bool = is_deciduous and tree_scene_basename.matchn("*Willow*")
	for mesh_instance in _find_mesh_instances(instance):
		var mesh = mesh_instance.mesh
		if not mesh:
			continue
		# Check material_override first (some FBX imports place materials here)
		if mesh_instance.material_override:
			var om: Material = mesh_instance.material_override
			if is_willow and om is StandardMaterial3D:
				var std_om: StandardMaterial3D = om as StandardMaterial3D
				if _is_quaternius_named_leaf_material(std_om) or _is_foliage_material(std_om):
					var foliage_idx_o: int = materials_out.size()
					var sm_o := _create_willow_leaf_shader_material(std_om.duplicate() as StandardMaterial3D, phase, foliage_idx_o)
					mesh_instance.material_override = sm_o
					willow_leaf_season_materials.append({"mat": sm_o, "idx": foliage_idx_o})
					continue
			if _is_foliage_material(om):
				var mat = om.duplicate() as StandardMaterial3D
				mat.albedo_color = QuaterniusSeasonColors.get_foliage_color_for_phase(phase, materials_out.size(), is_deciduous)
				mesh_instance.material_override = mat
				materials_out.append(mat)
			continue
		for surface_idx in range(mesh.get_surface_count()):
			var active_mat: Material = mesh_instance.get_surface_override_material(surface_idx)
			if not active_mat:
				active_mat = mesh.surface_get_material(surface_idx)
			if not active_mat:
				continue
			if is_willow and active_mat is StandardMaterial3D:
				var std_am: StandardMaterial3D = active_mat as StandardMaterial3D
				if _is_quaternius_named_leaf_material(std_am) or _is_foliage_material(std_am):
					var foliage_idx: int = materials_out.size()
					_apply_willow_leaf_surface(mesh_instance, surface_idx, std_am.duplicate() as StandardMaterial3D, phase, foliage_idx)
					continue
			if not _is_foliage_material(active_mat):
				continue
			var mat2 = active_mat.duplicate() as StandardMaterial3D
			mat2.albedo_color = QuaterniusSeasonColors.get_foliage_color_for_phase(phase, materials_out.size(), is_deciduous)
			mesh_instance.set_surface_override_material(surface_idx, mat2)
			materials_out.append(mat2)


func _get_cached_scene(path: String) -> PackedScene:
	if not _scene_cache.has(path):
		_scene_cache[path] = load(path) as PackedScene
	return _scene_cache[path] as PackedScene


## Map-relative billboard far distance (m). Must cover camera high above center (e.g. 10km up).
func _billboard_far_distance(grid_size: int, tile_size: float) -> float:
	var map_side: float = grid_size * tile_size
	var map_diagonal: float = sqrt(2.0) * map_side
	return max(BILLBOARD_FAR_DISTANCE_FALLBACK, map_diagonal * 2.5)


## Cell key for a world XZ position (#193). Exposed for tests.
static func billboard_cell_key(world_x: float, world_z: float, cell_size: float = BILLBOARD_CELL_SIZE_M) -> Vector2i:
	return Vector2i(int(floor(world_x / cell_size)), int(floor(world_z / cell_size)))


## World-space centre of a billboard cell.
static func billboard_cell_center(cell: Vector2i, cell_size: float = BILLBOARD_CELL_SIZE_M) -> Vector3:
	return Vector3((float(cell.x) + 0.5) * cell_size, 0.0, (float(cell.y) + 0.5) * cell_size)


## Billboard multimeshes: one MultiMeshInstance3D per (spatial cell, tree variant).
## Each MMI sits at its cell centre so visibility_range tracks nearby trees, not the whole map (#193).
## origin: parent/container offset for local coords. far_distance: visibility end (m).
func _create_distant_billboard_multimeshes(deciduous_data: Array, coniferous_data: Array, origin: Vector3, far_distance: float) -> Array[Node3D]:
	var result: Array[Node3D] = []
	var billboard_mesh: Mesh = QuaterniusBillboard.create_mesh()
	var phase: int = _get_current_phase()
	var all_data: Array = deciduous_data.duplicate()
	all_data.append_array(coniferous_data)
	# Bucket by cell + variant so LOD distance is local to the trees in the batch.
	var by_bucket: Dictionary = {}
	for d in all_data:
		var variant: String = d.get("scene_name", "").get_basename()
		if variant.is_empty():
			continue
		var pos: Vector3 = d.pos
		var cell := billboard_cell_key(pos.x, pos.z)
		var key := "%d:%d:%s" % [cell.x, cell.y, variant]
		if not by_bucket.has(key):
			by_bucket[key] = {"cell": cell, "variant": variant, "trees": []}
		(by_bucket[key]["trees"] as Array).append(d)
	for key in by_bucket:
		var bucket: Dictionary = by_bucket[key]
		var data_arr: Array = bucket["trees"]
		if data_arr.is_empty():
			continue
		var variant: String = bucket["variant"]
		var cell: Vector2i = bucket["cell"]
		var cell_center := billboard_cell_center(cell)
		var is_deciduous: bool = QuaterniusBillboard.is_deciduous_tree(variant + ".fbx")
		var mat: ShaderMaterial = QuaterniusBillboard.create_material_for_billboard(variant, phase, is_deciduous)
		var mmi := MultiMeshInstance3D.new()
		# Place the node at the cell centre (parent-local) so visibility_range uses that point.
		mmi.position = cell_center - origin
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = billboard_mesh
		mm.instance_count = data_arr.size()
		var aabb_min := Vector3(INF, INF, INF)
		var aabb_max := Vector3(-INF, -INF, -INF)
		for i in data_arr.size():
			var d: Dictionary = data_arr[i]
			var local_pos: Vector3 = d.pos - cell_center
			var size_scale: float = d.get("scale", 1.0)
			var scale_val: float = QuaterniusBillboard.BILLBOARD_SCALE * size_scale
			var ry: float = d.get("rotation_y", 0.0)
			var ground_y: float = QuaterniusBillboard.get_ground_offset(scale_val)
			var instance_pos := local_pos + Vector3(0.0, ground_y, 0.0)
			var t := Transform3D().scaled(Vector3(scale_val, scale_val, scale_val))
			t = t.rotated(Vector3.UP, ry)
			t.origin = instance_pos
			mm.set_instance_transform(i, t)
			aabb_min.x = minf(aabb_min.x, instance_pos.x)
			aabb_min.y = minf(aabb_min.y, instance_pos.y)
			aabb_min.z = minf(aabb_min.z, instance_pos.z)
			aabb_max.x = maxf(aabb_max.x, instance_pos.x)
			aabb_max.y = maxf(aabb_max.y, instance_pos.y)
			aabb_max.z = maxf(aabb_max.z, instance_pos.z)
		mmi.multimesh = mm
		mmi.material_override = mat
		var bb_pad := Vector3(QuaterniusBillboard.BILLBOARD_SIZE.x, QuaterniusBillboard.BILLBOARD_SIZE.y, QuaterniusBillboard.BILLBOARD_SIZE.x)
		mmi.custom_aabb = AABB(aabb_min - bb_pad, (aabb_max - aabb_min) + bb_pad * 2.0)
		_apply_billboard_fog(mat)
		billboard_foliage_materials.append(mat)
		billboard_foliage_variants.append(variant)
		mmi.visibility_range_begin = BILLBOARD_LOD_BEGIN
		mmi.visibility_range_begin_margin = TREE_LOD_FADE_M
		mmi.visibility_range_end = far_distance
		mmi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		result.append(mmi)
	return result


func _apply_visibility_range(node: Node3D, distance: float, use_distance_fade: bool = false) -> void:
	if node is GeometryInstance3D:
		var gi: GeometryInstance3D = node as GeometryInstance3D
		gi.visibility_range_end = distance
		if use_distance_fade:
			gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			gi.visibility_range_end_margin = TREE_LOD_FADE_M
	for child in node.find_children("*", "GeometryInstance3D"):
		var gic: GeometryInstance3D = child as GeometryInstance3D
		gic.visibility_range_end = distance
		if use_distance_fade:
			gic.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
			gic.visibility_range_end_margin = TREE_LOD_FADE_M


func _instantiate_quaternius_decoration(scene_name: String, pos: Vector3, size_scale: float, rotation_y: float = 0.0) -> Node3D:
	var path = QUATERNIUS_FBX_BASE.path_join(scene_name)
	var scene = _get_cached_scene(path)
	if not scene:
		return null
	var instance = scene.instantiate()
	instance.position = pos
	instance.rotation.y = rotation_y
	var total_scale: float = size_scale * QuaterniusScale.ASSET_SCALE
	instance.scale = Vector3(total_scale, total_scale, total_scale)
	QuaterniusNaturalColors.apply(instance, true)
	return instance


func _create_quaternius_tree(scene_name: String, pos: Vector3, size_scale: float, rotation_y: float, is_deciduous: bool) -> Node3D:
	var path = QUATERNIUS_FBX_BASE.path_join(scene_name)
	var scene = _get_cached_scene(path)
	if not scene:
		push_warning("TerrainDetails: Could not load tree: %s" % path)
		return null
	var instance = scene.instantiate()
	instance.position = pos
	instance.rotation.y = rotation_y
	var total_scale: float = size_scale * QuaterniusScale.ASSET_SCALE
	instance.scale = Vector3(total_scale, total_scale, total_scale)
	var materials_out: Array = coniferous_foliage_materials if not is_deciduous else deciduous_foliage_materials
	QuaterniusNaturalColors.apply(instance, false)
	_apply_foliage_season_to_instance(instance, is_deciduous, materials_out, scene_name.get_basename())
	return instance


func _create_placeholder_foliage(foliage_type: String, pos: Vector3, size_scale: float, scene_name_override: String, rng: RandomNumberGenerator, rotation_y: float) -> Node3D:
	match foliage_type:
		"oak_tree", "ash_tree", "birch_tree":
			var scene_name: String = scene_name_override if scene_name_override else _QUATERNIUS_DECIDUOUS_SCENES[rng.randi() % _QUATERNIUS_DECIDUOUS_SCENES.size()]
			return _create_quaternius_tree(scene_name, pos, size_scale, rotation_y, true)

		"pine_tree", "spruce_tree":
			var scene_name: String = scene_name_override if scene_name_override else _QUATERNIUS_CONIFEROUS_SCENES[rng.randi() % _QUATERNIUS_CONIFEROUS_SCENES.size()]
			return _create_quaternius_tree(scene_name, pos, size_scale, rotation_y, false)

		"rocks", "boulders":
			var scene_name = _QUATERNIUS_ROCK_SCENES[rng.randi() % _QUATERNIUS_ROCK_SCENES.size()]
			return _instantiate_quaternius_decoration(scene_name, pos, size_scale, rotation_y)

		"grass_tufts":
			var scene_name = _QUATERNIUS_GRASS_SCENES[rng.randi() % _QUATERNIUS_GRASS_SCENES.size()]
			return _instantiate_quaternius_decoration(scene_name, pos, size_scale, rotation_y)
		"flowers":
			return _instantiate_quaternius_decoration(_QUATERNIUS_FLOWERS_SCENE, pos, size_scale, rotation_y)
		"reeds", "undergrowth":
			var scene_name: String = _QUATERNIUS_GRASS_SCENES[rng.randi() % _QUATERNIUS_GRASS_SCENES.size()] if rng.randi() % 2 == 0 else _QUATERNIUS_PLANT_SCENES[rng.randi() % _QUATERNIUS_PLANT_SCENES.size()]
			return _instantiate_quaternius_decoration(scene_name, pos, size_scale, rotation_y)

		"dead_tree", "stumps":
			var scene_name = _QUATERNIUS_DEAD_TREE_STUMP_SCENES[rng.randi() % _QUATERNIUS_DEAD_TREE_STUMP_SCENES.size()]
			return _instantiate_quaternius_decoration(scene_name, pos, size_scale, rotation_y)

		_:
			return null


## Update billboard materials for phase 0-7. Call from TerrainRenderer.apply_season.
func apply_billboard_season(phase: int) -> void:
	for i in range(billboard_foliage_materials.size()):
		_apply_billboard_single(i, phase)


## Update one billboard material at index. phase 0-7: texture uses offset phase (leads mesh color), fallback lerps.
func _apply_billboard_single(index: int, phase: int) -> void:
	if index < 0 or index >= billboard_foliage_materials.size():
		return
	var mat: ShaderMaterial = billboard_foliage_materials[index]
	if not is_instance_valid(mat):
		return
	phase = clampi(phase, 0, 7)
	var variant: String = billboard_foliage_variants[index] if index < billboard_foliage_variants.size() else ""
	var is_deciduous: bool = QuaterniusBillboard.is_deciduous_tree(variant + ".fbx")
	var texture_season: int = SeasonPhase.phase_to_billboard_season(phase)
	var tex: Texture2D = QuaterniusBillboard.get_texture(variant, texture_season)
	if tex:
		mat.set_shader_parameter("tree_texture", tex)
		mat.set_shader_parameter("use_texture", true)
	else:
		mat.set_shader_parameter("use_texture", false)
		mat.set_shader_parameter("fallback_color", QuaterniusSeasonColors.get_foliage_color_for_phase(phase, 0, is_deciduous))


## Spread billboard texture/color updates over duration seconds to avoid performance spike.
func apply_billboard_season_gradual(phase: int, duration: float = 2.5) -> void:
	var total := billboard_foliage_materials.size()
	if total == 0:
		return
	_billboard_gradual_phase = phase
	_billboard_gradual_index = 0
	_billboard_gradual_batch_size = maxi(1, (total + BILLBOARD_UPDATE_BATCHES - 1) / BILLBOARD_UPDATE_BATCHES)
	_billboard_gradual_interval = duration / float(BILLBOARD_UPDATE_BATCHES)
	_on_billboard_gradual_timer()


func _on_billboard_gradual_timer() -> void:
	if not is_inside_tree():
		return
	for _j in range(_billboard_gradual_batch_size):
		if _billboard_gradual_index >= billboard_foliage_materials.size():
			break
		_apply_billboard_single(_billboard_gradual_index, _billboard_gradual_phase)
		_billboard_gradual_index += 1
	if _billboard_gradual_index < billboard_foliage_materials.size():
		get_tree().create_timer(_billboard_gradual_interval).timeout.connect(_on_billboard_gradual_timer, CONNECT_ONE_SHOT)
	else:
		for i in range(_billboard_gradual_index, billboard_foliage_materials.size()):
			_apply_billboard_single(i, _billboard_gradual_phase)


## Debug info for test scene overlay.
func get_debug_info() -> Dictionary:
	var info: Dictionary = {
		"chunk_mode": _chunk_mode,
		"chunks_loaded": _chunks.size(),
		"billboard_mmi_count": 0,
		"billboard_instance_count": 0,
		"billboard_materials": billboard_foliage_materials.size(),
		"billboard_lod_begin": BILLBOARD_LOD_BEGIN,
		"mesh_lod_end": BILLBOARD_START_DISTANCE,
		"tree_billboard_overlap_m": BILLBOARD_START_DISTANCE - BILLBOARD_LOD_BEGIN,
		"tree_lod_fade_m": TREE_LOD_FADE_M,
		"tree_lod_fade": "VISIBILITY_RANGE_FADE_SELF",
	}
	for chunk_key in _chunks:
		var chunk_node: Node3D = _chunks[chunk_key] as Node3D
		if not is_instance_valid(chunk_node):
			continue
		for child in chunk_node.get_children():
			if child is MultiMeshInstance3D:
				info.billboard_mmi_count += 1
				info.billboard_instance_count += (child as MultiMeshInstance3D).multimesh.instance_count
	return info


## Deciduous colors for phase 0-7 (tidlig/sen per årstid).
func get_deciduous_colors_for_phase(phase: int) -> Array[Color]:
	return QuaterniusSeasonColors.get_deciduous_colors_for_phase(phase, deciduous_foliage_materials.size())


## Coniferous colors for phase 0-7.
func get_coniferous_colors_for_phase(phase: int) -> Array[Color]:
	return QuaterniusSeasonColors.get_coniferous_colors_for_phase(phase, coniferous_foliage_materials.size())


## Farmland crop colors indexed by season (see SeasonPalette).
const FARMLAND_CROP_SEASON_COLORS: Array[Color] = [
	Color(0.85, 0.87, 0.90),  # winter: snø
	Color(0.38, 0.32, 0.24),  # spring: jord/mørkebrun
	Color(0.26, 0.40, 0.20),  # summer: spirende korn (grønn)
	Color(0.62, 0.54, 0.24),  # autumn: gulnet korn
]


## Farmland crop color for phase 0-7 (lerp between seasons).
func get_farmland_crop_season_color_for_phase(phase: int) -> Color:
	return SeasonPalette.color_for_phase(FARMLAND_CROP_SEASON_COLORS, phase)


## Full meshes belong to a tile; distant instances derive tile from their fixed world origin.
func _tag_tile_object(node: Node3D, tile: Vector2i) -> void:
	node.set_meta("foliage_tile", tile)
	node.visible = _fog_knowledge == null or _fog_knowledge.is_discovered(tile)

func set_exploration_fog(knowledge: ExplorationKnowledge, texture: Texture2D, extent: float, root: Node3D) -> void:
	var discovered_count: int = knowledge.discovered_count() if knowledge else -1
	var visibility_changed: bool = _fog_knowledge != knowledge or _fog_discovered_count != discovered_count
	var material_changed: bool = _fog_knowledge != knowledge or _fog_texture != texture or _fog_extent != extent
	_fog_discovered_count = discovered_count
	_fog_knowledge = knowledge
	_fog_texture = texture
	_fog_extent = extent
	if material_changed:
		for mat in billboard_foliage_materials:
			if is_instance_valid(mat):
				_apply_billboard_fog(mat)
	# Discovery only grows during play. New chunks apply the current knowledge when tagged.
	# Observer refreshes and current-visibility-only changes need no near-mesh traversal.
	if root and visibility_changed:
		_update_tile_objects(root)

func _update_tile_objects(root: Node) -> void:
	for child in root.get_children():
		if child is Node3D and child.has_meta("foliage_tile"):
			var tile: Vector2i = child.get_meta("foliage_tile")
			child.visible = _fog_knowledge == null or _fog_knowledge.is_discovered(tile)
		elif child is Node3D and not child is MultiMeshInstance3D:
			_update_tile_objects(child)

func _apply_billboard_fog(mat: ShaderMaterial) -> void:
	mat.set_shader_parameter("exploration_enabled", _fog_knowledge != null)
	if _fog_knowledge != null and _fog_texture != null:
		mat.set_shader_parameter("exploration_map", _fog_texture)
		mat.set_shader_parameter("exploration_extent", _fog_extent)
