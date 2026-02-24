class_name TerrainRenderer
extends Node3D
## Generates 3D terrain mesh from WorldGrid

@export var world_grid_path: NodePath = NodePath("../WorldGrid")
## When true, only terrain and water meshes are generated (no trees, rocks, crops).
@export var skip_foliage: bool = false
## When false, water mesh is not shown (e.g. for terrain-only dev view). Mesh is still created so it can be toggled on.
@export var show_water: bool = true

var world_grid: WorldGrid

# Terrain mesh
var terrain_mesh_instance: MeshInstance3D
var water_mesh_instance: MeshInstance3D
# Visual-only ocean expanse beyond playable map (ships "disappear" into it)
var ocean_expanse_mesh_instance: MeshInstance3D

# Foliage container and lists for season updates (materials = foliage-only, for Quaternius or procedural)
var foliage_container: Node3D
var deciduous_foliage_materials: Array[StandardMaterial3D] = []
var coniferous_foliage_materials: Array[StandardMaterial3D] = []
var farmland_crops: Array[MeshInstance3D] = []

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

# Height offset so mesh mean matches tile mean (computed once per terrain generation)
var _height_offset: float = 0.0

# Constants
const WATER_LEVEL: float = 0.0
const FOLIAGE_MIN_HEIGHT_ABOVE_WATER: float = 0.5  # Do not place foliage where terrain surface is below this above water
const TERRAIN_BLEND_MARGIN: float = 0.15  # Normalized 0-1: only this band near tile edge blends with smoothed height; inner zone uses raw heights (aligned steps)
const SEASON_TRANSITION_DURATION: float = 2.0
# Raycast onto terrain mesh for foliage placement (above max terrain height, below water)
const FOLIAGE_RAY_ORIGIN_HEIGHT: float = 200.0
const FOLIAGE_RAY_END_HEIGHT: float = -50.0
# Max slope for placing FBX/foliage (0=flat, 1=vertical). Higher = allow steeper terrain (shader rock is 0.28; we allow up to ~0.55).
const FOLIAGE_MAX_SLOPE: float = 0.55


func _ready() -> void:
	# Get world_grid reference
	if not world_grid_path.is_empty():
		var node = get_node_or_null(world_grid_path)
		if node is WorldGrid:
			world_grid = node
	
	_setup_containers()
	print("TerrainRenderer: Ready")


func _setup_containers() -> void:
	foliage_container = Node3D.new()
	foliage_container.name = "Foliage"
	add_child(foliage_container)


## Clear all terrain meshes and foliage
func clear_terrain() -> void:
	print("TerrainRenderer: Clearing terrain...")
	
	if terrain_mesh_instance:
		terrain_mesh_instance.queue_free()
		terrain_mesh_instance = null
	
	if water_mesh_instance:
		water_mesh_instance.queue_free()
		water_mesh_instance = null
	if ocean_expanse_mesh_instance:
		ocean_expanse_mesh_instance.queue_free()
		ocean_expanse_mesh_instance = null

	deciduous_foliage_materials.clear()
	coniferous_foliage_materials.clear()
	farmland_crops.clear()
	for child in foliage_container.get_children():
		child.queue_free()


func generate_terrain(progress_callback: Callable = Callable()) -> void:
	if not world_grid:
		# Try to get it again
		var node = get_node_or_null(world_grid_path)
		if node is WorldGrid:
			world_grid = node
		else:
			push_error("TerrainRenderer: No WorldGrid found!")
			return
	
	var start_time = Time.get_ticks_msec()
	if progress_callback.is_valid():
		progress_callback.call(41, "Rydder terreng...")
	print("TerrainRenderer: Generating terrain mesh...")
	
	# Remove old meshes
	if terrain_mesh_instance:
		terrain_mesh_instance.queue_free()
		terrain_mesh_instance = null
	if water_mesh_instance:
		water_mesh_instance.queue_free()
		water_mesh_instance = null
	if ocean_expanse_mesh_instance:
		ocean_expanse_mesh_instance.queue_free()
		ocean_expanse_mesh_instance = null
	
	# Clear foliage and season tracking
	deciduous_foliage_materials.clear()
	coniferous_foliage_materials.clear()
	farmland_crops.clear()
	for child in foliage_container.get_children():
		child.queue_free()
	
	# Wait a frame for cleanup
	await get_tree().process_frame
	
	if progress_callback.is_valid():
		progress_callback.call(42, "Bygger terrengmesh...")
	# Preserve mean height: offset so mesh average matches tile grid average
	_height_offset = _compute_height_offset()
	# Generate terrain mesh
	var t1 = Time.get_ticks_msec()
	terrain_mesh_instance = _create_terrain_mesh()
	add_child(terrain_mesh_instance)
	await get_tree().process_frame  # Let physics register terrain collision before foliage raycasts
	print("  Terrain mesh: %.2fs" % ((Time.get_ticks_msec() - t1) / 1000.0))
	if progress_callback.is_valid():
		progress_callback.call(50, "Bygger vann...")
	
	# Single water: ocean expanse (covers play area and extends to horizon)
	var t2 = Time.get_ticks_msec()
	ocean_expanse_mesh_instance = _create_ocean_expanse_mesh()
	ocean_expanse_mesh_instance.visible = show_water
	add_child(ocean_expanse_mesh_instance)
	print("  Water mesh: %.2fs" % ((Time.get_ticks_msec() - t2) / 1000.0))
	if skip_foliage:
		if progress_callback.is_valid():
			progress_callback.call(55, "Landskap ferdig")
		var total_time = (Time.get_ticks_msec() - start_time) / 1000.0
		print("TerrainRenderer: Complete in %.2fs (no foliage)" % total_time)
		return
	
	if progress_callback.is_valid():
		progress_callback.call(52, "Plasserer trær og vegetasjon...")
	
	# Place foliage (limited for performance)
	var t3 = Time.get_ticks_msec()
	_place_foliage()
	print("  Foliage: %.2fs" % ((Time.get_ticks_msec() - t3) / 1000.0))
	if progress_callback.is_valid():
		progress_callback.call(55, "Landskap ferdig")
	
	var total_time = (Time.get_ticks_msec() - start_time) / 1000.0
	print("TerrainRenderer: Complete in %.2fs with %d foliage objects" % [total_time, foliage_container.get_child_count()])


