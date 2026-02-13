class_name TerrainRenderer
extends Node3D
## Generates 3D terrain mesh from WorldGrid

@export var world_grid_path: NodePath = NodePath("../WorldGrid")

var world_grid: WorldGrid

# Terrain mesh
var terrain_mesh_instance: MeshInstance3D
var water_mesh_instance: MeshInstance3D
# Visual-only ocean expanse beyond playable map (ships "disappear" into it)
var ocean_expanse_mesh_instance: MeshInstance3D

# Foliage container and lists for season updates
var foliage_container: Node3D
var deciduous_foliage: Array[MeshInstance3D] = []
var coniferous_foliage: Array[MeshInstance3D] = []
var farmland_crops: Array[MeshInstance3D] = []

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

	deciduous_foliage.clear()
	coniferous_foliage.clear()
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
	deciduous_foliage.clear()
	coniferous_foliage.clear()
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
	add_child(ocean_expanse_mesh_instance)
	print("  Water mesh: %.2fs" % ((Time.get_ticks_msec() - t2) / 1000.0))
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
		for i in range(deciduous_foliage.size()):
			if i < target_deciduous_colors.size() and deciduous_foliage[i].material_override is StandardMaterial3D:
				(deciduous_foliage[i].material_override as StandardMaterial3D).albedo_color = target_deciduous_colors[i]
		for i in range(coniferous_foliage.size()):
			if i < target_coniferous_colors.size() and coniferous_foliage[i].material_override is StandardMaterial3D:
				(coniferous_foliage[i].material_override as StandardMaterial3D).albedo_color = target_coniferous_colors[i]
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
	for i in range(deciduous_foliage.size()):
		if deciduous_foliage[i].material_override is StandardMaterial3D:
			start_deciduous.append((deciduous_foliage[i].material_override as StandardMaterial3D).albedo_color)
		else:
			start_deciduous.append(target_deciduous_colors[i] if i < target_deciduous_colors.size() else Color(0.18, 0.32, 0.18))
	var start_coniferous: Array[Color] = []
	for i in range(coniferous_foliage.size()):
		if coniferous_foliage[i].material_override is StandardMaterial3D:
			start_coniferous.append((coniferous_foliage[i].material_override as StandardMaterial3D).albedo_color)
		else:
			start_coniferous.append(target_coniferous_colors[i] if i < target_coniferous_colors.size() else Color(0.12, 0.24, 0.14))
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
		for i in range(deciduous_foliage.size()):
			if i < start_deciduous.size() and i < target_deciduous_colors.size() and deciduous_foliage[i].material_override is StandardMaterial3D:
				(deciduous_foliage[i].material_override as StandardMaterial3D).albedo_color = start_deciduous[i].lerp(target_deciduous_colors[i], t)
		for i in range(coniferous_foliage.size()):
			if i < start_coniferous.size() and i < target_coniferous_colors.size() and coniferous_foliage[i].material_override is StandardMaterial3D:
				(coniferous_foliage[i].material_override as StandardMaterial3D).albedo_color = start_coniferous[i].lerp(target_coniferous_colors[i], t)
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
			for i in range(deciduous_foliage.size()):
				autumn_colors.append(_AUTUMN_DECIDUOUS_PALETTE[i % _AUTUMN_DECIDUOUS_PALETTE.size()])
			return autumn_colors
		_: single = Color(0.18, 0.32, 0.18)
	var out: Array[Color] = []
	for _i in range(deciduous_foliage.size()):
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
			for i in range(coniferous_foliage.size()):
				out.append(_AUTUMN_CONIFEROUS_PALETTE[i % _AUTUMN_CONIFEROUS_PALETTE.size()])
			return out
		_: single = Color(0.12, 0.24, 0.14)
	var out: Array[Color] = []
	for _i in range(coniferous_foliage.size()):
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


