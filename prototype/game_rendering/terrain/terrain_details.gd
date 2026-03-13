class_name TerrainDetails
extends Node
## Quaternius Ultimate Nature Pack: trees, scatter (rocks, grass, crops) and foliage placement.
## Used by TerrainRenderer; holds foliage material lists for season updates.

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
const QUATERNIUS_TREE_SCALE: float = 3.0  # FBX models are small; scale up to match tile/world

# Random scatter objects (rocks, grass, bushes, plants, etc.) placed on any land tile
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
const QUATERNIUS_DECORATION_SCALE: float = 3.0  # Same as trees so scatter matches world scale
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
const FOLIAGE_MIN_HEIGHT_ABOVE_WATER: float = 0.5  # Do not place foliage where terrain surface is below this above water
const FOLIAGE_MAX_SLOPE: float = 0.55  # Max slope for placing FBX/foliage (0=flat, 1=vertical)
## Distance (m) beyond which foliage is culled. Reduces draw calls when viewing nearby areas.
const VISIBILITY_RANGE_END: float = 400.0
## Grid size above which foliage density is scaled down to keep object count manageable.
const DENSITY_SCALE_GRID_THRESHOLD: int = 64

# Scene cache: path -> PackedScene. Avoids loading same FBX for every instance.
var _scene_cache: Dictionary = {}

# Autumn palette for deciduous trees - varied yellows, oranges, reds, browns
const _AUTUMN_DECIDUOUS_PALETTE: Array[Color] = [
	Color(0.75, 0.45, 0.12),   # orange
	Color(0.85, 0.55, 0.08),   # golden yellow
	Color(0.65, 0.28, 0.15),   # rust / dark orange
	Color(0.72, 0.35, 0.18),   # red-orange
	Color(0.55, 0.32, 0.18),   # brown
	Color(0.82, 0.48, 0.22),   # light orange
	Color(0.58, 0.25, 0.12),   # dark red-brown
	Color(0.78, 0.52, 0.15),   # amber
]

# Slight variation for coniferous in autumn (darker, browner greens)
const _AUTUMN_CONIFEROUS_PALETTE: Array[Color] = [
	Color(0.22, 0.28, 0.20),
	Color(0.26, 0.30, 0.22),
	Color(0.20, 0.26, 0.18),
	Color(0.28, 0.32, 0.24),
]

# Foliage material lists for season updates (filled during place_foliage)
var deciduous_foliage_materials: Array[StandardMaterial3D] = []
var coniferous_foliage_materials: Array[StandardMaterial3D] = []
var farmland_crops: Array[MeshInstance3D] = []


## Clear material/crop lists (call before regenerating foliage).
func clear_foliage_tracking() -> void:
	deciduous_foliage_materials.clear()
	coniferous_foliage_materials.clear()
	farmland_crops.clear()


## Place trees and scatter on land tiles. Requires terrain mesh to exist for raycasts.
## progress_callback: optional Callable(progress_0_to_1: float) called periodically during placement.
func place_foliage(terrain_renderer: Node, world_grid: WorldGrid, foliage_container: Node3D, progress_callback: Callable = Callable()) -> void:
	clear_foliage_tracking()
	_place_foliage(terrain_renderer, world_grid, foliage_container, progress_callback)


