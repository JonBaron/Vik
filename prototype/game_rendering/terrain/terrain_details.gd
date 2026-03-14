class_name TerrainDetails
extends Node
## Quaternius Ultimate Nature Pack: trees, scatter (rocks, grass, crops) and foliage placement.
## Used by TerrainRenderer; holds foliage material lists for season updates.
##
## Units: All distances and sizes in meters. World grid: TILE_SIZE m per tile, grid_size×grid_size tiles.
## Map size = grid_size * TILE_SIZE (e.g. 56×32 = 1792 m).
## Quaternius FBX: scaled by ASSET_SCALE (6.0) to match world. Billboards: BILLBOARD_SIZE (9.6×18 m) in world units.

const QuaterniusBillboard = preload("res://game_rendering/terrain/quaternius_billboard.gd")
const QuaterniusScale = preload("res://game_rendering/terrain/quaternius_scale.gd")
const QuaterniusSeasonColors = preload("res://game_rendering/terrain/quaternius_season_colors.gd")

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
const QUATERNIUS_RANDOM_PER_TILE_MAX: int = 5  # +20% vs 4 (more scatter per tile)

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
const FOLIAGE_MIN_HEIGHT_ABOVE_WATER: float = 2.0  # Do not place foliage where terrain surface is below this above water (was 1.0; trees on water)
const FOLIAGE_COAST_MARGIN: float = 0.35  # Tiles adjacent to water: use 35% margin to avoid placing at edge (blend zone)
const FOLIAGE_MAX_SLOPE: float = 0.55  # Max slope for placing FBX/foliage (0=flat, 1=vertical)
const FOLIAGE_DENSITY_FACTOR: float = 0.3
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
## Use MultiMeshInstance3D for trees (batch rendering). Disabled: mesh extraction breaks Quaternius FBX.
const USE_MULTIMESH_TREES: bool = false
## Add billboard impostor for distant trees (saves GPU when camera is far).
const USE_BILLBOARD_IMPOSTOR: bool = true
## Simple green billboards beyond full-tree range. Works with individual tree instances.
const USE_DISTANT_BILLBOARDS: bool = true
## Full mesh ends, billboard begins. Lower = less draw distance.
const BILLBOARD_START_DISTANCE: float = 1000.0
## Fallback when map size unknown. Normally computed from grid_size * tile_size (map diagonal * 1.5).
const BILLBOARD_FAR_DISTANCE_FALLBACK: float = 5000.0
## Distance band (m) for splitting billboards: each band gets its own node at centroid for gradual appearance.
const BILLBOARD_BAND_SIZE: float = 80.0  # ~2.5 tiles; avoids "wall" of billboards at boundary

# Scene cache: path -> PackedScene. Avoids loading same FBX for every instance.
var _scene_cache: Dictionary = {}

# Chunk-based lazy loading state
var _chunk_mode: bool = false
var _chunks: Dictionary = {}  # Vector2i (chunk coord) -> Node3D (container)
var _terrain_renderer: Node = null
var _world_grid: WorldGrid = null
var _foliage_container: Node3D = null
var _last_camera_chunk: Vector2i = Vector2i(-99999, -99999)
var _chunk_update_timer: float = 0.0

# Foliage material lists for season updates (filled during place_foliage)
var deciduous_foliage_materials: Array[StandardMaterial3D] = []
var coniferous_foliage_materials: Array[StandardMaterial3D] = []
var farmland_crops: Array[MeshInstance3D] = []
# Billboard texture materials: parallel to billboard_foliage_variants. Updated on season change.
var billboard_foliage_materials: Array[StandardMaterial3D] = []
var billboard_foliage_variants: Array[String] = []


## Clear material/crop lists and chunk state (call before regenerating foliage).
func clear_foliage_tracking() -> void:
	deciduous_foliage_materials.clear()
	coniferous_foliage_materials.clear()
	billboard_foliage_materials.clear()
	billboard_foliage_variants.clear()
	farmland_crops.clear()
	_chunk_mode = false
	set_process(false)
	_chunks.clear()
	_terrain_renderer = null
	_world_grid = null
	_foliage_container = null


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
		# Place initial chunks around human settlement or map center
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
		_update_chunk_full_mesh_visibility()
		if progress_callback.is_valid():
			progress_callback.call(1.0)
		print("TerrainDetails: Chunk mode - placed initial %d foliage objects around settlement" % placed)
	else:
		set_process(false)
		await _place_foliage(terrain_renderer, world_grid, foliage_container, progress_callback)


func _update_chunk_full_mesh_visibility() -> void:
	var cam = get_viewport().get_camera_3d()
	if not cam:
		return
	var cam_pos: Vector3 = cam.global_position
	for chunk_key in _chunks:
		var chunk_node: Node3D = _chunks[chunk_key] as Node3D
		if not is_instance_valid(chunk_node):
			continue
		var full_mesh: Node = chunk_node.get_node_or_null("FullMesh")
		if full_mesh:
			var dist: float = cam_pos.distance_to(chunk_node.global_position)
			full_mesh.visible = dist < BILLBOARD_START_DISTANCE