func _lerp_terrain_colors(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	return {
		"beach_color": (a.beach_color as Color).lerp(b.beach_color as Color, t),
		"bog_color": (a.bog_color as Color).lerp(b.bog_color as Color, t),
		"grass_color": (a.grass_color as Color).lerp(b.grass_color as Color, t),
		"forest_color": (a.forest_color as Color).lerp(b.forest_color as Color, t),
		"rock_color": (a.rock_color as Color).lerp(b.rock_color as Color, t),
		"snow_color": (a.snow_color as Color).lerp(b.snow_color as Color, t),
		"farmland_color": (a.farmland_color as Color).lerp(b.farmland_color as Color, t)
	}


func _lerp_water_colors(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	return {
		"deep_color": (a.deep_color as Color).lerp(b.deep_color as Color, t),
		"mid_color": (a.mid_color as Color).lerp(b.mid_color as Color, t),
		"shallow_color": (a.shallow_color as Color).lerp(b.shallow_color as Color, t),
		"foam_color": (a.foam_color as Color).lerp(b.foam_color as Color, t)
	}


func _set_terrain_colors(mat: ShaderMaterial, colors: Dictionary) -> void:
	for key in colors:
		mat.set_shader_parameter(key, colors[key])


func _set_water_colors(mat: ShaderMaterial, colors: Dictionary) -> void:
	for key in colors:
		mat.set_shader_parameter(key, colors[key])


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
		shader_mat.set_shader_parameter("rock_color", Color(0.38, 0.36, 0.33))
		shader_mat.set_shader_parameter("snow_color", Color(0.95, 0.97, 1.0))
		shader_mat.set_shader_parameter("farmland_color", Color(0.45, 0.35, 0.25))  # Vår/plowed default
		
		shader_mat.set_shader_parameter("beach_height", 5.0)   # Sand up to 5m
		shader_mat.set_shader_parameter("bog_height", 18.0)    # Bog zone 5-18m (flat areas)
		shader_mat.set_shader_parameter("grass_height", 25.0)  # Grass up to 25m
		shader_mat.set_shader_parameter("forest_height", 80.0) # Forest up to 80m
		shader_mat.set_shader_parameter("rock_height", 115.0)  # Rock band; snow above (mountains ~65-130m)
		
		shader_mat.set_shader_parameter("detail_scale", 0.08)
		shader_mat.set_shader_parameter("detail_strength", 0.25)
		shader_mat.set_shader_parameter("slope_rock_threshold", 0.65)
		shader_mat.set_shader_parameter("bog_flatness_threshold", 0.12)  # Bog only on flat terrain
		# Map edge fade: blend seabed into horizon (match WorldEnvironment ground_horizon_color)
		shader_mat.set_shader_parameter("world_size", grid_size * tile_size)
		shader_mat.set_shader_parameter("edge_fade_world", 64.0)  # ~2 tiles: only outer sea ring fades
		shader_mat.set_shader_parameter("horizon_blend_color", Color(0.22, 0.38, 0.52))
		
		mesh_instance.material_override = shader_mat
		print("TerrainRenderer: Using terrain shader with height-based texturing")
	else:
		# Fallback to standard material with vertex colors
		var mat = StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 0.85
		mesh_instance.material_override = mat
		print("TerrainRenderer: Using fallback vertex color material")
	
	# Add collision for raycasting
	mesh_instance.create_trimesh_collision()
	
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


## Visual-only ocean beyond the playable map. Same center; extends to horizon. Deep/dangerous look so ships "disappear into the mist".
func _create_ocean_expanse_mesh() -> MeshInstance3D:
	var grid_size = world_grid.grid_size
	var tile_size = world_grid.TILE_SIZE
	var world_size = grid_size * tile_size
	
	const OCEAN_EXPANSE_SIZE: float = 5000.0  # World units; not part of gameplay
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "OceanExpanse"
	
	var plane_mesh = PlaneMesh.new()
	plane_mesh.size = Vector2(OCEAN_EXPANSE_SIZE, OCEAN_EXPANSE_SIZE)
	plane_mesh.subdivide_width = 150
	plane_mesh.subdivide_depth = 150
	
	mesh_instance.mesh = plane_mesh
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
		shader_mat.set_shader_parameter("wave_speed", 0.25)
		shader_mat.set_shader_parameter("wave_height", 0.35)
		shader_mat.set_shader_parameter("wave_frequency", 0.008)
		shader_mat.set_shader_parameter("ripple_speed", 0.6)
		shader_mat.set_shader_parameter("ripple_scale", 0.04)
		shader_mat.set_shader_parameter("ripple_frequency", 0.05)
		shader_mat.set_shader_parameter("foam_amount", 0.04)
		shader_mat.set_shader_parameter("foam_sharpness", 4.0)
		shader_mat.set_shader_parameter("metallic", 0.15)
		shader_mat.set_shader_parameter("roughness", 0.25)
		shader_mat.set_shader_parameter("sun_direction", Vector3(0.5, 0.707, 0.5))
		shader_mat.set_shader_parameter("sun_intensity", 0.1)
		# Edge fade: water fades to invisible toward horizon (vanish into nothing)
		shader_mat.set_shader_parameter("fade_center", Vector2(world_size / 2.0, world_size / 2.0))
		shader_mat.set_shader_parameter("fade_inner_radius", 2000.0)
		shader_mat.set_shader_parameter("fade_outer_radius", OCEAN_EXPANSE_SIZE / 2.0)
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
	var space_state = get_world_3d().direct_space_state
	var from = Vector3(world_x, FOLIAGE_RAY_ORIGIN_HEIGHT, world_z)
	var to = Vector3(world_x, FOLIAGE_RAY_END_HEIGHT, world_z)
	var query = PhysicsRayQueryParameters3D.create(from, to)
	var result = space_state.intersect_ray(query)
	if result and result.has("position"):
		return (result.position as Vector3).y
	return -INF


func _place_foliage() -> void:
	# Place trees and objects for each tile
	# Each tile is 32x32m (~0.1 hektar) - reference: vestlandsk kystlandskap
	var grid_size = world_grid.grid_size
	var tile_size = world_grid.TILE_SIZE
	var placed = 0
	
	for x in range(grid_size):
		for y in range(grid_size):
			
			var terrain_type = world_grid.get_terrain_at(Vector2i(x, y))
			# Never place foliage on water tiles
			if terrain_type in [Tiles.DeepSea.Id, Tiles.Coast.Id]:
				continue
			var tile_type = Tiles.get_by_id(terrain_type)
			if not tile_type:
				continue
			var foliage_list = tile_type.Foliage
			var density = tile_type.FoliageDensity
			
			if foliage_list.is_empty() or density <= 0:
				continue
			
			# Determine number of trees for this tile (halved for load performance)
			# 32x32m tile = ~0.1 hektar
			var trees_per_tile: int = 0
			if terrain_type in [Tiles.HardWoodForest.Id, Tiles.SoftWoodForest.Id]:
				# Forest: 5-10 trees per tile (was 10-20)
				trees_per_tile = randi_range(5, 10)
			elif terrain_type in [Tiles.Meadow.Id, Tiles.Clearing.Id]:
				trees_per_tile = randi_range(0, 2)
			elif terrain_type == Tiles.Farmland.Id:
				trees_per_tile = randi_range(0, 1)
			elif terrain_type == Tiles.Bog.Id:
				trees_per_tile = randi_range(1, 3)
			elif terrain_type == Tiles.Mountain.Id:
				trees_per_tile = randi_range(0, 2)
			else:
				if randf() < density:
					trees_per_tile = randi_range(0, 2)
			
			# Filter foliage list to only include trees for forest tiles
			var tree_types: Array = ["oak_tree", "ash_tree", "birch_tree", "pine_tree", "spruce_tree"]
			var filtered_list: Array = []
			
			if terrain_type in [Tiles.HardWoodForest.Id, Tiles.SoftWoodForest.Id]:
				# For forests, only place actual trees
				for f in foliage_list:
					var f_str = str(f)
					if tree_types.has(f_str):
						filtered_list.append(f_str)
				if filtered_list.is_empty():
					# Fallback based on forest type - use defaults
					match terrain_type:
						Tiles.SoftWoodForest.Id:
							filtered_list = ["pine_tree", "spruce_tree"]
						Tiles.HardWoodForest.Id:
							filtered_list = ["oak_tree", "ash_tree"]
						_:
							filtered_list = ["pine_tree"]
			else:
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
				
				# Place on actual terrain mesh surface (raycast) so vegetation does not float
				var height = _get_terrain_surface_height_at(world_x, world_z)
				if is_inf(height) and height < 0:
					height = _get_interpolated_height(world_x, world_z, grid_size, tile_size)
				# Skip if terrain surface is at or below water level (smooth mesh can dip into water near coast)
				if height < WATER_LEVEL + FOLIAGE_MIN_HEIGHT_ABOVE_WATER:
					continue
				
				var pos = Vector3(world_x, height, world_z)
				
				# Random size variation (0.7 to 1.3 scale for more natural look)
				var size_scale = randf_range(0.7, 1.3)
				
				var foliage_obj = _create_placeholder_foliage(foliage_type, pos, size_scale)
				if foliage_obj:
					foliage_container.add_child(foliage_obj)
					if foliage_obj is MeshInstance3D:
						if foliage_type in ["oak_tree", "ash_tree", "birch_tree"]:
							deciduous_foliage.append(foliage_obj as MeshInstance3D)
						elif foliage_type in ["pine_tree", "spruce_tree"]:
							coniferous_foliage.append(foliage_obj as MeshInstance3D)
					placed += 1
			
			# Farmland: place 2-5 simple crop meshes (grain stalks) for visibility
			if terrain_type == Tiles.Farmland.Id:
				var crops_count = randi_range(2, 5)
				var margin = tile_size * 0.05
				for _c in range(crops_count):
					var local_x = randf_range(margin, tile_size - margin)
					var local_z = randf_range(margin, tile_size - margin)
					var world_x = x * tile_size + local_x
					var world_z = y * tile_size + local_z
					var height = _get_terrain_surface_height_at(world_x, world_z)
					if is_inf(height) and height < 0:
						height = _get_interpolated_height(world_x, world_z, grid_size, tile_size)
					if height < WATER_LEVEL + FOLIAGE_MIN_HEIGHT_ABOVE_WATER:
						continue
					var pos = Vector3(world_x, height, world_z)
					var crop_mesh = _create_crop_mesh(pos)
					if crop_mesh:
						foliage_container.add_child(crop_mesh)
						farmland_crops.append(crop_mesh)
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


func _create_crop_mesh(pos: Vector3) -> MeshInstance3D:
	# Simple grain/crop representation: thin box (stalk cluster), season color set in apply_season
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.position = pos
	mesh_instance.rotation.y = randf() * TAU
	var box = BoxMesh.new()
	box.size = Vector3(2.0, 1.2, 0.4)  # Small stalk cluster
	mesh_instance.mesh = box
	var mat = StandardMaterial3D.new()
	mat.albedo_color = _get_farmland_crop_season_color(2)  # Default summer green; apply_season will set
	mat.roughness = 0.9
	mesh_instance.material_override = mat
	return mesh_instance


func _create_placeholder_foliage(foliage_type: String, pos: Vector3, size_scale: float = 1.0) -> Node3D:
	# Apply random rotation for variety
	var rotation_y = randf() * TAU
	
	match foliage_type:
		"oak_tree", "ash_tree", "birch_tree":
			# Deciduous tree - single mesh
			var mesh_instance = MeshInstance3D.new()
			mesh_instance.position = pos
			mesh_instance.rotation.y = rotation_y
			
			var capsule = CapsuleMesh.new()
			capsule.radius = 2.5 * size_scale
			capsule.height = 10.0 * size_scale
			mesh_instance.mesh = capsule
			mesh_instance.position.y += 5.0 * size_scale
			
			var mat = StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			var color_var = randf_range(-0.05, 0.05)
			mat.albedo_color = Color(0.18 + color_var, 0.32 + color_var, 0.18 + color_var)  # Løvtre
			mesh_instance.material_override = mat
			return mesh_instance
		
		"pine_tree", "spruce_tree":
			# Norwegian pine tree with trunk and needle crown
			return _create_pine_tree(pos, size_scale, rotation_y)
		
		"rocks", "boulders":
			# Rock - scaled
			var mesh_instance = MeshInstance3D.new()
			mesh_instance.position = pos
			mesh_instance.rotation.y = rotation_y
			
			var box = BoxMesh.new()
			var base_size = Vector3(2.0 + randf() * 2, 1.5 + randf(), 2.0 + randf() * 2)
			box.size = base_size * size_scale
			mesh_instance.mesh = box
			mesh_instance.position.y += 0.75 * size_scale
			
			var mat = StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = Color(0.45, 0.44, 0.42)  # Grå stein
			mesh_instance.material_override = mat
			return mesh_instance
		
		"reeds", "grass_tufts", "flowers", "undergrowth":
			# Small vegetation - skip for now
			return null
		
		"dead_tree", "stumps":
			# Dead tree - scaled
			var mesh_instance = MeshInstance3D.new()
			mesh_instance.position = pos
			mesh_instance.rotation.y = rotation_y
			
			var cylinder = CylinderMesh.new()
			cylinder.top_radius = 0.4 * size_scale
			cylinder.bottom_radius = 0.6 * size_scale
			cylinder.height = 4.0 * size_scale
			mesh_instance.mesh = cylinder
			mesh_instance.position.y += 2.0 * size_scale
			
			var mat = StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.albedo_color = Color(0.36, 0.32, 0.26)  # Brun busk
			mesh_instance.material_override = mat
			return mesh_instance
		
		_:
			# Unknown foliage type - skip
			return null


func _create_pine_tree(pos: Vector3, size_scale: float, rotation_y: float) -> Node3D:
	# Simplified pine tree - single mesh for better performance
	# Still visually distinct: cone crown on cylinder trunk
	
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.position = pos
	mesh_instance.rotation.y = rotation_y
	
	var trunk_height = 6.0 * size_scale
	var crown_height = 8.0 * size_scale
	
	# Use cone for the whole tree (crown-focused look)
	var cone = CylinderMesh.new()
	cone.top_radius = 0.2 * size_scale
	cone.bottom_radius = 3.0 * size_scale
	cone.height = crown_height
	mesh_instance.mesh = cone
	# Add tree height offset to terrain height (pos.y already contains terrain height)
	mesh_instance.position.y = pos.y + trunk_height + crown_height * 0.5
	
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var color_var = randf_range(-0.03, 0.03)
	mat.albedo_color = Color(0.12 + color_var, 0.24 + color_var, 0.14 + color_var)  # Bartre
	mesh_instance.material_override = mat
	
	return mesh_instance