## Apply season visuals; animate over SEASON_TRANSITION_DURATION if animate is true (e.g. on advance_turn).
## When called right after terrain generation, use animate = false for instant apply.
func apply_season(season_index: int, animate: bool = true) -> void:
	season_index = clampi(season_index, 0, 3)
	if not terrain_mesh_instance:
		return
	var terrain_mat = terrain_mesh_instance.material_override as ShaderMaterial
	var water_mat: ShaderMaterial = null
	if water_mesh_instance:
		water_mat = water_mesh_instance.material_override as ShaderMaterial
	elif ocean_expanse_mesh_instance:
		water_mat = ocean_expanse_mesh_instance.material_override as ShaderMaterial
	if not terrain_mat or not terrain_mat.shader:
		return
	var target_terrain = _get_terrain_season_colors(season_index)
	var target_water = _get_water_season_colors(season_index)
	var target_deciduous_colors = _get_deciduous_season_colors(season_index)
	var target_coniferous_colors = _get_coniferous_season_colors(season_index)
	var target_crop_color = _get_farmland_crop_season_color(season_index)
	if not animate:
		_set_terrain_colors(terrain_mat, target_terrain)
		if water_mat and water_mat.shader:
			_set_water_colors(water_mat, target_water)
		for i in range(deciduous_foliage_materials.size()):
			if i < target_deciduous_colors.size():
				deciduous_foliage_materials[i].albedo_color = target_deciduous_colors[i]
		for i in range(coniferous_foliage_materials.size()):
			if i < target_coniferous_colors.size():
				coniferous_foliage_materials[i].albedo_color = target_coniferous_colors[i]
		for crop in farmland_crops:
			if crop.material_override is StandardMaterial3D:
				(crop.material_override as StandardMaterial3D).albedo_color = target_crop_color
		return
	# Animated transition: read current, then tween
	var start_terrain: Dictionary = {}
	if terrain_mat:
		start_terrain = _get_current_terrain_colors(terrain_mat)
	var start_water: Dictionary = {}
	if water_mat and water_mat.shader:
		start_water = _get_current_water_colors(water_mat)
	var start_deciduous: Array[Color] = []
	for i in range(deciduous_foliage_materials.size()):
		start_deciduous.append(deciduous_foliage_materials[i].albedo_color)
	var start_coniferous: Array[Color] = []
	for i in range(coniferous_foliage_materials.size()):
		start_coniferous.append(coniferous_foliage_materials[i].albedo_color)
	var start_crop_colors: Array[Color] = []
	for crop in farmland_crops:
		if crop.material_override is StandardMaterial3D:
			start_crop_colors.append((crop.material_override as StandardMaterial3D).albedo_color)
		else:
			start_crop_colors.append(target_crop_color)
	var tween = create_tween()
	tween.set_parallel(true)
	tween.tween_method(func(t: float) -> void:
		var st = _lerp_terrain_colors(start_terrain, target_terrain, t)
		_set_terrain_colors(terrain_mat, st)
		if water_mat and water_mat.shader and not start_water.is_empty():
			var sw = _lerp_water_colors(start_water, target_water, t)
			_set_water_colors(water_mat, sw)
		for i in range(deciduous_foliage_materials.size()):
			if i < start_deciduous.size() and i < target_deciduous_colors.size():
				deciduous_foliage_materials[i].albedo_color = start_deciduous[i].lerp(target_deciduous_colors[i], t)
		for i in range(coniferous_foliage_materials.size()):
			if i < start_coniferous.size() and i < target_coniferous_colors.size():
				coniferous_foliage_materials[i].albedo_color = start_coniferous[i].lerp(target_coniferous_colors[i], t)
		for i in range(farmland_crops.size()):
			if i < start_crop_colors.size() and farmland_crops[i].material_override is StandardMaterial3D:
				(farmland_crops[i].material_override as StandardMaterial3D).albedo_color = start_crop_colors[i].lerp(target_crop_color, t)
	, 0.0, 1.0, SEASON_TRANSITION_DURATION)


func _get_terrain_season_colors(season_index: int) -> Dictionary:
	# winter=0, spring=1, summer=2, autumn=3
	match season_index:
		0:  # winter
			return {
				"beach_color": Color(0.6, 0.58, 0.52),
				"bog_color": Color(0.35, 0.35, 0.4),
				"grass_color": Color(0.9, 0.92, 0.95),
				"forest_color": Color(0.85, 0.88, 0.9),
				"rock_color": Color(0.5, 0.5, 0.52),
				"snow_color": Color(0.95, 0.97, 1.0),
				"farmland_color": Color(0.95, 0.97, 1.0)  # Snø som resten av landskapet
			}
		1:  # spring
			return {
				"beach_color": Color(0.72, 0.68, 0.52),
				"bog_color": Color(0.45, 0.4, 0.3),
				"grass_color": Color(0.4, 0.55, 0.28),
				"forest_color": Color(0.25, 0.4, 0.22),
				"rock_color": Color(0.38, 0.36, 0.33),
				"snow_color": Color(0.92, 0.95, 0.98),
				"farmland_color": Color(0.45, 0.35, 0.25)  # Brunaktig opppløyed jord
			}
		2:  # summer
			return {
				"beach_color": Color(0.76, 0.70, 0.50),
				"bog_color": Color(0.50, 0.42, 0.28),
				"grass_color": Color(0.28, 0.42, 0.20),
				"forest_color": Color(0.15, 0.30, 0.12),
				"rock_color": Color(0.38, 0.36, 0.33),
				"snow_color": Color(0.95, 0.97, 1.0),
				"farmland_color": Color(0.35, 0.50, 0.22)  # Spirende korn
			}
		3:  # autumn
			return {
				"beach_color": Color(0.6, 0.55, 0.45),
				"bog_color": Color(0.42, 0.38, 0.28),
				"grass_color": Color(0.55, 0.48, 0.22),
				"forest_color": Color(0.55, 0.35, 0.15),
				"rock_color": Color(0.4, 0.38, 0.35),
				"snow_color": Color(0.92, 0.93, 0.95),
				"farmland_color": Color(0.72, 0.62, 0.22)  # Gulnet korn klar til høsting
			}
		_:
			return _get_terrain_season_colors(2)


func _get_water_season_colors(season_index: int) -> Dictionary:
	match season_index:
		0:  # winter - dark, dangerous
			return {
				"deep_color": Color(0.02, 0.04, 0.1, 0.9),
				"mid_color": Color(0.03, 0.06, 0.12, 0.88),
				"shallow_color": Color(0.05, 0.1, 0.18, 0.82),
				"foam_color": Color(0.6, 0.7, 0.8, 0.9)
			}
		1:  # spring
			return {
				"deep_color": Color(0.05, 0.14, 0.28, 0.86),
				"mid_color": Color(0.12, 0.3, 0.42, 0.81),
				"shallow_color": Color(0.2, 0.4, 0.52, 0.76),
				"foam_color": Color(0.8, 0.88, 0.95, 0.93)
			}
		2:  # summer - azure, friendly
			return {
				"deep_color": Color(0.1, 0.25, 0.45, 0.85),
				"mid_color": Color(0.2, 0.45, 0.6, 0.8),
				"shallow_color": Color(0.35, 0.6, 0.75, 0.75),
				"foam_color": Color(0.9, 0.95, 1.0, 0.95)
			}
		3:  # autumn
			return {
				"deep_color": Color(0.06, 0.18, 0.35, 0.87),
				"mid_color": Color(0.14, 0.32, 0.48, 0.81),
				"shallow_color": Color(0.22, 0.45, 0.58, 0.76),
				"foam_color": Color(0.78, 0.9, 0.96, 0.94)
			}
		_:
			return _get_water_season_colors(2)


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


func _get_deciduous_season_colors(season_index: int) -> Array[Color]:
	var single: Color
	match season_index:
		0: single = Color(0.88, 0.9, 0.92)   # winter
		1: single = Color(0.4, 0.6, 0.35)    # spring
		2: single = Color(0.18, 0.32, 0.18)  # summer
		3:  # autumn - use varied palette per tree
			var autumn_colors: Array[Color] = []
			for i in range(deciduous_foliage_materials.size()):
				autumn_colors.append(_AUTUMN_DECIDUOUS_PALETTE[i % _AUTUMN_DECIDUOUS_PALETTE.size()])
			return autumn_colors
		_: single = Color(0.18, 0.32, 0.18)
	var out: Array[Color] = []
	for _i in range(deciduous_foliage_materials.size()):
		out.append(single)
	return out


func _get_coniferous_season_colors(season_index: int) -> Array[Color]:
	var single: Color
	match season_index:
		0: single = Color(0.85, 0.9, 0.92)   # winter
		1: single = Color(0.2, 0.38, 0.22)   # spring
		2: single = Color(0.12, 0.24, 0.14)  # summer
		3:  # autumn - slight variation
			var out: Array[Color] = []
			for i in range(coniferous_foliage_materials.size()):
				out.append(_AUTUMN_CONIFEROUS_PALETTE[i % _AUTUMN_CONIFEROUS_PALETTE.size()])
			return out
		_: single = Color(0.12, 0.24, 0.14)
	var out: Array[Color] = []
	for _i in range(coniferous_foliage_materials.size()):
		out.append(single)
	return out