func _process(delta: float) -> void:
	if not _chunk_mode or not _terrain_renderer or not _world_grid or not _foliage_container:
		return
	var cam = get_viewport().get_camera_3d()
	if not cam:
		return
	_update_chunk_full_mesh_visibility()
	var cam_pos: Vector3 = cam.global_position
	var tile_size: float = _world_grid.TILE_SIZE
	var cam_chunk := Vector2i(int(cam_pos.x / tile_size) / CHUNK_SIZE, int(cam_pos.z / tile_size) / CHUNK_SIZE)
	_chunk_update_timer += delta
	if _chunk_update_timer < CHUNK_UPDATE_INTERVAL:
		return
	_chunk_update_timer = 0.0
	if cam_chunk == _last_camera_chunk:
		return
	_last_camera_chunk = cam_chunk
	# Unload chunks outside radius
	var to_remove: Array[Vector2i] = []
	for chunk_key in _chunks:
		var dx: int = abs(chunk_key.x - cam_chunk.x)
		var dy: int = abs(chunk_key.y - cam_chunk.y)
		if dx > CHUNK_LOAD_RADIUS or dy > CHUNK_LOAD_RADIUS:
			to_remove.append(chunk_key)
	for key in to_remove:
		var container: Node3D = _chunks[key] as Node3D
		_chunks.erase(key)
		if is_instance_valid(container):
			container.queue_free()
	# Load new chunks
	for cx in range(cam_chunk.x - CHUNK_LOAD_RADIUS, cam_chunk.x + CHUNK_LOAD_RADIUS + 1):
		for cy in range(cam_chunk.y - CHUNK_LOAD_RADIUS, cam_chunk.y + CHUNK_LOAD_RADIUS + 1):
			var key := Vector2i(cx, cy)
			if not _chunks.has(key):
				_place_foliage_for_chunk(_terrain_renderer, _world_grid, _foliage_container, cx, cy)


func _place_foliage_for_chunk(terrain_renderer: Node, world_grid: WorldGrid, foliage_container: Node3D, chunk_cx: int, chunk_cy: int) -> int:
	var key := Vector2i(chunk_cx, chunk_cy)
	if _chunks.has(key):
		return 0
	var tile_start_x := maxi(0, chunk_cx * CHUNK_SIZE)
	var tile_start_y := maxi(0, chunk_cy * CHUNK_SIZE)
	var tile_end_x := mini(tile_start_x + CHUNK_SIZE, world_grid.grid_size)
	var tile_end_y := mini(tile_start_y + CHUNK_SIZE, world_grid.grid_size)
	if tile_start_x >= tile_end_x or tile_start_y >= tile_end_y:
		return 0
	var tile_size: float = world_grid.TILE_SIZE
	var chunk_center := Vector3((tile_start_x + tile_end_x) / 2.0 * tile_size, 0.0, (tile_start_y + tile_end_y) / 2.0 * tile_size)
	var container := Node3D.new()
	container.name = "Chunk_%d_%d" % [chunk_cx, chunk_cy]
	container.position = chunk_center
	var placed: int = _place_foliage_in_tile_range_sync(terrain_renderer, world_grid, container, tile_start_x, tile_end_x, tile_start_y, tile_end_y, chunk_center)
	foliage_container.add_child(container)
	_chunks[key] = container
	return placed


func _place_foliage(terrain_renderer: Node, world_grid: WorldGrid, foliage_container: Node3D, progress_callback: Callable = Callable()) -> void:
	var placed: int = await _place_foliage_in_tile_range(terrain_renderer, world_grid, foliage_container, 0, world_grid.grid_size, 0, world_grid.grid_size, progress_callback)
	var forest_counts = {Tiles.SoftWoodForest.Id: 0, Tiles.HardWoodForest.Id: 0}
	for fx in range(world_grid.grid_size):
		for fy in range(world_grid.grid_size):
			var t = world_grid.get_terrain_at(Vector2i(fx, fy))
			if t in forest_counts:
				forest_counts[t] += 1
	print("TerrainDetails: Forest tiles - barskog: %d, eikeskog: %d" % [forest_counts[Tiles.SoftWoodForest.Id], forest_counts[Tiles.HardWoodForest.Id]])
	print("TerrainDetails: Placed %d foliage objects" % placed)