func _place_foliage(terrain_renderer: Node, world_grid: WorldGrid, foliage_container: Node3D, progress_callback: Callable = Callable()) -> void:
	var water_level: float = 0.0
	if terrain_renderer.has_method("get_water_level"):
		water_level = terrain_renderer.get_water_level()
	var grid_size = world_grid.grid_size
	var tile_size = world_grid.TILE_SIZE
	var placed = 0
	var total_tiles = grid_size * grid_size
	var tiles_done = 0
	const PROGRESS_UPDATE_INTERVAL: int = 200  # Report progress every N tiles
	const YIELD_INTERVAL: int = 400  # Yield to main thread every N tiles for UI updates

	# Scale down foliage density for large worlds (100x100+) to keep object count manageable
	var density_scale: float = 1.0
	if grid_size > DENSITY_SCALE_GRID_THRESHOLD:
		density_scale = float(DENSITY_SCALE_GRID_THRESHOLD) / float(grid_size)

	for x in range(grid_size):
		for y in range(grid_size):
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
				if terrain_type in [Tiles.HardWoodForest.Id, Tiles.SoftWoodForest.Id]:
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

				trees_per_tile = max(0, int(round(trees_per_tile * 1.44 * density_scale)))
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
								filtered_list = ["pine_tree", "spruce_tree"]
							Tiles.HardWoodForest.Id:
								filtered_list = ["oak_tree", "ash_tree"]
							_:
								filtered_list = ["pine_tree"]
				else:
					filtered_list = foliage_list

				for _i in range(trees_per_tile):
					var foliage_type = filtered_list[randi() % filtered_list.size()]
					var margin = tile_size * 0.05
					var local_x = randf_range(margin, tile_size - margin)
					var local_z = randf_range(margin, tile_size - margin)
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
					var foliage_obj = _create_placeholder_foliage(foliage_type, pos, size_scale)
					if foliage_obj:
						foliage_container.add_child(foliage_obj)
						_apply_visibility_range(foliage_obj)
						placed += 1

				# Farmland: place 2-5 Quaternius crop models
				if terrain_type == Tiles.Farmland.Id:
					var crops_count = maxi(1, int(round(randi_range(2, 5) * density_scale)))
					var margin = tile_size * 0.05
					for _c in range(crops_count):
						var local_x = randf_range(margin, tile_size - margin)
						var local_z = randf_range(margin, tile_size - margin)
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
							foliage_container.add_child(crop_obj)
							_apply_visibility_range(crop_obj)
							_track_farmland_crop(crop_obj)
							placed += 1

			# Random Quaternius scatter on every land tile
			var num_scatter = maxi(1, int(round(randi_range(QUATERNIUS_RANDOM_PER_TILE_MIN, QUATERNIUS_RANDOM_PER_TILE_MAX) * density_scale)))
			for _k in range(num_scatter):
				var margin = tile_size * 0.05
				var local_x = randf_range(margin, tile_size - margin)
				var local_z = randf_range(margin, tile_size - margin)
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
				var scene_name = _QUATERNIUS_OTHER_SCENES[randi() % _QUATERNIUS_OTHER_SCENES.size()]
				var scatter_obj = _instantiate_quaternius_decoration(scene_name, pos, randf_range(0.7, 1.3))
				if scatter_obj:
					foliage_container.add_child(scatter_obj)
					_apply_visibility_range(scatter_obj)
					placed += 1

			if progress_callback.is_valid() and tiles_done % PROGRESS_UPDATE_INTERVAL == 0:
				progress_callback.call(tiles_done / float(total_tiles))
			if tiles_done % YIELD_INTERVAL == 0:
				await terrain_renderer.get_tree().process_frame

	var forest_counts = {Tiles.SoftWoodForest.Id: 0, Tiles.HardWoodForest.Id: 0}
	for fx in range(grid_size):
		for fy in range(grid_size):
			var t = world_grid.get_terrain_at(Vector2i(fx, fy))
			if t in forest_counts:
				forest_counts[t] += 1
	print("TerrainDetails: Forest tiles - barskog: %d, eikeskog: %d" % [forest_counts[Tiles.SoftWoodForest.Id], forest_counts[Tiles.HardWoodForest.Id]])
	print("TerrainDetails: Placed %d foliage objects" % placed)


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


func _apply_foliage_season_to_instance(instance: Node, is_deciduous: bool, materials_out: Array) -> void:
	var initial_color: Color = Color(0.4, 0.6, 0.35) if is_deciduous else Color(0.2, 0.38, 0.22)
	for mesh_instance in _find_mesh_instances(instance):
		var mesh = mesh_instance.mesh
		if not mesh:
			continue
		for surface_idx in range(mesh.get_surface_count()):
			var orig_mat = mesh.surface_get_material(surface_idx)
			if not orig_mat or not _is_green_material(orig_mat):
				continue
			var mat = orig_mat.duplicate() as StandardMaterial3D
			mat.albedo_color = initial_color
			mesh_instance.set_surface_override_material(surface_idx, mat)
			materials_out.append(mat)