func _get_farmland_crop_season_color(season_index: int) -> Color:
	match season_index:
		0: return Color(0.95, 0.97, 1.0)    # winter: snø
		1: return Color(0.42, 0.32, 0.24)   # spring: jord/mørkebrun
		2: return Color(0.28, 0.48, 0.18)   # summer: spirende korn (grønn)
		3: return Color(0.78, 0.65, 0.20)   # autumn: gulnet korn
		_: return Color(0.35, 0.50, 0.22)


func _get_current_terrain_colors(mat: ShaderMaterial) -> Dictionary:
	return {
		"beach_color": mat.get_shader_parameter("beach_color"),
		"bog_color": mat.get_shader_parameter("bog_color"),
		"grass_color": mat.get_shader_parameter("grass_color"),
		"forest_color": mat.get_shader_parameter("forest_color"),
		"rock_color": mat.get_shader_parameter("rock_color"),
		"snow_color": mat.get_shader_parameter("snow_color"),
		"farmland_color": mat.get_shader_parameter("farmland_color")
	}


func _get_current_water_colors(mat: ShaderMaterial) -> Dictionary:
	return {
		"deep_color": mat.get_shader_parameter("deep_color"),
		"mid_color": mat.get_shader_parameter("mid_color"),
		"shallow_color": mat.get_shader_parameter("shallow_color"),
		"foam_color": mat.get_shader_parameter("foam_color")
	}


## Shader parameters may come back as Color or Vector4; ensure we have Color for lerp.
func _param_to_color(v) -> Color:
	if v is Color:
		return v
	if v is Vector4:
		return Color(v.x, v.y, v.z, v.w)
	return Color.WHITE