## Synchronous version for chunk loading (no await). Use from _process.
## billboard_origin: for chunk mode, chunk center. Full mesh in wrapper for chunk-based visibility (mutual exclusion with billboards).
func _place_foliage_in_tile_range_sync(terrain_renderer: Node, world_grid: WorldGrid, container: Node3D, tile_start_x: int, tile_end_x: int, tile_start_y: int, tile_end_y: int, billboard_origin: Vector3 = Vector3(0.0, 0.0, 0.0)) -> int:
	var water_level: float = 0.0
	if terrain_renderer.has_method("get_water_level"):
		water_level = terrain_renderer.get_water_level()
	var grid_size: int = world_grid.grid_size
	var tile_size: float = world_grid.TILE_SIZE
	var placed: int = 0
	var total_tiles: int = grid_size * grid_size
	var tiles_done: int = 0

	var full_mesh_container: Node3D = container
	if billboard_origin != Vector3.ZERO:
		full_mesh_container = Node3D.new()
		full_mesh_container.name = "FullMesh"
		container.add_child(full_mesh_container)

	var density_scale: float = 1.0
	if grid_size > DENSITY_SCALE_GRID_THRESHOLD:
		density_scale = float(DENSITY_SCALE_GRID_THRESHOLD) / float(grid_size)

	var deciduous_data: Array[Dictionary] = []
	var coniferous_data: Array[Dictionary] = []

	for x in range(tile_start_x, tile_end_x):
		for y in range(tile_start_y, tile_end_y):
			tiles_done += 1
			if world_grid.is_tile_in_settlement(Vector2i(x, y)):
				continue
			var terrain_type: String = world_grid.get_terrain_at(Vector2i(x, y))
			if terrain_type in [Tiles.DeepSea.Id, Tiles.Coast.Id]:
				continue
			var tile_type = Tiles.get_by_id(terrain_type)
			if not tile_type:
				continue
			var foliage_list = tile_type.Foliage
			var density = tile_type.FoliageDensity

			if not foliage_list.is_empty() and density > 0:
				var trees_per_tile: int = 0
				if terrain_type == Tiles.SoftWoodForest.Id:
					trees_per_tile = randi_range(8, 14)  # Fewer; birch adds variety
				elif terrain_type == Tiles.HardWoodForest.Id:
					trees_per_tile = randi_range(10, 20)
				elif terrain_type == Tiles.Meadow.Id:
					trees_per_tile = randi_range(1, 5)
				elif terrain_type == Tiles.Farmland.Id:
					trees_per_tile = randi_range(0, 2)
				elif terrain_type == Tiles.Bog.Id:
					trees_per_tile = randi_range(2, 5)
				elif terrain_type == Tiles.Rocks.Id:
					trees_per_tile = 0
				else:
					if randf() < density:
						trees_per_tile = randi_range(0, 4)

				trees_per_tile = max(0, int(round(trees_per_tile * density_scale * FOLIAGE_DENSITY_FACTOR)))
				trees_per_tile = maxi(1, trees_per_tile) if terrain_type in [Tiles.HardWoodForest.Id, Tiles.SoftWoodForest.Id] else trees_per_tile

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
								filtered_list = ["pine_tree", "spruce_tree", "birch_tree"]  # Mixed barskog
							Tiles.HardWoodForest.Id:
								filtered_list = ["oak_tree", "ash_tree"]
							_:
								filtered_list = ["pine_tree"]
				else:
					filtered_list = foliage_list

				var margin: float = tile_size * (FOLIAGE_COAST_MARGIN if _has_adjacent_water(world_grid, x, y) else 0.05)
				for _i in range(trees_per_tile):
					var foliage_type: String = filtered_list[randi() % filtered_list.size()]
					var local_x: float = randf_range(margin, tile_size - margin)
					var local_z: float = randf_range(margin, tile_size - margin)
					var world_x: float = x * tile_size + local_x
					var world_z: float = y * tile_size + local_z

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
					var size_scale: float = randf_range(0.7, 1.3)
					var is_deciduous: bool = foliage_type in ["oak_tree", "ash_tree", "birch_tree"]
					var scene_name: String = _QUATERNIUS_DECIDUOUS_SCENES[randi() % _QUATERNIUS_DECIDUOUS_SCENES.size()] if is_deciduous else _QUATERNIUS_CONIFEROUS_SCENES[randi() % _QUATERNIUS_CONIFEROUS_SCENES.size()]
					var data: Dictionary = {"pos": pos, "scale": size_scale, "rotation_y": randf() * TAU, "scene_name": scene_name}
					if is_deciduous:
						deciduous_data.append(data)
					else:
						coniferous_data.append(data)
					if USE_MULTIMESH_TREES:
						pass  # Data collected above
					else:
						var local_pos: Vector3 = pos - billboard_origin
						var foliage_obj = _create_placeholder_foliage(foliage_type, local_pos, size_scale, scene_name)
						if foliage_obj:
							full_mesh_container.add_child(foliage_obj)
							if full_mesh_container == container:
								_apply_visibility_range(foliage_obj)
							placed += 1

				if terrain_type == Tiles.Farmland.Id:
					var crops_count: int = maxi(1, int(round(randi_range(2, 5) * density_scale * FOLIAGE_DENSITY_FACTOR)))
					var crop_margin: float = tile_size * (FOLIAGE_COAST_MARGIN if _has_adjacent_water(world_grid, x, y) else 0.05)
					for _c in range(crops_count):
						var local_x: float = randf_range(crop_margin, tile_size - crop_margin)
						var local_z: float = randf_range(crop_margin, tile_size - crop_margin)
						var world_x: float = x * tile_size + local_x
						var world_z: float = y * tile_size + local_z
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
						var scene_name: String = _QUATERNIUS_CROP_SCENES[randi() % _QUATERNIUS_CROP_SCENES.size()]
						var crop_local: Vector3 = pos - billboard_origin
						var crop_obj = _instantiate_quaternius_decoration(scene_name, crop_local, randf_range(0.7, 1.3))
						if crop_obj:
							full_mesh_container.add_child(crop_obj)
							if full_mesh_container == container:
								_apply_visibility_range(crop_obj)
							_track_farmland_crop(crop_obj)
							placed += 1

			var num_scatter: int = maxi(1, int(round(randi_range(QUATERNIUS_RANDOM_PER_TILE_MIN, QUATERNIUS_RANDOM_PER_TILE_MAX) * density_scale * FOLIAGE_DENSITY_FACTOR)))
			var scatter_margin: float = tile_size * (FOLIAGE_COAST_MARGIN if _has_adjacent_water(world_grid, x, y) else 0.05)
			for _k in range(num_scatter):
				var local_x: float = randf_range(scatter_margin, tile_size - scatter_margin)
				var local_z: float = randf_range(scatter_margin, tile_size - scatter_margin)
				var world_x: float = x * tile_size + local_x
				var world_z: float = y * tile_size + local_z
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
				var scatter_scenes: Array = _QUATERNIUS_FOREST_SCATTER_SCENES if terrain_type in [Tiles.SoftWoodForest.Id, Tiles.HardWoodForest.Id] else _QUATERNIUS_OTHER_SCENES
				var scene_name: String = scatter_scenes[randi() % scatter_scenes.size()]
				var scatter_local: Vector3 = pos - billboard_origin
				var scatter_obj = _instantiate_quaternius_decoration(scene_name, scatter_local, randf_range(0.7, 1.3))
				if scatter_obj:
					full_mesh_container.add_child(scatter_obj)
					if full_mesh_container == container:
						_apply_visibility_range(scatter_obj)
					placed += 1

	if USE_MULTIMESH_TREES and (deciduous_data.size() > 0 or coniferous_data.size() > 0):
		var mm_nodes: Array = _create_tree_multimeshes(deciduous_data, coniferous_data)
		for mm in mm_nodes:
			full_mesh_container.add_child(mm)
			# Tree MultiMesh nodes have custom visibility (near/far) set in _create_tree_multimeshes
		placed += deciduous_data.size() + coniferous_data.size()
	elif USE_DISTANT_BILLBOARDS and (deciduous_data.size() > 0 or coniferous_data.size() > 0):
		var far_dist: float = _billboard_far_distance(grid_size, tile_size)
		var billboard_nodes: Array = _create_distant_billboard_multimeshes(deciduous_data, coniferous_data, billboard_origin, far_dist)
		for bb in billboard_nodes:
			container.add_child(bb)

	return placed