func _get_cached_scene(path: String) -> PackedScene:
	if not _scene_cache.has(path):
		_scene_cache[path] = load(path) as PackedScene
	return _scene_cache[path] as PackedScene


func _apply_visibility_range(node: Node3D) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).visibility_range_end = VISIBILITY_RANGE_END
	for child in node.find_children("*", "GeometryInstance3D"):
		(child as GeometryInstance3D).visibility_range_end = VISIBILITY_RANGE_END


func _instantiate_quaternius_decoration(scene_name: String, pos: Vector3, size_scale: float) -> Node3D:
	var path = QUATERNIUS_FBX_BASE.path_join(scene_name)
	var scene = _get_cached_scene(path)
	if not scene:
		return null
	var instance = scene.instantiate()
	instance.position = pos
	instance.rotation.y = randf() * TAU
	var total_scale: float = size_scale * QUATERNIUS_DECORATION_SCALE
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
	var total_scale: float = size_scale * QUATERNIUS_TREE_SCALE
	instance.scale = Vector3(total_scale, total_scale, total_scale)
	var materials_out: Array = coniferous_foliage_materials if not is_deciduous else deciduous_foliage_materials
	_apply_foliage_season_to_instance(instance, is_deciduous, materials_out)
	return instance


func _create_placeholder_foliage(foliage_type: String, pos: Vector3, size_scale: float) -> Node3D:
	var rotation_y = randf() * TAU

	match foliage_type:
		"oak_tree", "ash_tree", "birch_tree":
			var scene_name = _QUATERNIUS_DECIDUOUS_SCENES[randi() % _QUATERNIUS_DECIDUOUS_SCENES.size()]
			return _create_quaternius_tree(scene_name, pos, size_scale, rotation_y, true)

		"pine_tree", "spruce_tree":
			var scene_name = _QUATERNIUS_CONIFEROUS_SCENES[randi() % _QUATERNIUS_CONIFEROUS_SCENES.size()]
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


## Season colors for deciduous foliage (for TerrainRenderer.apply_season).
func get_deciduous_season_colors(season_index: int) -> Array[Color]:
	var single: Color
	match season_index:
		0: single = Color(0.88, 0.9, 0.92)   # winter
		1: single = Color(0.4, 0.6, 0.35)    # spring
		2: single = Color(0.18, 0.32, 0.18)  # summer
		3:
			var autumn_colors: Array[Color] = []
			for i in range(deciduous_foliage_materials.size()):
				autumn_colors.append(_AUTUMN_DECIDUOUS_PALETTE[i % _AUTUMN_DECIDUOUS_PALETTE.size()])
			return autumn_colors
		_: single = Color(0.18, 0.32, 0.18)
	var out: Array[Color] = []
	for _i in range(deciduous_foliage_materials.size()):
		out.append(single)
	return out


## Season colors for coniferous foliage (for TerrainRenderer.apply_season).
func get_coniferous_season_colors(season_index: int) -> Array[Color]:
	var single: Color
	match season_index:
		0: single = Color(0.85, 0.9, 0.92)   # winter
		1: single = Color(0.2, 0.38, 0.22)   # spring
		2: single = Color(0.12, 0.24, 0.14)  # summer
		3:
			var out_autumn: Array[Color] = []
			for i in range(coniferous_foliage_materials.size()):
				out_autumn.append(_AUTUMN_CONIFEROUS_PALETTE[i % _AUTUMN_CONIFEROUS_PALETTE.size()])
			return out_autumn
		_: single = Color(0.12, 0.24, 0.14)
	var out: Array[Color] = []
	for _i in range(coniferous_foliage_materials.size()):
		out.append(single)
	return out


## Season color for farmland crops (for TerrainRenderer.apply_season).
func get_farmland_crop_season_color(season_index: int) -> Color:
	match season_index:
		0: return Color(0.95, 0.97, 1.0)    # winter: snø
		1: return Color(0.42, 0.32, 0.24)   # spring: jord/mørkebrun
		2: return Color(0.28, 0.48, 0.18)   # summer: spirende korn (grønn)
		3: return Color(0.78, 0.65, 0.20)   # autumn: gulnet korn
		_: return Color(0.35, 0.50, 0.22)