func _lerp_terrain_colors(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	return {
		"beach_color": _param_to_color(a.get("beach_color", Color.WHITE)).lerp(_param_to_color(b.get("beach_color", Color.WHITE)), t),
		"bog_color": _param_to_color(a.get("bog_color", Color.WHITE)).lerp(_param_to_color(b.get("bog_color", Color.WHITE)), t),
		"grass_color": _param_to_color(a.get("grass_color", Color.WHITE)).lerp(_param_to_color(b.get("grass_color", Color.WHITE)), t),
		"forest_color": _param_to_color(a.get("forest_color", Color.WHITE)).lerp(_param_to_color(b.get("forest_color", Color.WHITE)), t),
		"rock_color": _param_to_color(a.get("rock_color", Color.WHITE)).lerp(_param_to_color(b.get("rock_color", Color.WHITE)), t),
		"snow_color": _param_to_color(a.get("snow_color", Color.WHITE)).lerp(_param_to_color(b.get("snow_color", Color.WHITE)), t),
		"farmland_color": _param_to_color(a.get("farmland_color", Color.WHITE)).lerp(_param_to_color(b.get("farmland_color", Color.WHITE)), t)
	}


func _lerp_water_colors(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	return {
		"deep_color": _param_to_color(a.get("deep_color", Color.WHITE)).lerp(_param_to_color(b.get("deep_color", Color.WHITE)), t),
		"mid_color": _param_to_color(a.get("mid_color", Color.WHITE)).lerp(_param_to_color(b.get("mid_color", Color.WHITE)), t),
		"shallow_color": _param_to_color(a.get("shallow_color", Color.WHITE)).lerp(_param_to_color(b.get("shallow_color", Color.WHITE)), t),
		"foam_color": _param_to_color(a.get("foam_color", Color.WHITE)).lerp(_param_to_color(b.get("foam_color", Color.WHITE)), t)
	}


func _set_terrain_colors(mat: ShaderMaterial, colors: Dictionary) -> void:
	for key in colors:
		mat.set_shader_parameter(key, colors[key])


func _set_water_colors(mat: ShaderMaterial, colors: Dictionary) -> void:
	for key in colors:
		mat.set_shader_parameter(key, colors[key])


## Show or hide water mesh (e.g. for terrain-only dev view). No need to regenerate.
func set_water_visible(visible: bool) -> void:
	show_water = visible
	if ocean_expanse_mesh_instance:
		ocean_expanse_mesh_instance.visible = visible


## Toggle tile grid overlay on terrain and water. Called by World on T key.
func toggle_grid() -> void:
	var new_value: bool = true
	# Terrain
	if terrain_mesh_instance:
		var terrain_mat = terrain_mesh_instance.material_override as ShaderMaterial
		if terrain_mat and terrain_mat.shader:
			var current: bool = terrain_mat.get_shader_parameter("show_grid")
			new_value = not current
			terrain_mat.set_shader_parameter("show_grid", new_value)
	# Water (playable area)
	if water_mesh_instance:
		var water_mat = water_mesh_instance.material_override as ShaderMaterial
		if water_mat and water_mat.shader:
			water_mat.set_shader_parameter("show_grid", new_value)
	# Ocean expanse (beyond playable map)
	if ocean_expanse_mesh_instance:
		var ocean_mat = ocean_expanse_mesh_instance.material_override as ShaderMaterial
		if ocean_mat and ocean_mat.shader:
			ocean_mat.set_shader_parameter("show_grid", new_value)


func _create_terrain_mesh() -> MeshInstance3D:
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "TerrainMesh"
	
	var surface_tool = SurfaceTool.new()
	surface_tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	var grid_size = world_grid.grid_size
	var tile_size = world_grid.TILE_SIZE
	
	# Subdivisions per tile - 4x4 for 100m tiles gives 25m resolution
	# 32x32 tiles * 4x4 subs = 128x128 effective grid
	const SUBDIVISIONS: int = 4
	var sub_size = tile_size / float(SUBDIVISIONS)
	
	print("TerrainRenderer: Building mesh for %dx%d tiles with %dx%d subdivisions..." % [
		grid_size, grid_size, SUBDIVISIONS, SUBDIVISIONS])
	
	# Generate vertices for each tile with subdivisions
	for x in range(grid_size):
		for y in range(grid_size):
			var terrain_type = world_grid.get_terrain_at(Vector2i(x, y))
		
			# Color based on terrain type
			# Use alpha channel to encode terrain info for shader:
			# Alpha = 1.0 for bog/wetland tiles, 0.0 for others
			var color = _get_terrain_color(terrain_type)
			var is_bog_tile = terrain_type == Tiles.Bog.Id
			color.a = 1.0 if is_bog_tile else 0.0
			
			# Create subdivided mesh within this tile
			for sx in range(SUBDIVISIONS):
				for sy in range(SUBDIVISIONS):
					# Calculate world coordinates for this sub-tile
					var wx0 = x * tile_size + sx * sub_size
					var wy0 = y * tile_size + sy * sub_size
					var wx1 = wx0 + sub_size
					var wy1 = wy0 + sub_size
					
					# Get interpolated heights at each corner
					var h00 = _get_interpolated_height(wx0, wy0, grid_size, tile_size)
					var h10 = _get_interpolated_height(wx1, wy0, grid_size, tile_size)
					var h01 = _get_interpolated_height(wx0, wy1, grid_size, tile_size)
					var h11 = _get_interpolated_height(wx1, wy1, grid_size, tile_size)
					
					# World positions
					var p00 = Vector3(wx0, h00, wy0)
					var p10 = Vector3(wx1, h10, wy0)
					var p01 = Vector3(wx0, h01, wy1)
					var p11 = Vector3(wx1, h11, wy1)
					
					var is_farmland = terrain_type == Tiles.Farmland.Id
					# Per-vertex blend: 1 at tile center, 0 at edge (so farmland blends toward neighbor)
					var uv2_00 = _farmland_uv2(is_farmland, sx, sy, SUBDIVISIONS)
					var uv2_10 = _farmland_uv2(is_farmland, sx + 1, sy, SUBDIVISIONS)
					var uv2_01 = _farmland_uv2(is_farmland, sx, sy + 1, SUBDIVISIONS)
					var uv2_11 = _farmland_uv2(is_farmland, sx + 1, sy + 1, SUBDIVISIONS)
					_add_triangle(surface_tool, p00, p10, p11, color, uv2_00, uv2_10, uv2_11)
					_add_triangle(surface_tool, p00, p11, p01, color, uv2_00, uv2_11, uv2_01)
	
	surface_tool.generate_normals()
	
	var mesh = surface_tool.commit()
	mesh_instance.mesh = mesh
	
	# Try to load terrain shader for enhanced visuals
	var shader = load("res://shaders/terrain.gdshader")
	if shader:
		var shader_mat = ShaderMaterial.new()
		shader_mat.shader = shader
		
		# Set shader parameters for Norwegian terrain
		shader_mat.set_shader_parameter("beach_color", Color(0.76, 0.70, 0.50))
		shader_mat.set_shader_parameter("bog_color", Color(0.50, 0.42, 0.28))  # Brown bog/myr
		shader_mat.set_shader_parameter("grass_color", Color(0.28, 0.42, 0.20))
		shader_mat.set_shader_parameter("forest_color", Color(0.15, 0.30, 0.12))
		shader_mat.set_shader_parameter("rock_color", Color(0.26, 0.24, 0.22))  # Darker fjell
		shader_mat.set_shader_parameter("farmland_color", Color(0.45, 0.35, 0.25))  # Vår/plowed default
		
		shader_mat.set_shader_parameter("beach_height", 5.0)   # Sand up to 5m
		shader_mat.set_shader_parameter("bog_height", 18.0)    # Bog zone 5-18m (flat areas)
		
		shader_mat.set_shader_parameter("detail_scale", 0.08)
		shader_mat.set_shader_parameter("detail_strength", 0.25)
		shader_mat.set_shader_parameter("slope_rock_threshold", 0.28)  # Flat = grass, steep = rock (no height effect)
		shader_mat.set_shader_parameter("bog_flatness_threshold", 0.12)  # Bog only on flat terrain
		# Map edge fade: blend seabed into horizon (match WorldEnvironment ground_horizon_color)
		shader_mat.set_shader_parameter("world_size", grid_size * tile_size)
		shader_mat.set_shader_parameter("edge_fade_world", 64.0)  # ~2 tiles: only outer sea ring fades
		shader_mat.set_shader_parameter("horizon_blend_color", Color(0.22, 0.38, 0.52))
		# Tile grid: line drawn exactly at tile boundaries (toggle with T; default off)
		shader_mat.set_shader_parameter("show_grid", false)
		shader_mat.set_shader_parameter("tile_size", tile_size)
		shader_mat.set_shader_parameter("grid_line_color", Color(0.15, 0.12, 0.1, 0.85))
		shader_mat.set_shader_parameter("grid_line_width", 0.015)
		
		mesh_instance.material_override = shader_mat
		print("TerrainRenderer: Using terrain shader (slope: flat=grass, steep=rock)")
	else:
		# Fallback to standard material with vertex colors
		var mat = StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.85
		mesh_instance.material_override = mat
		print("TerrainRenderer: Using fallback vertex color material")
	
	# Add collision for raycasting (layer 1 only so world can raycast layer 2 for clickables first)
	mesh_instance.create_trimesh_collision()
	for child in mesh_instance.get_children():
		if child is StaticBody3D:
			child.collision_layer = 1
			child.collision_mask = 0
			break
	return mesh_instance


func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	if edge0 >= edge1:
		return 1.0 if x >= edge1 else 0.0
	var t = clampf((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


func _get_smooth_height(x: int, y: int) -> float:
	var grid_size = world_grid.grid_size
	
	# Clamp to valid range
	x = clamp(x, 0, grid_size - 1)
	y = clamp(y, 0, grid_size - 1)
	
	var base_height = world_grid.get_height_at(Vector2i(x, y))
	
	# For edges of the map, no smoothing
	if x == 0 or x == grid_size - 1 or y == 0 or y == grid_size - 1:
		return base_height  # No smoothing at edges
	
	# Average with neighbors for smoother terrain
	var smooth_total = base_height
	var smooth_count = 1
	
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			if dx == 0 and dy == 0:
				continue
			var nx = x + dx
			var ny = y + dy
			if nx >= 0 and nx < grid_size and ny >= 0 and ny < grid_size:
				smooth_total += world_grid.get_height_at(Vector2i(nx, ny))
				smooth_count += 1
	
	return lerp(base_height, smooth_total / smooth_count, 0.4)


func _get_interpolated_height_raw(world_x: float, world_z: float, grid_size: int, tile_size: float) -> float:
	# Convert world coordinates to tile coordinates
	var tile_x = world_x / tile_size
	var tile_y = world_z / tile_size
	
	# Get integer tile indices
	var ix = int(tile_x)
	var iy = int(tile_y)
	
	# Clamp to valid range
	ix = clamp(ix, 0, grid_size - 1)
	iy = clamp(iy, 0, grid_size - 1)
	
	# Get fractional parts for interpolation (0..1 within tile)
	var fx = tile_x - float(ix)
	var fy = tile_y - float(iy)
	
	# Raw bilinear: tile corners without neighbor smoothing — matches at boundaries (shared corners), gives natural steps
	var r00 = world_grid.get_height_at(Vector2i(ix, iy))
	var r10 = world_grid.get_height_at(Vector2i(min(ix + 1, grid_size - 1), iy))
	var r01 = world_grid.get_height_at(Vector2i(ix, min(iy + 1, grid_size - 1)))
	var r11 = world_grid.get_height_at(Vector2i(min(ix + 1, grid_size - 1), min(iy + 1, grid_size - 1)))
	var r0 = lerp(r00, r10, fx)
	var r1 = lerp(r01, r11, fx)
	var h_bilinear_raw = lerp(r0, r1, fy)
	
	# Smoothed bilinear: softens steps at tile edges
	var h00 = _get_smooth_height(ix, iy)
	var h10 = _get_smooth_height(min(ix + 1, grid_size - 1), iy)
	var h01 = _get_smooth_height(ix, min(iy + 1, grid_size - 1))
	var h11 = _get_smooth_height(min(ix + 1, grid_size - 1), min(iy + 1, grid_size - 1))
	var h0 = lerp(h00, h10, fx)
	var h1 = lerp(h01, h11, fx)
	var h_bilinear_smooth = lerp(h0, h1, fy)
	
	# Edge-only: use raw (aligned steps) in inner zone; blend in smoothed only near tile edges so steps are softer, not pulled down
	var edge_dist = minf(minf(fx, 1.0 - fx), minf(fy, 1.0 - fy))
	var alpha = 1.0 - _smoothstep(0.0, TERRAIN_BLEND_MARGIN, edge_dist)  # 1 at edge, 0 in center
	return (1.0 - alpha) * h_bilinear_raw + alpha * h_bilinear_smooth


func _get_interpolated_height(world_x: float, world_z: float, grid_size: int, tile_size: float) -> float:
	return _get_interpolated_height_raw(world_x, world_z, grid_size, tile_size) + _height_offset


func _compute_height_offset() -> float:
	var grid_size = world_grid.grid_size
	var tile_size = world_grid.TILE_SIZE
	var n = float(grid_size * grid_size)
	var tile_sum: float = 0.0
	var mesh_sum: float = 0.0
	for ix in range(grid_size):
		for iy in range(grid_size):
			tile_sum += world_grid.get_height_at(Vector2i(ix, iy))
			var world_x = (ix + 0.5) * tile_size
			var world_z = (iy + 0.5) * tile_size
			mesh_sum += _get_interpolated_height_raw(world_x, world_z, grid_size, tile_size)
	var tile_mean = tile_sum / n
	var mesh_mean = mesh_sum / n
	return tile_mean - mesh_mean


func _farmland_uv2(is_farmland: bool, corner_x: int, corner_y: int, subdivisions: int) -> Vector2:
	if not is_farmland:
		return Vector2(0.0, 0.0)
	var sub = float(subdivisions)
	var fx = clampf(corner_x / sub, 0.0, 1.0)
	var fy = clampf(corner_y / sub, 0.0, 1.0)
	var edge_dist = minf(minf(fx, 1.0 - fx), minf(fy, 1.0 - fy))
	var blend = _smoothstep(0.0, 0.25, edge_dist)
	return Vector2(1.0, blend)


func _add_triangle(st: SurfaceTool, p1: Vector3, p2: Vector3, p3: Vector3, color: Color, uv2_1: Vector2, uv2_2: Vector2, uv2_3: Vector2) -> void:
	st.set_uv2(uv2_1)
	st.set_color(color)
	st.add_vertex(p1)
	st.set_uv2(uv2_2)
	st.set_color(color)
	st.add_vertex(p2)
	st.set_uv2(uv2_3)
	st.set_color(color)
	st.add_vertex(p3)


func _get_terrain_color(terrain_type: String) -> Color:
	# Colors based on Vestland aerial photo reference
	match terrain_type:
		Tiles.DeepSea.Id:
			return Color(0.12, 0.22, 0.28)  # Mørk blågrønn fjord
		Tiles.Coast.Id:
			return Color(0.15, 0.26, 0.30)  # Litt lysere fjord
		Tiles.Beach.Id:
			return Color(0.52, 0.50, 0.44)  # Gråbrun stein/sand
		Tiles.HardWoodForest.Id:
			return Color(0.22, 0.34, 0.22)  # Løvskog - litt lysere grønn
		Tiles.SoftWoodForest.Id:
			return Color(0.18, 0.28, 0.20)  # Barskog - mørk blågrønn
		Tiles.Bog.Id:
			return Color(0.38, 0.40, 0.32)  # Myr - gulgrønn/brun
		Tiles.Meadow.Id:
			return Color(0.42, 0.52, 0.32)  # Eng - frisk grønn
		Tiles.Farmland.Id:
			return Color(0.48, 0.54, 0.36)  # Jorde - lysegrønn/gulgrønn
		Tiles.Mountain.Id:
			return Color(0.48, 0.48, 0.46)  # Fjell - grå
		Tiles.Clearing.Id:
			return Color(0.45, 0.50, 0.35)  # Lysning - lys grønn
		_:
			return Color(0.40, 0.42, 0.38)  # Nøytral grønngrå


## Wave formula (must match water.gdshader): spectrum-inspired sum of 10 sinusoids.
func _wave_sum(uv: Vector2, time: float, wind_angle: float) -> float:
	var h := 0.0
	for i in range(10):
		var fi := float(i)
		var angle := wind_angle + (fi - 4.5) * 0.12
		var freq := 0.8 + fi * 0.25
		var amp := 1.0 / (1.0 + fi * 0.4)
		var phase := fi * 0.7 + fi * fi * 0.1
		var k := Vector2(cos(angle), sin(angle)) * freq
		var omega := sqrt(freq) * 1.4
		h += amp * sin(uv.dot(k) - omega * time + phase)
	return h


## Gradient of wave_sum (for ship pitch/roll from wave slope).
func _wave_sum_derivatives(uv: Vector2, time: float, wind_angle: float) -> Vector2:
	var grad := Vector2.ZERO
	for i in range(10):
		var fi := float(i)
		var angle := wind_angle + (fi - 4.5) * 0.12
		var freq := 0.8 + fi * 0.25
		var amp := 1.0 / (1.0 + fi * 0.4)
		var phase := fi * 0.7 + fi * fi * 0.1
		var k := Vector2(cos(angle), sin(angle)) * freq
		var omega := sqrt(freq) * 1.4
		var phi := uv.dot(k) - omega * time + phase
		grad += Vector2(amp * cos(phi) * k.x, amp * cos(phi) * k.y)
	return grad


## Returns world-space water surface height at (world_x, world_z). Used by ships for buoyancy.
func get_water_height_at(world_x: float, world_z: float) -> float:
	if not ocean_expanse_mesh_instance:
		return WATER_LEVEL - 0.3
	var mat := ocean_expanse_mesh_instance.material_override as ShaderMaterial
	var wave_speed: float = 0.3
	var wave_height: float = 1.5
	var wave_frequency: float = 0.026
	var wind_direction: float = 0.2
	if mat and mat.shader:
		var p: Variant = mat.get_shader_parameter("wave_speed")
		if p != null: wave_speed = float(p)
		p = mat.get_shader_parameter("wave_height")
		if p != null: wave_height = float(p)
		p = mat.get_shader_parameter("wave_frequency")
		if p != null: wave_frequency = float(p)
		p = mat.get_shader_parameter("wind_direction")
		if p != null: wind_direction = float(p)
	var time := Time.get_ticks_msec() / 1000.0 * wave_speed
	var uv_large := Vector2(world_x, world_z) * (wave_frequency * 2.5)
	var uv_medium := Vector2(world_x, world_z) * (wave_frequency * 6.0)
	var uv_small := Vector2(world_x, world_z) * (wave_frequency * 18.0)
	var h_large := _wave_sum(uv_large, time, wind_direction)
	var h_medium := _wave_sum(uv_medium, time * 1.1, wind_direction + 0.3)
	var h_small := _wave_sum(uv_small, time * 1.2, wind_direction - 0.2)
	const WAVE_SUM_RANGE := 2.8
	var total_raw := 1.0 * h_large + 0.5 * h_medium + 0.2 * h_small
	var displacement := total_raw * (wave_height / WAVE_SUM_RANGE)
	return (WATER_LEVEL - 0.3) + displacement


## Returns wave slope (dx, dz) at (world_x, world_z) for ship pitch/roll. X = d(height)/d(world_x), Y = d(height)/d(world_z).
func get_water_gradient_at(world_x: float, world_z: float) -> Vector2:
	if not ocean_expanse_mesh_instance:
		return Vector2.ZERO
	var mat := ocean_expanse_mesh_instance.material_override as ShaderMaterial
	var wave_speed: float = 0.3
	var wave_height: float = 1.5
	var wave_frequency: float = 0.026
	var wind_direction: float = 0.2
	if mat and mat.shader:
		var p: Variant = mat.get_shader_parameter("wave_speed")
		if p != null: wave_speed = float(p)
		p = mat.get_shader_parameter("wave_height")
		if p != null: wave_height = float(p)
		p = mat.get_shader_parameter("wave_frequency")
		if p != null: wave_frequency = float(p)
		p = mat.get_shader_parameter("wind_direction")
		if p != null: wind_direction = float(p)
	var time := Time.get_ticks_msec() / 1000.0 * wave_speed
	var scale_large := wave_frequency * 2.5
	var scale_medium := wave_frequency * 6.0
	var scale_small := wave_frequency * 18.0
	var uv_large := Vector2(world_x, world_z) * scale_large
	var uv_medium := Vector2(world_x, world_z) * scale_medium
	var uv_small := Vector2(world_x, world_z) * scale_small
	var g_large := _wave_sum_derivatives(uv_large, time, wind_direction) * (1.0 * scale_large)
	var g_medium := _wave_sum_derivatives(uv_medium, time * 1.1, wind_direction + 0.3) * (0.5 * scale_medium)
	var g_small := _wave_sum_derivatives(uv_small, time * 1.2, wind_direction - 0.2) * (0.2 * scale_small)
	const WAVE_SUM_RANGE := 2.8
	return (g_large + g_medium + g_small) * (wave_height / WAVE_SUM_RANGE)


## Builds a 1D list of positions from 0 to extent with variable step: inner_step from 0 to inner_radius,
## then mid_step to mid_radius, then outer_step to extent. Returns sorted unique positions including 0 and extent.
func _ocean_grid_axis_positions(inner_radius: float, mid_radius: float, extent: float, inner_step: float) -> PackedFloat32Array:
	var positions: PackedFloat32Array = []
	var mid_step := inner_step * 2.0
	var outer_step := inner_step * 4.0
	var x: float = 0.0
	positions.append(0.0)
	while x < inner_radius:
		x += inner_step
		if x <= inner_radius:
			positions.append(x)
	x = inner_radius
	while x < mid_radius:
		x += mid_step
		if x <= mid_radius:
			positions.append(x)
	x = mid_radius
	while x < extent:
		x += outer_step
		if x <= extent:
			positions.append(x)
	if positions[positions.size() - 1] < extent - 0.01:
		positions.append(extent)
	return positions


## Generates ocean mesh with variable LOD: high detail over tile world, 1/2 detail just outside, 1/4 detail toward horizon.
func _create_ocean_variable_lod_mesh(world_size: float, ocean_half_extent: float, inner_subdiv: int) -> ArrayMesh:
	var inner_radius := world_size * 0.5
	var mid_radius := inner_radius + (ocean_half_extent - inner_radius) * 0.35
	var inner_step := world_size / float(inner_subdiv)
	var x_positions := _ocean_grid_axis_positions(inner_radius, mid_radius, ocean_half_extent, inner_step)
	var z_positions := _ocean_grid_axis_positions(inner_radius, mid_radius, ocean_half_extent, inner_step)
	# Mirror for full -extent to +extent (symmetric)
	var x_list: PackedFloat32Array = []
	for i in range(x_positions.size() - 1, -1, -1):
		if x_positions[i] > 0.0:
			x_list.append(-x_positions[i])
	for v in x_positions:
		x_list.append(v)
	var z_list: PackedFloat32Array = []
	for i in range(z_positions.size() - 1, -1, -1):
		if z_positions[i] > 0.0:
			z_list.append(-z_positions[i])
	for v in z_positions:
		z_list.append(v)
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	for z in z_list:
		for x in x_list:
			vertices.append(Vector3(x, 0.0, z))
			normals.append(Vector3.UP)
	var indices := PackedInt32Array()
	var nx := x_list.size()
	var nz := z_list.size()
	for j in range(nz - 1):
		for i in range(nx - 1):
			var a := j * nx + i
			var b := j * nx + (i + 1)
			var c := (j + 1) * nx + (i + 1)
			var d := (j + 1) * nx + i
			indices.append_array([a, b, c, a, c, d])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var arr_mesh = ArrayMesh.new()
	arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return arr_mesh


## Visual-only ocean beyond the playable map. Same center; extends to horizon. Variable LOD: high detail over tile world, coarser toward horizon.
func _create_ocean_expanse_mesh() -> MeshInstance3D:
	var grid_size = world_grid.grid_size
	var tile_size = world_grid.TILE_SIZE
	var world_size = grid_size * tile_size
	
	const OCEAN_EXPANSE_SIZE: float = 5000.0  # World units; not part of gameplay
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "OceanExpanse"
	
	var ocean_half := OCEAN_EXPANSE_SIZE * 0.5
	var inner_subdiv := 120  # high detail over tile world (~world_size/120 spacing at center)
	var ocean_mesh := _create_ocean_variable_lod_mesh(world_size, ocean_half, inner_subdiv)
	mesh_instance.mesh = ocean_mesh
	# Same center as playable map; only water surface now
	mesh_instance.position = Vector3(world_size / 2, WATER_LEVEL - 0.3, world_size / 2)
	
	var shader = load("res://shaders/water.gdshader")
	if shader:
		var shader_mat = ShaderMaterial.new()
		shader_mat.shader = shader
		# Deep, dark, dangerous water – where ships "vanish" into the fog
		shader_mat.set_shader_parameter("deep_color", Color(0.01, 0.03, 0.08, 0.95))
		shader_mat.set_shader_parameter("mid_color", Color(0.02, 0.06, 0.12, 0.92))
		shader_mat.set_shader_parameter("shallow_color", Color(0.03, 0.10, 0.16, 0.88))
		shader_mat.set_shader_parameter("foam_color", Color(0.5, 0.6, 0.7, 0.8))
		shader_mat.set_shader_parameter("wave_speed", 0.3)
		shader_mat.set_shader_parameter("wave_height", 1.5)   # ~50% lower; displacement ~-1.5 to +1.5
		shader_mat.set_shader_parameter("wave_frequency", 0.026)  # tighter waves (more per distance)
		shader_mat.set_shader_parameter("ripple_speed", 0.6)
		shader_mat.set_shader_parameter("ripple_scale", 0.04)
		shader_mat.set_shader_parameter("ripple_frequency", 0.05)
		shader_mat.set_shader_parameter("foam_amount", 0.12)
		shader_mat.set_shader_parameter("foam_sharpness", 4.0)
		shader_mat.set_shader_parameter("metallic", 0.15)
		shader_mat.set_shader_parameter("roughness", 0.25)
		shader_mat.set_shader_parameter("sun_direction", Vector3(0.5, 0.707, 0.5))
		shader_mat.set_shader_parameter("sun_intensity", 0.04)
		# Radial opacity: opaque in play area + margin; outer ~25% of mesh fades to transparent
		shader_mat.set_shader_parameter("fade_center", Vector2(world_size / 2.0, world_size / 2.0))
		shader_mat.set_shader_parameter("fade_outer_radius", OCEAN_EXPANSE_SIZE / 2.0)
		# Tile grid on water (toggle with T; default off)
		shader_mat.set_shader_parameter("show_grid", false)
		shader_mat.set_shader_parameter("tile_size", tile_size)
		shader_mat.set_shader_parameter("grid_line_color", Color(0.08, 0.12, 0.18, 0.7))
		shader_mat.set_shader_parameter("grid_line_width", 0.015)
		mesh_instance.material_override = shader_mat
	else:
		var mat = StandardMaterial3D.new()
		mat.albedo_color = Color(0.02, 0.05, 0.10, 1.0)
		mat.roughness = 0.3
		mat.metallic = 0.2
		mesh_instance.material_override = mat
	
	return mesh_instance


func _create_water_mesh() -> MeshInstance3D:
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "WaterMesh"
	
	var grid_size = world_grid.grid_size
	var tile_size = world_grid.TILE_SIZE
	var world_size = grid_size * tile_size
	
	# Create a higher-detail plane for water (more subdivisions = smoother waves)
	var plane_mesh = PlaneMesh.new()
	plane_mesh.size = Vector2(world_size, world_size)
	plane_mesh.subdivide_width = 200
	plane_mesh.subdivide_depth = 200
	
	mesh_instance.mesh = plane_mesh
	mesh_instance.position = Vector3(world_size / 2, WATER_LEVEL - 0.3, world_size / 2)
	
	# Try to load water shader for animated waves
	var shader = load("res://shaders/water.gdshader")
	if shader:
		var shader_mat = ShaderMaterial.new()
		shader_mat.shader = shader
		
		# Nordic fjord water - deep, cold, slightly transparent
		shader_mat.set_shader_parameter("deep_color", Color(0.02, 0.08, 0.15, 0.88))
		shader_mat.set_shader_parameter("mid_color", Color(0.05, 0.18, 0.28, 0.82))
		shader_mat.set_shader_parameter("shallow_color", Color(0.08, 0.28, 0.38, 0.75))
		shader_mat.set_shader_parameter("foam_color", Color(0.85, 0.92, 0.98, 0.95))
		
		# Wave parameters - calm Nordic sea
		shader_mat.set_shader_parameter("wave_speed", 0.3)
		shader_mat.set_shader_parameter("wave_height", 0.2)
		shader_mat.set_shader_parameter("wave_frequency", 0.012)
		
		# Small ripples
		shader_mat.set_shader_parameter("ripple_speed", 1.0)
		shader_mat.set_shader_parameter("ripple_scale", 0.06)
		shader_mat.set_shader_parameter("ripple_frequency", 0.08)
		
		# Foam
		shader_mat.set_shader_parameter("foam_amount", 0.1)
		shader_mat.set_shader_parameter("foam_sharpness", 6.0)
		
		# Material
		shader_mat.set_shader_parameter("metallic", 0.2)
		shader_mat.set_shader_parameter("roughness", 0.15)
		
		# Sun direction (matching DirectionalLight3D) - subtle, no harsh flashes
		shader_mat.set_shader_parameter("sun_direction", Vector3(0.5, 0.707, 0.5))
		shader_mat.set_shader_parameter("sun_intensity", 0.2)
		# Tile grid: line at tile boundaries (toggle with T; default off)
		shader_mat.set_shader_parameter("show_grid", false)
		shader_mat.set_shader_parameter("tile_size", tile_size)
		shader_mat.set_shader_parameter("grid_line_color", Color(0.08, 0.12, 0.18, 0.7))
		shader_mat.set_shader_parameter("grid_line_width", 0.015)
		
		mesh_instance.material_override = shader_mat
		print("TerrainRenderer: Using advanced water shader with foam")
	else:
		# Fallback to standard material
		var mat = StandardMaterial3D.new()
		mat.albedo_color = Color(0.08, 0.18, 0.28, 1.0)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		mat.roughness = 0.05
		mat.metallic = 0.6
		mat.rim_enabled = true
		mat.rim = 0.3
		mesh_instance.material_override = mat
		print("TerrainRenderer: Using fallback water material")
	
	return mesh_instance


## Returns terrain mesh surface height at (world_x, world_z) by raycasting down; returns -INF if no hit (fallback to interpolated height).
func _get_terrain_surface_height_at(world_x: float, world_z: float) -> float:
	var surface = _get_terrain_surface_at(world_x, world_z)
	if surface.is_empty():
		return -INF
	return (surface.position as Vector3).y


## Public: terrain surface height at (world_x, world_z). Use for placing buildings (e.g. longhouse) on the mesh.
## Raycasts onto terrain; if no hit, returns interpolated height so value is always valid.
func get_terrain_surface_height_at(world_x: float, world_z: float) -> float:
	var y = _get_terrain_surface_height_at(world_x, world_z)
	if y > -INF:
		return y
	var grid_size = world_grid.grid_size
	var tile_size = world_grid.TILE_SIZE
	return _get_interpolated_height(world_x, world_z, grid_size, tile_size)


## Returns terrain surface at (world_x, world_z): { "position": Vector3, "normal": Vector3 } or empty if no hit. Used for slope check (same as shader).
func _get_terrain_surface_at(world_x: float, world_z: float) -> Dictionary:
	var space_state = get_world_3d().direct_space_state
	var from = Vector3(world_x, FOLIAGE_RAY_ORIGIN_HEIGHT, world_z)
	var to = Vector3(world_x, FOLIAGE_RAY_END_HEIGHT, world_z)
	var query = PhysicsRayQueryParameters3D.create(from, to)
	var result = space_state.intersect_ray(query)
	if not result or not result.has("position"):
		return {}
	if not result.has("normal"):
		return { "position": result.position, "normal": Vector3.UP }
	return { "position": result.position, "normal": result.normal }


## Slope from surface normal (0 = flat, 1 = vertical). Same as terrain shader: slope = 1.0 - abs(dot(normal, UP)).
func _slope_from_normal(normal: Vector3) -> float:
	return 1.0 - abs(normal.normalized().dot(Vector3.UP))


func _place_foliage() -> void:
	# Place trees and objects for each tile
	# Each tile is 32x32m (~0.1 hektar) - reference: vestlandsk kystlandskap
	var grid_size = world_grid.grid_size
	var tile_size = world_grid.TILE_SIZE
	var placed = 0
	var langhus_tile: Vector2i = world_grid.get_start_center_tile()

	for x in range(grid_size):
		for y in range(grid_size):
			# Do not place foliage on the langhus tile (longhouse model from scene.gltf)
			if Vector2i(x, y) == langhus_tile:
				continue
			var terrain_type = world_grid.get_terrain_at(Vector2i(x, y))
			if terrain_type in [Tiles.DeepSea.Id, Tiles.Coast.Id]:
				continue
			var tile_type = Tiles.get_by_id(terrain_type)
			if not tile_type:
				continue
			var foliage_list = tile_type.Foliage
			var density = tile_type.FoliageDensity

			# --- Tile-based trees/foliage (only when tile has foliage list and density) ---
			if not foliage_list.is_empty() and density > 0:
				# Determine number of trees per tile (32x32m tile = ~0.1 hektar)
				var trees_per_tile: int = 0
				if terrain_type in [Tiles.HardWoodForest.Id, Tiles.SoftWoodForest.Id]:
					trees_per_tile = randi_range(10, 20)  # Dense forest; was 7–14
				elif terrain_type in [Tiles.Meadow.Id, Tiles.Clearing.Id]:
					trees_per_tile = randi_range(1, 5)  # Some trees on open land
				elif terrain_type == Tiles.Farmland.Id:
					trees_per_tile = randi_range(0, 2)
				elif terrain_type == Tiles.Bog.Id:
					trees_per_tile = randi_range(2, 5)
				elif terrain_type == Tiles.Mountain.Id:
					trees_per_tile = randi_range(0, 4)
				else:
					if randf() < density:
						trees_per_tile = randi_range(0, 4)

				# +44% vs base for extra density
				trees_per_tile = max(0, int(round(trees_per_tile * 1.44)))

				# Only tree/rock/stump types place a 3D object; flowers/grass_tufts/reeds return null
				var tree_types: Array = ["oak_tree", "ash_tree", "birch_tree", "pine_tree", "spruce_tree"]
				var filtered_list: Array = []

				if terrain_type in [Tiles.HardWoodForest.Id, Tiles.SoftWoodForest.Id]:
					# Forests: only place trees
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
					# Meadow, Clearing, Bog, Mountain: use tile foliage (flowers/grass_tufts/reeds use FBX)
					filtered_list = foliage_list

				# Place multiple trees spread across the tile
				for _i in range(trees_per_tile):
					var foliage_type = filtered_list[randi() % filtered_list.size()]

					# Random position within tile with margin from edges
					var margin = tile_size * 0.05  # 5% margin for 100m tiles
					var local_x = randf_range(margin, tile_size - margin)
					var local_z = randf_range(margin, tile_size - margin)

					var world_x = x * tile_size + local_x
					var world_z = y * tile_size + local_z

					# Place on actual terrain mesh surface (raycast); skip if too steep (same slope notion as shader)
					var surface = _get_terrain_surface_at(world_x, world_z)
					var pos: Vector3
					if surface.is_empty():
						var height = _get_interpolated_height(world_x, world_z, grid_size, tile_size)
						if height < WATER_LEVEL + FOLIAGE_MIN_HEIGHT_ABOVE_WATER:
							continue
						pos = Vector3(world_x, height, world_z)
					else:
						var pos_val: Vector3 = surface.position
						if pos_val.y < WATER_LEVEL + FOLIAGE_MIN_HEIGHT_ABOVE_WATER:
							continue
						var slope = _slope_from_normal(surface.normal)
						if slope > FOLIAGE_MAX_SLOPE:
							continue
						pos = pos_val
					var size_scale = randf_range(0.7, 1.3)
					var foliage_obj = _create_placeholder_foliage(foliage_type, pos, size_scale, deciduous_foliage_materials, coniferous_foliage_materials)
					if foliage_obj:
						foliage_container.add_child(foliage_obj)
						placed += 1

				# Farmland: place 2-5 Quaternius crop models (Wheat, Corn) for visibility
				if terrain_type == Tiles.Farmland.Id:
					var crops_count = randi_range(2, 5)
					var margin = tile_size * 0.05
					for _c in range(crops_count):
						var local_x = randf_range(margin, tile_size - margin)
						var local_z = randf_range(margin, tile_size - margin)
						var world_x = x * tile_size + local_x
						var world_z = y * tile_size + local_z
						var surface = _get_terrain_surface_at(world_x, world_z)
						var pos: Vector3
						if surface.is_empty():
							var height = _get_interpolated_height(world_x, world_z, grid_size, tile_size)
							if height < WATER_LEVEL + FOLIAGE_MIN_HEIGHT_ABOVE_WATER:
								continue
							pos = Vector3(world_x, height, world_z)
						else:
							var pos_val: Vector3 = surface.position
							if pos_val.y < WATER_LEVEL + FOLIAGE_MIN_HEIGHT_ABOVE_WATER:
								continue
							if _slope_from_normal(surface.normal) > FOLIAGE_MAX_SLOPE:
								continue
							pos = pos_val
						var scene_name = _QUATERNIUS_CROP_SCENES[randi() % _QUATERNIUS_CROP_SCENES.size()]
						var crop_obj = _instantiate_quaternius_decoration(scene_name, pos, randf_range(0.7, 1.3))
						if crop_obj:
							foliage_container.add_child(crop_obj)
							placed += 1

			# --- Random Quaternius scatter on every land tile (rocks, grass, bushes, etc.) ---
			var num_scatter = randi_range(QUATERNIUS_RANDOM_PER_TILE_MIN, QUATERNIUS_RANDOM_PER_TILE_MAX)
			for _k in range(num_scatter):
				var margin = tile_size * 0.05
				var local_x = randf_range(margin, tile_size - margin)
				var local_z = randf_range(margin, tile_size - margin)
				var world_x = x * tile_size + local_x
				var world_z = y * tile_size + local_z
				var surface = _get_terrain_surface_at(world_x, world_z)
				var pos: Vector3
				if surface.is_empty():
					var height = _get_interpolated_height(world_x, world_z, grid_size, tile_size)
					if height < WATER_LEVEL + FOLIAGE_MIN_HEIGHT_ABOVE_WATER:
						continue
					pos = Vector3(world_x, height, world_z)
				else:
					var pos_val: Vector3 = surface.position
					if pos_val.y < WATER_LEVEL + FOLIAGE_MIN_HEIGHT_ABOVE_WATER:
						continue
					if _slope_from_normal(surface.normal) > FOLIAGE_MAX_SLOPE:
						continue
					pos = pos_val
				var scene_name = _QUATERNIUS_OTHER_SCENES[randi() % _QUATERNIUS_OTHER_SCENES.size()]
				var scatter_obj = _instantiate_quaternius_decoration(scene_name, pos, randf_range(0.7, 1.3))
				if scatter_obj:
					foliage_container.add_child(scatter_obj)
					placed += 1

	# Debug: count forest tiles
	var forest_counts = {Tiles.SoftWoodForest.Id: 0, Tiles.HardWoodForest.Id: 0}
	for fx in range(grid_size):
		for fy in range(grid_size):
			var t = world_grid.get_terrain_at(Vector2i(fx, fy))
			if t in forest_counts:
				forest_counts[t] += 1
	print("TerrainRenderer: Forest tiles - barskog: %d, eikeskog: %d" % [forest_counts[Tiles.SoftWoodForest.Id], forest_counts[Tiles.HardWoodForest.Id]])
	print("TerrainRenderer: Placed %d foliage objects" % placed)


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
	# Game starts in spring; init foliage with spring colors (season_index 1)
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


func _instantiate_quaternius_decoration(scene_name: String, pos: Vector3, size_scale: float) -> Node3D:
	"""Place a random scatter object (rock, grass, bush, etc.) - no season color."""
	var path = QUATERNIUS_FBX_BASE.path_join(scene_name)
	var scene = load(path) as PackedScene
	if not scene:
		return null
	var instance = scene.instantiate()
	instance.position = pos
	instance.rotation.y = randf() * TAU
	var total_scale: float = size_scale * QUATERNIUS_DECORATION_SCALE
	instance.scale = Vector3(total_scale, total_scale, total_scale)
	return instance


func _create_quaternius_tree(scene_name: String, pos: Vector3, size_scale: float, rotation_y: float, materials_out: Array, is_deciduous: bool) -> Node3D:
	var path = QUATERNIUS_FBX_BASE.path_join(scene_name)
	var scene = load(path) as PackedScene
	if not scene:
		push_warning("TerrainRenderer: Could not load tree: %s" % path)
		return null
	var instance = scene.instantiate()
	instance.position = pos
	instance.rotation.y = rotation_y
	var total_scale: float = size_scale * QUATERNIUS_TREE_SCALE
	instance.scale = Vector3(total_scale, total_scale, total_scale)
	_apply_foliage_season_to_instance(instance, is_deciduous, materials_out)
	return instance


func _create_placeholder_foliage(foliage_type: String, pos: Vector3, size_scale: float, deciduous_mats: Array, coniferous_mats: Array) -> Node3D:
	var rotation_y = randf() * TAU

	match foliage_type:
		"oak_tree", "ash_tree", "birch_tree":
			var scene_name = _QUATERNIUS_DECIDUOUS_SCENES[randi() % _QUATERNIUS_DECIDUOUS_SCENES.size()]
			return _create_quaternius_tree(scene_name, pos, size_scale, rotation_y, deciduous_mats, true)
		
		"pine_tree", "spruce_tree":
			var scene_name = _QUATERNIUS_CONIFEROUS_SCENES[randi() % _QUATERNIUS_CONIFEROUS_SCENES.size()]
			return _create_quaternius_tree(scene_name, pos, size_scale, rotation_y, coniferous_mats, false)
		
		"rocks", "boulders":
			var scene_name = _QUATERNIUS_ROCK_SCENES[randi() % _QUATERNIUS_ROCK_SCENES.size()]
			return _instantiate_quaternius_decoration(scene_name, pos, size_scale)
		
		"grass_tufts":
			var scene_name = _QUATERNIUS_GRASS_SCENES[randi() % _QUATERNIUS_GRASS_SCENES.size()]
			return _instantiate_quaternius_decoration(scene_name, pos, size_scale)
		"flowers":
			return _instantiate_quaternius_decoration(_QUATERNIUS_FLOWERS_SCENE, pos, size_scale)
		"reeds", "undergrowth":
			# Reeds/undergrowth: use grass or plant from FBX pack
			var pick = randi() % 2
			var scene_name: String = _QUATERNIUS_GRASS_SCENES[randi() % _QUATERNIUS_GRASS_SCENES.size()] if pick == 0 else _QUATERNIUS_PLANT_SCENES[randi() % _QUATERNIUS_PLANT_SCENES.size()]
			return _instantiate_quaternius_decoration(scene_name, pos, size_scale)
		
		"dead_tree", "stumps":
			var scene_name = _QUATERNIUS_DEAD_TREE_STUMP_SCENES[randi() % _QUATERNIUS_DEAD_TREE_STUMP_SCENES.size()]
			return _instantiate_quaternius_decoration(scene_name, pos, size_scale)
		
		_:
			# Unknown foliage type - skip
			return null