func _place_foliage_in_tile_range(terrain_renderer: Node, world_grid: WorldGrid, container: Node3D, tile_start_x: int, tile_end_x: int, tile_start_y: int, tile_end_y: int, progress_callback: Callable = Callable()) -> int:
	var water_level: float = 0.0
	if terrain_renderer.has_method("get_water_level"):
		water_level = terrain_renderer.get_water_level()
	var grid_size = world_grid.grid_size
	var tile_size = world_grid.TILE_SIZE
	var placed = 0
	var total_tiles = grid_size * grid_size
	var tiles_done = 0
	const PROGRESS_UPDATE_INTERVAL: int = 200
	const YIELD_INTERVAL: int = 400
	const MAX_OBJECTS_PER_FRAME: int = 80  # Incremental placement: yield to keep UI responsive

	var density_scale: float = 1.0
	if grid_size > DENSITY_SCALE_GRID_THRESHOLD:
		density_scale = float(DENSITY_SCALE_GRID_THRESHOLD) / float(grid_size)

	# Collect tree data for MultiMesh (when enabled)
	var deciduous_data: Array[Dictionary] = []
	var coniferous_data: Array[Dictionary] = []

	for x in range(tile_start_x, tile_end_x):
		for y in range(tile_start_y, tile_end_y):
			tiles_done += 1
			if world_grid.is_tile_in_settlement(Vector2i(x, y)):
				continue
			var terrain_type = world_grid.get_terrain_at(Vector2i(x, y))
			if terrain_type in [Tiles.DeepSea.Id, Tiles.Coast.Id]:
				continue
			var tile_type = Tiles.get_by_id(terrain_type)
			if not tile_type:
				continue
			var foliage_list = tile_type.Foliage
			var density = tile_type.FoliageDensity

			if not foliage_list.is_empty() and density > 0:
				var trees_per_tile: int = 0
				if terrain_type == Tiles.SoftWoodForest.Id:
					trees_per_tile = randi_range(8, 14)  # Fewer; birch adds variety
				elif terrain_type == Tiles.HardWoodForest.Id:
					trees_per_tile = randi_range(10, 20)
				elif terrain_type == Tiles.Meadow.Id:
					trees_per_tile = randi_range(1, 5)
				elif terrain_type == Tiles.Farmland.Id:
					trees_per_tile = randi_range(0, 2)
				elif terrain_type == Tiles.Bog.Id:
					trees_per_tile = randi_range(2, 5)
				elif terrain_type == Tiles.Rocks.Id:
					trees_per_tile = 0
				else:
					if randf() < density:
						trees_per_tile = randi_range(0, 4)

				trees_per_tile = max(0, int(round(trees_per_tile * density_scale * FOLIAGE_DENSITY_FACTOR)))
				trees_per_tile = maxi(1, trees_per_tile) if terrain_type in [Tiles.HardWoodForest.Id, Tiles.SoftWoodForest.Id] else trees_per_tile

				var tree_types: Array = ["oak_tree", "ash_tree", "birch_tree", "pine_tree", "spruce_tree"]
				var filtered_list: Array = []

				if terrain_type in [Tiles.HardWoodForest.Id, Tiles.SoftWoodForest.Id]:
					for f in foliage_list:
						var f_str = str(f)
						if tree_types.has(f_str):
							filtered_list.append(f_str)
					if filtered_list.is_empty():
						match terrain_type:
							Tiles.SoftWoodForest.Id:
								filtered_list = ["pine_tree", "spruce_tree", "birch_tree"]  # Mixed barskog
							Tiles.HardWoodForest.Id:
								filtered_list = ["oak_tree", "ash_tree"]
							_:
								filtered_list = ["pine_tree"]
				else:
					filtered_list = foliage_list

				var tree_margin = tile_size * (FOLIAGE_COAST_MARGIN if _has_adjacent_water(world_grid, x, y) else 0.05)
				for _i in range(trees_per_tile):
					var foliage_type = filtered_list[randi() % filtered_list.size()]
					var local_x = randf_range(tree_margin, tile_size - tree_margin)
					var local_z = randf_range(tree_margin, tile_size - tree_margin)
					var world_x = x * tile_size + local_x
					var world_z = y * tile_size + local_z

					var surface = _get_terrain_surface_via_renderer(terrain_renderer, world_x, world_z)
					var pos: Vector3
					if surface.is_empty():
						var height = _get_height_via_renderer(terrain_renderer, world_x, world_z, grid_size, tile_size)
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
					var size_scale = randf_range(0.7, 1.3)
					var is_deciduous: bool = str(foliage_type) in ["oak_tree", "ash_tree", "birch_tree"]
					var scene_name: String = _QUATERNIUS_DECIDUOUS_SCENES[randi() % _QUATERNIUS_DECIDUOUS_SCENES.size()] if is_deciduous else _QUATERNIUS_CONIFEROUS_SCENES[randi() % _QUATERNIUS_CONIFEROUS_SCENES.size()]
					var data := {"pos": pos, "scale": size_scale, "rotation_y": randf() * TAU, "scene_name": scene_name}
					if is_deciduous:
						deciduous_data.append(data)
					else:
						coniferous_data.append(data)
					if not USE_MULTIMESH_TREES:
						var foliage_obj = _create_placeholder_foliage(foliage_type, pos, size_scale, scene_name)
						if foliage_obj:
							container.add_child(foliage_obj)
							_apply_visibility_range(foliage_obj)
							placed += 1
							if placed % MAX_OBJECTS_PER_FRAME == 0 and placed > 0:
								await terrain_renderer.get_tree().process_frame

				# Farmland: place 2-5 Quaternius crop models
				if terrain_type == Tiles.Farmland.Id:
					var crops_count = maxi(1, int(round(randi_range(2, 5) * density_scale * FOLIAGE_DENSITY_FACTOR)))
					var crop_margin = tile_size * (FOLIAGE_COAST_MARGIN if _has_adjacent_water(world_grid, x, y) else 0.05)
					for _c in range(crops_count):
						var local_x = randf_range(crop_margin, tile_size - crop_margin)
						var local_z = randf_range(crop_margin, tile_size - crop_margin)
						var world_x = x * tile_size + local_x
						var world_z = y * tile_size + local_z
						var surface = _get_terrain_surface_via_renderer(terrain_renderer, world_x, world_z)
						var pos: Vector3
						if surface.is_empty():
							var height = _get_height_via_renderer(terrain_renderer, world_x, world_z, grid_size, tile_size)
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
						var scene_name = _QUATERNIUS_CROP_SCENES[randi() % _QUATERNIUS_CROP_SCENES.size()]
						var crop_obj = _instantiate_quaternius_decoration(scene_name, pos, randf_range(0.7, 1.3))
						if crop_obj:
							container.add_child(crop_obj)
							_apply_visibility_range(crop_obj)
							_track_farmland_crop(crop_obj)
							placed += 1
							if placed % MAX_OBJECTS_PER_FRAME == 0 and placed > 0:
								await terrain_renderer.get_tree().process_frame

			# Random Quaternius scatter on every land tile
			var num_scatter = maxi(1, int(round(randi_range(QUATERNIUS_RANDOM_PER_TILE_MIN, QUATERNIUS_RANDOM_PER_TILE_MAX) * density_scale * FOLIAGE_DENSITY_FACTOR)))
			var scatter_margin = tile_size * (FOLIAGE_COAST_MARGIN if _has_adjacent_water(world_grid, x, y) else 0.05)
			for _k in range(num_scatter):
				var local_x = randf_range(scatter_margin, tile_size - scatter_margin)
				var local_z = randf_range(scatter_margin, tile_size - scatter_margin)
				var world_x = x * tile_size + local_x
				var world_z = y * tile_size + local_z
				var surface = _get_terrain_surface_via_renderer(terrain_renderer, world_x, world_z)
				var pos: Vector3
				if surface.is_empty():
					var height = _get_height_via_renderer(terrain_renderer, world_x, world_z, grid_size, tile_size)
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
				var scatter_scenes = _QUATERNIUS_FOREST_SCATTER_SCENES if terrain_type in [Tiles.SoftWoodForest.Id, Tiles.HardWoodForest.Id] else _QUATERNIUS_OTHER_SCENES
				var scene_name = scatter_scenes[randi() % scatter_scenes.size()]
				var scatter_obj = _instantiate_quaternius_decoration(scene_name, pos, randf_range(0.7, 1.3))
				if scatter_obj:
					container.add_child(scatter_obj)
					_apply_visibility_range(scatter_obj)
					placed += 1
					if placed % MAX_OBJECTS_PER_FRAME == 0 and placed > 0:
						await terrain_renderer.get_tree().process_frame

			if progress_callback.is_valid() and tiles_done % PROGRESS_UPDATE_INTERVAL == 0:
				progress_callback.call(tiles_done / float(total_tiles))
			if tiles_done % YIELD_INTERVAL == 0:
				await terrain_renderer.get_tree().process_frame

	# Create MultiMesh for trees (batch rendering)
	if USE_MULTIMESH_TREES and (deciduous_data.size() > 0 or coniferous_data.size() > 0):
		var mm_nodes := _create_tree_multimeshes(deciduous_data, coniferous_data)
		for mm in mm_nodes:
			container.add_child(mm)
			# Tree MultiMesh nodes have custom visibility (near/far) set in _create_tree_multimeshes
		placed += deciduous_data.size() + coniferous_data.size()
	elif USE_DISTANT_BILLBOARDS and (deciduous_data.size() > 0 or coniferous_data.size() > 0):
		var map_center := Vector3((tile_start_x + tile_end_x) / 2.0 * tile_size, 0.0, (tile_start_y + tile_end_y) / 2.0 * tile_size)
		var billboard_container := Node3D.new()
		billboard_container.name = "BillboardContainer"
		billboard_container.position = map_center
		var far_dist: float = _billboard_far_distance(grid_size, tile_size)
		var billboard_nodes: Array = _create_distant_billboard_multimeshes(deciduous_data, coniferous_data, map_center, far_dist)
		for bb in billboard_nodes:
			billboard_container.add_child(bb)
		container.add_child(billboard_container)

	return placed


## True if tile (tx, ty) has any adjacent (4-neighbor) water tile (Coast or DeepSea).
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


func _track_farmland_crop(node: Node3D) -> void:
	for mesh_inst in _find_mesh_instances(node):
		if mesh_inst.mesh and mesh_inst.mesh.get_surface_count() > 0:
			var mat = mesh_inst.mesh.surface_get_material(0)
			if mat is StandardMaterial3D:
				mesh_inst.material_override = mat.duplicate()
		farmland_crops.append(mesh_inst)


func _is_green_material(mat: Material) -> bool:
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


func _apply_foliage_season_to_instance(instance: Node, is_deciduous: bool, materials_out: Array) -> void:
	var season: int = _get_current_season()
	for mesh_instance in _find_mesh_instances(instance):
		var mesh = mesh_instance.mesh
		if not mesh:
			continue
		for surface_idx in range(mesh.get_surface_count()):
			var orig_mat = mesh.surface_get_material(surface_idx)
			if not orig_mat or not _is_green_material(orig_mat):
				continue
			var mat = orig_mat.duplicate() as StandardMaterial3D
			mat.albedo_color = QuaterniusSeasonColors.get_foliage_color(season, materials_out.size(), is_deciduous)
			mesh_instance.set_surface_override_material(surface_idx, mat)
			materials_out.append(mat)


func _get_cached_scene(path: String) -> PackedScene:
	if not _scene_cache.has(path):
		_scene_cache[path] = load(path) as PackedScene
	return _scene_cache[path] as PackedScene


func _extract_mesh_from_tree_scene(scene_path: String) -> Mesh:
	var scene = _get_cached_scene(scene_path)
	if not scene:
		return null
	var instance = scene.instantiate()
	add_child(instance)  # Required for correct global_transform of nested meshes
	var mesh_instances = _find_mesh_instances(instance)
	if mesh_instances.is_empty():
		remove_child(instance)
		instance.queue_free()
		return null
	# Combine all meshes (trunk + foliage) - first mesh alone is often just trunk/skeleton
	if mesh_instances.size() == 1:
		var m = mesh_instances[0].mesh
		remove_child(instance)
		instance.queue_free()
		return m
	var array_mesh := ArrayMesh.new()
	for mi in mesh_instances:
		if not mi.mesh:
			continue
		var xform: Transform3D = mi.global_transform
		for surface_idx in range(mi.mesh.get_surface_count()):
			var arrays: Array = mi.mesh.surface_get_arrays(surface_idx)
			if arrays.size() < ArrayMesh.ARRAY_VERTEX:
				continue
			var verts: PackedVector3Array = arrays[ArrayMesh.ARRAY_VERTEX]
			var new_verts := PackedVector3Array()
			new_verts.resize(verts.size())
			for i in verts.size():
				new_verts[i] = xform * verts[i]
			arrays[ArrayMesh.ARRAY_VERTEX] = new_verts
			if arrays.size() > ArrayMesh.ARRAY_NORMAL and arrays[ArrayMesh.ARRAY_NORMAL] != null:
				var normals: PackedVector3Array = arrays[ArrayMesh.ARRAY_NORMAL]
				var basis: Basis = xform.basis
				var new_normals := PackedVector3Array()
				new_normals.resize(normals.size())
				for i in normals.size():
					new_normals[i] = (basis * normals[i]).normalized()
				arrays[ArrayMesh.ARRAY_NORMAL] = new_normals
			var surf_idx: int = array_mesh.get_surface_count()
			array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var orig_mat: Material = mi.mesh.surface_get_material(surface_idx)
			if orig_mat:
				array_mesh.surface_set_material(surf_idx, orig_mat.duplicate())
	remove_child(instance)
	instance.queue_free()
	return array_mesh


## Map-relative billboard far distance (m). Map diagonal * 1.5 so billboards visible to horizon.
func _billboard_far_distance(grid_size: int, tile_size: float) -> float:
	var map_side: float = grid_size * tile_size
	return max(BILLBOARD_FAR_DISTANCE_FALLBACK, sqrt(2.0) * map_side * 1.5)


## Billboard multimeshes: one per tree variant. Split by distance bands so billboards appear gradually
## instead of a dense "wall" at the boundary. Each band's node is at its centroid.
## origin: container position. far_distance: visibility end (m), map-relative.
func _create_distant_billboard_multimeshes(deciduous_data: Array, coniferous_data: Array, origin: Vector3, far_distance: float) -> Array[Node3D]:
	var result: Array[Node3D] = []
	var billboard_mesh: Mesh = QuaterniusBillboard.create_mesh()
	var season: int = _get_current_season()
	var all_data: Array = deciduous_data.duplicate()
	all_data.append_array(coniferous_data)
	var by_variant: Dictionary = {}
	for d in all_data:
		var variant: String = d.get("scene_name", "").get_basename()
		if variant.is_empty():
			continue
		if not by_variant.has(variant):
			by_variant[variant] = []
		by_variant[variant].append(d)
	for variant in by_variant:
		var data_arr: Array = by_variant[variant]
		if data_arr.is_empty():
			continue
		var is_deciduous: bool = QuaterniusBillboard.is_deciduous_tree(variant + ".fbx")
		var mat: StandardMaterial3D = QuaterniusBillboard.create_material_for_billboard(variant, season, is_deciduous)
		var bands: Dictionary = {}  # band_key (int) -> Array of data
		for d in data_arr:
			var pos: Vector3 = d.pos
			var dist_from_origin: float = Vector2(pos.x - origin.x, pos.z - origin.z).length()
			var band_key: int = int(dist_from_origin / BILLBOARD_BAND_SIZE)
			if not bands.has(band_key):
				bands[band_key] = []
			bands[band_key].append(d)
		for band_key in bands:
			var band_data: Array = bands[band_key]
			if band_data.is_empty():
				continue
			var centroid := Vector3.ZERO
			for d in band_data:
				centroid += d.pos
			centroid /= band_data.size()
			var band_origin: Vector3 = centroid
			var mmi := MultiMeshInstance3D.new()
			mmi.position = band_origin - origin
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.mesh = billboard_mesh
			mm.instance_count = band_data.size()
			for i in band_data.size():
				var d: Dictionary = band_data[i]
				var pos: Vector3 = d.pos
				var local_pos: Vector3 = pos - band_origin
				var scale_val: float = QuaterniusBillboard.BILLBOARD_SCALE
				var ry: float = d.get("rotation_y", 0.0)
				var ground_y: float = QuaterniusBillboard.get_ground_offset(scale_val)
				var t := Transform3D().scaled(Vector3(scale_val, scale_val, scale_val))
				t = t.rotated(Vector3.UP, ry)
				t = t.translated(local_pos + Vector3(0.0, ground_y, 0.0))
				mm.set_instance_transform(i, t)
			mmi.multimesh = mm
			mmi.material_override = mat
			billboard_foliage_materials.append(mat)
			billboard_foliage_variants.append(variant)
			mmi.visibility_range_begin = BILLBOARD_START_DISTANCE
			mmi.visibility_range_end = far_distance
			result.append(mmi)
	return result


func _create_tree_multimeshes(deciduous_data: Array, coniferous_data: Array) -> Array[Node3D]:
	var result: Array[Node3D] = []
	var dec_path := QUATERNIUS_FBX_BASE.path_join(_QUATERNIUS_DECIDUOUS_SCENES[0])
	var con_path := QUATERNIUS_FBX_BASE.path_join(_QUATERNIUS_CONIFEROUS_SCENES[0])
	var dec_mesh := _extract_mesh_from_tree_scene(dec_path)
	var con_mesh := _extract_mesh_from_tree_scene(con_path)
	if not dec_mesh or not con_mesh:
		push_warning("TerrainDetails: Could not extract mesh for MultiMesh trees")
		return result
	var billboard_mesh: Mesh = QuaterniusBillboard.create_mesh() if USE_BILLBOARD_IMPOSTOR else null
	var season: int = _get_current_season()
	for is_deciduous in [true, false]:
		var data_arr: Array = coniferous_data if not is_deciduous else deciduous_data
		var base_mesh: Mesh = dec_mesh if is_deciduous else con_mesh
		if data_arr.is_empty():
			continue
		var tree_color: Color = QuaterniusSeasonColors.get_foliage_color(season, 0, is_deciduous)
		# Full mesh (near)
		var mmi = MultiMeshInstance3D.new()
		var mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = base_mesh
		mm.instance_count = data_arr.size()
		for i in data_arr.size():
			var d: Dictionary = data_arr[i]
			var pos: Vector3 = d.pos
			var scale_val: float = d.get("scale", 1.0) * QuaterniusScale.ASSET_SCALE
			var ry: float = d.get("rotation_y", 0.0)
			var t := Transform3D().scaled(Vector3(scale_val, scale_val, scale_val))
			t = t.rotated(Vector3.UP, ry)
			t = t.translated(pos)
			mm.set_instance_transform(i, t)
		mmi.multimesh = mm
		# Use mesh materials (trunk + foliage) instead of override - preserves proper tree appearance
		for surf_idx in range(base_mesh.get_surface_count()):
			var mat: Material = base_mesh.surface_get_material(surf_idx)
			if mat and mat is StandardMaterial3D and _is_green_material(mat):
				if is_deciduous:
					deciduous_foliage_materials.append(mat as StandardMaterial3D)
				else:
					coniferous_foliage_materials.append(mat as StandardMaterial3D)
		mmi.visibility_range_end = BILLBOARD_START_DISTANCE
		result.append(mmi)
		# Billboard impostor (far)
		if USE_BILLBOARD_IMPOSTOR and billboard_mesh:
			var mmi_far = MultiMeshInstance3D.new()
			var mm_far = MultiMesh.new()
			mm_far.transform_format = MultiMesh.TRANSFORM_3D
			mm_far.mesh = billboard_mesh
			mm_far.instance_count = data_arr.size()
			for i in data_arr.size():
				var d: Dictionary = data_arr[i]
				var pos: Vector3 = d.pos
				var scale_val: float = QuaterniusBillboard.BILLBOARD_SCALE
				var ry: float = d.get("rotation_y", 0.0)
				var ground_y: float = QuaterniusBillboard.get_ground_offset(scale_val)
				var t := Transform3D().scaled(Vector3(scale_val, scale_val, scale_val))
				t = t.rotated(Vector3.UP, ry)
				t = t.translated(pos + Vector3(0.0, ground_y, 0.0))
				mm_far.set_instance_transform(i, t)
			mmi_far.multimesh = mm_far
			var mat_far = StandardMaterial3D.new()
			mat_far.albedo_color = tree_color
			mat_far.roughness = 0.9
			mat_far.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
			mmi_far.material_override = mat_far
			if is_deciduous:
				deciduous_foliage_materials.append(mat_far)
			else:
				coniferous_foliage_materials.append(mat_far)
			mmi_far.visibility_range_begin = BILLBOARD_START_DISTANCE
			mmi_far.visibility_range_end = BILLBOARD_FAR_DISTANCE_FALLBACK
			result.append(mmi_far)
	return result


func _apply_visibility_range(node: Node3D) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).visibility_range_end = BILLBOARD_START_DISTANCE
	for child in node.find_children("*", "GeometryInstance3D"):
		(child as GeometryInstance3D).visibility_range_end = BILLBOARD_START_DISTANCE


func _instantiate_quaternius_decoration(scene_name: String, pos: Vector3, size_scale: float) -> Node3D:
	var path = QUATERNIUS_FBX_BASE.path_join(scene_name)
	var scene = _get_cached_scene(path)
	if not scene:
		return null
	var instance = scene.instantiate()
	instance.position = pos
	instance.rotation.y = randf() * TAU
	var total_scale: float = size_scale * QuaterniusScale.ASSET_SCALE
	instance.scale = Vector3(total_scale, total_scale, total_scale)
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
	_apply_foliage_season_to_instance(instance, is_deciduous, materials_out)
	return instance


func _create_placeholder_foliage(foliage_type: String, pos: Vector3, size_scale: float, scene_name_override: String = "") -> Node3D:
	var rotation_y = randf() * TAU

	match foliage_type:
		"oak_tree", "ash_tree", "birch_tree":
			var scene_name: String = scene_name_override if scene_name_override else _QUATERNIUS_DECIDUOUS_SCENES[randi() % _QUATERNIUS_DECIDUOUS_SCENES.size()]
			return _create_quaternius_tree(scene_name, pos, size_scale, rotation_y, true)

		"pine_tree", "spruce_tree":
			var scene_name: String = scene_name_override if scene_name_override else _QUATERNIUS_CONIFEROUS_SCENES[randi() % _QUATERNIUS_CONIFEROUS_SCENES.size()]
			return _create_quaternius_tree(scene_name, pos, size_scale, rotation_y, false)

		"rocks", "boulders":
			var scene_name = _QUATERNIUS_ROCK_SCENES[randi() % _QUATERNIUS_ROCK_SCENES.size()]
			return _instantiate_quaternius_decoration(scene_name, pos, size_scale)

		"grass_tufts":
			var scene_name = _QUATERNIUS_GRASS_SCENES[randi() % _QUATERNIUS_GRASS_SCENES.size()]
			return _instantiate_quaternius_decoration(scene_name, pos, size_scale)
		"flowers":
			return _instantiate_quaternius_decoration(_QUATERNIUS_FLOWERS_SCENE, pos, size_scale)
		"reeds", "undergrowth":
			var scene_name: String = _QUATERNIUS_GRASS_SCENES[randi() % _QUATERNIUS_GRASS_SCENES.size()] if randi() % 2 == 0 else _QUATERNIUS_PLANT_SCENES[randi() % _QUATERNIUS_PLANT_SCENES.size()]
			return _instantiate_quaternius_decoration(scene_name, pos, size_scale)

		"dead_tree", "stumps":
			var scene_name = _QUATERNIUS_DEAD_TREE_STUMP_SCENES[randi() % _QUATERNIUS_DEAD_TREE_STUMP_SCENES.size()]
			return _instantiate_quaternius_decoration(scene_name, pos, size_scale)

		_:
			return null


## Update billboard materials for season (texture or color). Call from TerrainRenderer.apply_season.
func apply_billboard_season(season_index: int) -> void:
	for i in range(billboard_foliage_materials.size()):
		var mat: StandardMaterial3D = billboard_foliage_materials[i]
		var variant: String = billboard_foliage_variants[i] if i < billboard_foliage_variants.size() else ""
		var is_deciduous: bool = QuaterniusBillboard.is_deciduous_tree(variant + ".fbx")
		var tex: Texture2D = QuaterniusBillboard.get_texture(variant, season_index)
		if tex:
			mat.albedo_texture = tex
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		else:
			mat.albedo_texture = null
			mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			mat.albedo_color = QuaterniusSeasonColors.get_foliage_color(season_index, 0, is_deciduous)


## Season colors for deciduous foliage (for TerrainRenderer.apply_season).
func get_deciduous_season_colors(season_index: int) -> Array[Color]:
	return QuaterniusSeasonColors.get_deciduous_colors_for_materials(season_index, deciduous_foliage_materials.size())


## Season colors for coniferous foliage (for TerrainRenderer.apply_season).
func get_coniferous_season_colors(season_index: int) -> Array[Color]:
	return QuaterniusSeasonColors.get_coniferous_colors_for_materials(season_index, coniferous_foliage_materials.size())


## Season color for farmland crops (for TerrainRenderer.apply_season).
func get_farmland_crop_season_color(season_index: int) -> Color:
	match season_index:
		0: return Color(0.95, 0.97, 1.0)    # winter: snø
		1: return Color(0.42, 0.32, 0.24)   # spring: jord/mørkebrun
		2: return Color(0.28, 0.48, 0.18)   # summer: spirende korn (grønn)
		3: return Color(0.78, 0.65, 0.20)   # autumn: gulnet korn
		_: return Color(0.35, 0.50, 0.22)
