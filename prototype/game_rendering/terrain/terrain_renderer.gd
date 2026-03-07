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

# Foliage container; details (trees, scatter) and season material lists live in TerrainDetails
var foliage_container: Node3D
var terrain_details: TerrainDetails

# Height offset so mesh mean matches tile mean (computed once per terrain generation)
var _height_offset: float = 0.0

# Micro-noise for organic surface detail
var _surface_noise: FastNoiseLite = null

# Constants
const WATER_LEVEL: float = 0.0
const TERRAIN_TRANSITION_MARGIN: float = 0.1  # Terrace model: 10% of tile at each edge is transition zone; 80% center is flat
## Below this max neighbor height diff (m): use bilinear (smooth slope, no flat center). Above TERRAIN_TERRACE_HEIGHT_THRESHOLD: terrace.
const TERRAIN_SMOOTH_HEIGHT_THRESHOLD: float = 1.0
## At or above this max neighbor height diff (m): use terrace (10%+80%+10%). Between the two thresholds: use terrace.
const TERRAIN_TERRACE_HEIGHT_THRESHOLD: float = 4.0
## Post-pass: Laplacian smoothing over vertex height grid. Iterations and blend strength (0=no smooth, 1=full average).
const TERRAIN_MESH_SMOOTH_ITERATIONS: int = 2
const TERRAIN_MESH_SMOOTH_STRENGTH: float = 0.45
## Surface micro-noise added after smoothing to break up the perfectly flat terraces.
const TERRAIN_SURFACE_NOISE_AMPLITUDE: float = 0.8   # metres; max bump height
const TERRAIN_SURFACE_NOISE_FREQUENCY: float = 0.055 # 1/period; ~18m wavelength
const TERRAIN_SURFACE_NOISE_MIN_HEIGHT: float = 1.8  # below this (near water) noise fades to 0
const SEASON_TRANSITION_DURATION: float = 2.0
# Raycast onto terrain mesh (e.g. for foliage placement and surface queries)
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
	terrain_details = TerrainDetails.new()
	terrain_details.name = "TerrainDetails"
	add_child(terrain_details)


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

	if terrain_details:
		terrain_details.clear_foliage_tracking()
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
	# Progress range 40-90: clear(40), terrain mesh(42-50), water(52), foliage(55-88), done(90)
	if progress_callback.is_valid():
		progress_callback.call(40, "Rydder terreng...")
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
	if terrain_details:
		terrain_details.clear_foliage_tracking()
	for child in foliage_container.get_children():
		child.queue_free()
	
	# Wait a frame for cleanup
	await get_tree().process_frame
	
	if progress_callback.is_valid():
		progress_callback.call(42, "Bygger terrengmesh...")
	# Preserve mean height: offset so mesh average matches tile grid average
	_height_offset = _compute_height_offset()
	# Initialize surface micro-noise (seeded from world so it's reproducible)
	_surface_noise = FastNoiseLite.new()
	_surface_noise.noise_type = FastNoiseLite.TYPE_PERLIN
	_surface_noise.frequency = TERRAIN_SURFACE_NOISE_FREQUENCY
	_surface_noise.seed = world_grid.world_seed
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
			progress_callback.call(90, "Landskap ferdig")
		var total_time = (Time.get_ticks_msec() - start_time) / 1000.0
		print("TerrainRenderer: Complete in %.2fs (no foliage)" % total_time)
		return
	
	if progress_callback.is_valid():
		progress_callback.call(55, "Plasserer trær og vegetasjon...")
	
	# Place foliage (trees, scatter) via TerrainDetails - reports 0..1, we map to 55-88%
	var foliage_progress := func(fol_progress: float) -> void:
		if progress_callback.is_valid():
			var pct := 55.0 + fol_progress * 33.0  # 55-88%
			progress_callback.call(pct, "Plasserer trær og vegetasjon...")
	
	var t3 = Time.get_ticks_msec()
	if terrain_details:
		await terrain_details.place_foliage(self, world_grid, foliage_container, foliage_progress)
	print("  Foliage: %.2fs" % ((Time.get_ticks_msec() - t3) / 1000.0))
	if progress_callback.is_valid():
		progress_callback.call(90, "Landskap ferdig")
	
	var total_time = (Time.get_ticks_msec() - start_time) / 1000.0
	print("TerrainRenderer: Complete in %.2fs with %d foliage objects" % [total_time, foliage_container.get_child_count()])


## Apply season visuals; animate over SEASON_TRANSITION_DURATION if animate is true (e.g. on advance_turn).
## When called right after terrain generation, use animate = false for instant apply.
func apply_season(season_index: int, animate: bool = true) -> void:
	season_index = clampi(season_index, 0, 3)
	if not terrain_mesh_instance or not terrain_details:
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
	var target_deciduous_colors = terrain_details.get_deciduous_season_colors(season_index)
	var target_coniferous_colors = terrain_details.get_coniferous_season_colors(season_index)
	var target_crop_color = terrain_details.get_farmland_crop_season_color(season_index)
	var deciduous_mats = terrain_details.deciduous_foliage_materials
	var coniferous_mats = terrain_details.coniferous_foliage_materials
	var crops = terrain_details.farmland_crops
	if not animate:
		_set_terrain_colors(terrain_mat, target_terrain)
		if water_mat and water_mat.shader:
			_set_water_colors(water_mat, target_water)
		for i in range(deciduous_mats.size()):
			if i < target_deciduous_colors.size():
				deciduous_mats[i].albedo_color = target_deciduous_colors[i]
		for i in range(coniferous_mats.size()):
			if i < target_coniferous_colors.size():
				coniferous_mats[i].albedo_color = target_coniferous_colors[i]
		for crop in crops:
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
	for i in range(deciduous_mats.size()):
		start_deciduous.append(deciduous_mats[i].albedo_color)
	var start_coniferous: Array[Color] = []
	for i in range(coniferous_mats.size()):
		start_coniferous.append(coniferous_mats[i].albedo_color)
	var start_crop_colors: Array[Color] = []
	for crop in crops:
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
		for i in range(deciduous_mats.size()):
			if i < start_deciduous.size() and i < target_deciduous_colors.size():
				deciduous_mats[i].albedo_color = start_deciduous[i].lerp(target_deciduous_colors[i], t)
		for i in range(coniferous_mats.size()):
			if i < start_coniferous.size() and i < target_coniferous_colors.size():
				coniferous_mats[i].albedo_color = start_coniferous[i].lerp(target_coniferous_colors[i], t)
		for i in range(crops.size()):
			if i < start_crop_colors.size() and crops[i].material_override is StandardMaterial3D:
				(crops[i].material_override as StandardMaterial3D).albedo_color = start_crop_colors[i].lerp(target_crop_color, t)
	, 0.0, 1.0, SEASON_TRANSITION_DURATION)


func _get_terrain_season_colors(season_index: int) -> Dictionary:
	# winter=0, spring=1, summer=2, autumn=3. Multi-tone grass/rock lerped per season.
	match season_index:
		0:  # winter - pale / snow tint
			return {
				"beach_color": Color(0.6, 0.58, 0.52),
				"bog_color": Color(0.35, 0.35, 0.4),
				"grass_color": Color(0.9, 0.92, 0.95),
				"grass_moss": Color(0.88, 0.90, 0.92),
				"grass_yellow_green": Color(0.9, 0.92, 0.94),
				"grass_straw": Color(0.88, 0.88, 0.9),
				"grass_heather": Color(0.88, 0.90, 0.92),
				"grass_bilberry": Color(0.86, 0.88, 0.92),
				"rock_color": Color(0.5, 0.5, 0.52),
				"rock_light": Color(0.7, 0.7, 0.72),
				"rock_rust": Color(0.55, 0.52, 0.52),
				"rock_moss": Color(0.52, 0.54, 0.55),
				"forest_color": Color(0.85, 0.88, 0.9),
				"snow_color": Color(0.95, 0.97, 1.0),
				"farmland_color": Color(0.95, 0.97, 1.0)
			}
		1:  # spring - lighter greens
			return {
				"beach_color": Color(0.72, 0.68, 0.52),
				"bog_color": Color(0.45, 0.4, 0.3),
				"grass_color": Color(0.4, 0.55, 0.28),
				"grass_moss": Color(0.35, 0.48, 0.28),
				"grass_yellow_green": Color(0.48, 0.55, 0.26),
				"grass_straw": Color(0.52, 0.52, 0.32),
				"grass_heather": Color(0.38, 0.45, 0.28),
				"grass_bilberry": Color(0.32, 0.42, 0.30),
				"rock_color": Color(0.38, 0.36, 0.33),
				"rock_light": Color(0.52, 0.50, 0.48),
				"rock_rust": Color(0.42, 0.35, 0.32),
				"rock_moss": Color(0.38, 0.42, 0.38),
				"forest_color": Color(0.25, 0.4, 0.22),
				"snow_color": Color(0.92, 0.95, 0.98),
				"farmland_color": Color(0.45, 0.35, 0.25)
			}
		2:  # summer - full greens and rock variety
			return {
				"beach_color": Color(0.76, 0.70, 0.50),
				"bog_color": Color(0.50, 0.42, 0.28),
				"grass_color": Color(0.28, 0.42, 0.20),
				"grass_moss": Color(0.22, 0.38, 0.20),
				"grass_yellow_green": Color(0.38, 0.48, 0.18),
				"grass_straw": Color(0.52, 0.50, 0.28),
				"grass_heather": Color(0.28, 0.35, 0.22),
				"grass_bilberry": Color(0.20, 0.32, 0.24),
				"rock_color": Color(0.38, 0.36, 0.33),
				"rock_light": Color(0.45, 0.44, 0.42),
				"rock_rust": Color(0.38, 0.28, 0.22),
				"rock_moss": Color(0.28, 0.34, 0.26),
				"forest_color": Color(0.15, 0.30, 0.12),
				"snow_color": Color(0.95, 0.97, 1.0),
				"farmland_color": Color(0.35, 0.50, 0.22)
			}
		3:  # autumn - yellow/brown grass, warmer rock
			return {
				"beach_color": Color(0.6, 0.55, 0.45),
				"bog_color": Color(0.42, 0.38, 0.28),
				"grass_color": Color(0.55, 0.48, 0.22),
				"grass_moss": Color(0.48, 0.42, 0.24),
				"grass_yellow_green": Color(0.58, 0.50, 0.22),
				"grass_straw": Color(0.62, 0.52, 0.28),
				"grass_heather": Color(0.52, 0.42, 0.24),
				"grass_bilberry": Color(0.42, 0.38, 0.28),
				"rock_color": Color(0.4, 0.38, 0.35),
				"rock_light": Color(0.48, 0.46, 0.44),
				"rock_rust": Color(0.42, 0.32, 0.26),
				"rock_moss": Color(0.36, 0.38, 0.34),
				"forest_color": Color(0.55, 0.35, 0.15),
				"snow_color": Color(0.92, 0.93, 0.95),
				"farmland_color": Color(0.72, 0.62, 0.22)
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


func _get_current_terrain_colors(mat: ShaderMaterial) -> Dictionary:
	return {
		"beach_color": mat.get_shader_parameter("beach_color"),
		"bog_color": mat.get_shader_parameter("bog_color"),
		"grass_color": mat.get_shader_parameter("grass_color"),
		"grass_moss": mat.get_shader_parameter("grass_moss"),
		"grass_yellow_green": mat.get_shader_parameter("grass_yellow_green"),
		"grass_straw": mat.get_shader_parameter("grass_straw"),
		"grass_heather": mat.get_shader_parameter("grass_heather"),
		"grass_bilberry": mat.get_shader_parameter("grass_bilberry"),
		"rock_color": mat.get_shader_parameter("rock_color"),
		"rock_light": mat.get_shader_parameter("rock_light"),
		"rock_rust": mat.get_shader_parameter("rock_rust"),
		"rock_moss": mat.get_shader_parameter("rock_moss"),
		"forest_color": mat.get_shader_parameter("forest_color"),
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
	var lerp_key := func(key: String) -> Color:
		return _param_to_color(a.get(key, Color.WHITE)).lerp(_param_to_color(b.get(key, Color.WHITE)), t)
	return {
		"beach_color": lerp_key.call("beach_color"),
		"bog_color": lerp_key.call("bog_color"),
		"grass_color": lerp_key.call("grass_color"),
		"grass_moss": lerp_key.call("grass_moss"),
		"grass_yellow_green": lerp_key.call("grass_yellow_green"),
		"grass_straw": lerp_key.call("grass_straw"),
		"grass_heather": lerp_key.call("grass_heather"),
		"grass_bilberry": lerp_key.call("grass_bilberry"),
		"rock_color": lerp_key.call("rock_color"),
		"rock_light": lerp_key.call("rock_light"),
		"rock_rust": lerp_key.call("rock_rust"),
		"rock_moss": lerp_key.call("rock_moss"),
		"forest_color": lerp_key.call("forest_color"),
		"snow_color": lerp_key.call("snow_color"),
		"farmland_color": lerp_key.call("farmland_color")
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


## Set tile grid overlay on terrain and water. Use for UI toggle or after regenerate.
func set_grid_visible(visible: bool) -> void:
	if terrain_mesh_instance:
		var terrain_mat = terrain_mesh_instance.material_override as ShaderMaterial
		if terrain_mat and terrain_mat.shader:
			terrain_mat.set_shader_parameter("show_grid", visible)
	if water_mesh_instance:
		var water_mat = water_mesh_instance.material_override as ShaderMaterial
		if water_mat and water_mat.shader:
			water_mat.set_shader_parameter("show_grid", visible)
	if ocean_expanse_mesh_instance:
		var ocean_mat = ocean_expanse_mesh_instance.material_override as ShaderMaterial
		if ocean_mat and ocean_mat.shader:
			ocean_mat.set_shader_parameter("show_grid", visible)


## Toggle tile grid overlay on terrain and water. Called by World on T key.
func toggle_grid() -> void:
	var current: bool = false
	if terrain_mesh_instance:
		var terrain_mat = terrain_mesh_instance.material_override as ShaderMaterial
		if terrain_mat and terrain_mat.shader:
			current = terrain_mat.get_shader_parameter("show_grid")
	set_grid_visible(not current)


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
	
	var n = grid_size * SUBDIVISIONS + 1
	var heights: Array = []
	heights.resize(n)
	for vx in range(n):
		heights[vx] = []
		heights[vx].resize(n)
		for vz in range(n):
			var wx = vx * sub_size
			var wz = vz * sub_size
			heights[vx][vz] = _get_interpolated_height(wx, wz, grid_size, tile_size)
	_smooth_terrain_height_grid(heights, n, TERRAIN_MESH_SMOOTH_ITERATIONS, TERRAIN_MESH_SMOOTH_STRENGTH)
	_apply_surface_noise(heights, n, sub_size)
	
	# Generate vertices for each tile with subdivisions (use smoothed height grid)
	for x in range(grid_size):
		for y in range(grid_size):
			var terrain_type = world_grid.get_terrain_at(Vector2i(x, y))
		
			# Color based on terrain type
			# Encode terrain info for shader: Alpha = bog, R = steep quad, G = rocks tile
			var color = _get_terrain_color(terrain_type)
			var is_bog_tile = terrain_type == Tiles.Bog.Id
			color.a = 1.0 if is_bog_tile else 0.0
			color.g = 1.0 if terrain_type == Tiles.Rocks.Id else 0.0  # Shader: is_rocks_tile → force rock/fjell
			
			# Create subdivided mesh within this tile
			for sx in range(SUBDIVISIONS):
				for sy in range(SUBDIVISIONS):
					# Calculate world coordinates for this sub-tile
					var wx0 = x * tile_size + sx * sub_size
					var wy0 = y * tile_size + sy * sub_size
					var wx1 = wx0 + sub_size
					var wy1 = wy0 + sub_size
					var vx0 = x * SUBDIVISIONS + sx
					var vz0 = y * SUBDIVISIONS + sy
					# Heights from smoothed grid
					var h00: float = heights[vx0][vz0]
					var h10: float = heights[vx0 + 1][vz0]
					var h01: float = heights[vx0][vz0 + 1]
					var h11: float = heights[vx0 + 1][vz0 + 1]
					
					# Steep quad: large height diff in sub-tile → shader shall use rock/fjell (COLOR.r = 1)
					var max_h = maxf(maxf(abs(h00 - h10), abs(h00 - h01)), maxf(abs(h10 - h11), abs(h01 - h11)))
					var quad_color = color
					if max_h / sub_size > 0.4:
						quad_color.r = 1.0
					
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
					_add_triangle(surface_tool, p00, p10, p11, quad_color, uv2_00, uv2_10, uv2_11)
					_add_triangle(surface_tool, p00, p11, p01, quad_color, uv2_00, uv2_11, uv2_01)
	
	surface_tool.generate_normals()
	
	var mesh = surface_tool.commit()
	mesh_instance.mesh = mesh
	
	# Try to load terrain shader for enhanced visuals
	var shader = load("res://game_rendering/shaders/terrain.gdshader")
	if shader:
		var shader_mat = ShaderMaterial.new()
		shader_mat.shader = shader
		
		# Set shader parameters for Norwegian terrain
		shader_mat.set_shader_parameter("beach_color", Color(0.76, 0.70, 0.50))
		shader_mat.set_shader_parameter("bog_color", Color(0.50, 0.42, 0.28))  # Brown bog/myr
		shader_mat.set_shader_parameter("grass_color", Color(0.28, 0.42, 0.20))
		shader_mat.set_shader_parameter("grass_moss", Color(0.22, 0.38, 0.20))
		shader_mat.set_shader_parameter("grass_yellow_green", Color(0.38, 0.48, 0.18))
		shader_mat.set_shader_parameter("grass_straw", Color(0.52, 0.50, 0.28))
		shader_mat.set_shader_parameter("grass_heather", Color(0.28, 0.35, 0.22))
		shader_mat.set_shader_parameter("grass_bilberry", Color(0.20, 0.32, 0.24))
		shader_mat.set_shader_parameter("rock_color", Color(0.26, 0.24, 0.22))
		shader_mat.set_shader_parameter("rock_light", Color(0.45, 0.44, 0.42))
		shader_mat.set_shader_parameter("rock_rust", Color(0.38, 0.28, 0.22))
		shader_mat.set_shader_parameter("rock_moss", Color(0.28, 0.34, 0.26))
		shader_mat.set_shader_parameter("forest_color", Color(0.15, 0.30, 0.12))
		shader_mat.set_shader_parameter("farmland_color", Color(0.45, 0.35, 0.25))  # Vår/plowed default
		shader_mat.set_shader_parameter("grass_variation_scale", 0.02)
		shader_mat.set_shader_parameter("rock_variation_scale", 0.03)
		
		shader_mat.set_shader_parameter("water_level", WATER_LEVEL)  # Below = under water (flat→beach, steep→rock)
		shader_mat.set_shader_parameter("beach_band_height", 4.0)  # Height above water over which sand blends to grass
		shader_mat.set_shader_parameter("deep_water_color", Color(0.02, 0.04, 0.12))  # Terrain under water blends to deep dark blue
		shader_mat.set_shader_parameter("deep_water_depth_range", 25.0)  # Depth (m) over which color goes to deep_water_color
		shader_mat.set_shader_parameter("beach_height", 6.0)   # Bog zone lower bound
		shader_mat.set_shader_parameter("bog_height", 18.0)    # Bog zone 5-18m (flat areas)
		
		shader_mat.set_shader_parameter("detail_scale", 0.08)
		shader_mat.set_shader_parameter("detail_strength", 0.25)
		shader_mat.set_shader_parameter("slope_rock_threshold", 0.04)  # Lower so bratte overganger (terrasse) får fjellfarge selv med glatte normals
		shader_mat.set_shader_parameter("slope_rock_blend_width", 0.35)  # Wider = softer grass↔rock transition
		shader_mat.set_shader_parameter("beach_grass_blend_width", 14.0)  # Height range for fuzzy sand↔grass
		shader_mat.set_shader_parameter("beach_transition_noise", 0.6)  # Extra noise for patchy sand/grass
		shader_mat.set_shader_parameter("transition_noise_strength", 0.4)  # Noise to break up sharp boundaries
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


## Laplacian smoothing over vertex height grid. Modifies grid in place using double buffer per iteration.
## n = grid_size * SUBDIVISIONS + 1 (vertex count per axis). Interior only; edges unchanged.
## Adds small organic micro-noise to break up perfectly flat terraces.
## Fades to zero at and below TERRAIN_SURFACE_NOISE_MIN_HEIGHT so the waterline stays clean.
func _apply_surface_noise(heights: Array, n: int, sub_size: float) -> void:
	if not _surface_noise:
		return
	for vx in range(n):
		for vz in range(n):
			var h: float = heights[vx][vz]
			if h <= TERRAIN_SURFACE_NOISE_MIN_HEIGHT:
				continue
			# Fade from 0 at min_height to full at min_height + 4 m
			var fade: float = clampf((h - TERRAIN_SURFACE_NOISE_MIN_HEIGHT) / 4.0, 0.0, 1.0)
			var wx: float = vx * sub_size
			var wz: float = vz * sub_size
			var noise_val: float = _surface_noise.get_noise_2d(wx, wz)
			heights[vx][vz] = h + noise_val * TERRAIN_SURFACE_NOISE_AMPLITUDE * fade


func _smooth_terrain_height_grid(heights: Array, n: int, iterations: int, strength: float) -> void:
	if iterations <= 0 or strength <= 0.0:
		return
	for _iter in range(iterations):
		var next_heights: Array = []
		next_heights.resize(n)
		for vx in range(n):
			next_heights[vx] = []
			next_heights[vx].resize(n)
			for vz in range(n):
				next_heights[vx][vz] = heights[vx][vz]
		for vx in range(1, n - 1):
			for vz in range(1, n - 1):
				var avg = (heights[vx - 1][vz] + heights[vx + 1][vz] + heights[vx][vz - 1] + heights[vx][vz + 1]) / 4.0
				next_heights[vx][vz] = lerp(heights[vx][vz], avg, strength)
		for vx in range(n):
			for vz in range(n):
				heights[vx][vz] = next_heights[vx][vz]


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


## True if the tile at (ix, iy) is water (DeepSea or Coast). Uses clamped indices; invalid pos returns false.
func _is_water_tile(ix: int, iy: int, grid_size: int) -> bool:
	var pos = Vector2i(clampi(ix, 0, grid_size - 1), clampi(iy, 0, grid_size - 1))
	var t = world_grid.get_terrain_at(pos)
	return t == Tiles.DeepSea.Id or t == Tiles.Coast.Id


func _get_height_clamped(tx: int, ty: int, grid_size: int) -> float:
	return world_grid.get_height_at(Vector2i(clampi(tx, 0, grid_size - 1), clampi(ty, 0, grid_size - 1)))


## Max absolute height difference between tile (ix, iy) and its in-bounds neighbors. Used to choose terrace vs smooth slope.
func _get_max_neighbor_height_diff(ix: int, iy: int, grid_size: int) -> float:
	var h_cur = world_grid.get_height_at(Vector2i(ix, iy))
	var max_diff: float = 0.0
	if ix > 0:
		max_diff = maxf(max_diff, abs(h_cur - world_grid.get_height_at(Vector2i(ix - 1, iy))))
	if ix < grid_size - 1:
		max_diff = maxf(max_diff, abs(h_cur - world_grid.get_height_at(Vector2i(ix + 1, iy))))
	if iy > 0:
		max_diff = maxf(max_diff, abs(h_cur - world_grid.get_height_at(Vector2i(ix, iy - 1))))
	if iy < grid_size - 1:
		max_diff = maxf(max_diff, abs(h_cur - world_grid.get_height_at(Vector2i(ix, iy + 1))))
	return max_diff


## Terrace-based height: 80% flat tile center, 10% transition at each edge. No smooth bilinear.
## When max neighbor height diff < TERRAIN_SMOOTH_HEIGHT_THRESHOLD: bilinear (smooth slope, no flat). Otherwise: terrace.
func _get_interpolated_height_raw(world_x: float, world_z: float, grid_size: int, tile_size: float) -> float:
	var tile_x = world_x / tile_size
	var tile_y = world_z / tile_size
	var ix = clamp(int(tile_x), 0, grid_size - 1)
	var iy = clamp(int(tile_y), 0, grid_size - 1)
	var fx = clampf(tile_x - float(ix), 0.0, 1.0)
	var fy = clampf(tile_y - float(iy), 0.0, 1.0)

	var max_diff = _get_max_neighbor_height_diff(ix, iy, grid_size)
	if max_diff < TERRAIN_SMOOTH_HEIGHT_THRESHOLD:
		# Smooth slope: bilinear over tile corners (50%+0%+50%, no flat center)
		var h00 = _get_height_clamped(ix, iy, grid_size)
		var h10 = _get_height_clamped(ix + 1, iy, grid_size)
		var h01 = _get_height_clamped(ix, iy + 1, grid_size)
		var h11 = _get_height_clamped(ix + 1, iy + 1, grid_size)
		var any_water = _is_water_tile(ix, iy, grid_size) or _is_water_tile(ix + 1, iy, grid_size) or _is_water_tile(ix, iy + 1, grid_size) or _is_water_tile(ix + 1, iy + 1, grid_size)
		if any_water:
			return minf(minf(h00, h10), minf(h01, h11))
		return lerp(lerp(h00, h10, fx), lerp(h01, h11, fx), fy)

	var m = TERRAIN_TRANSITION_MARGIN

	# Center terrace: flat at tile height
	if fx >= m and fx <= 1.0 - m and fy >= m and fy <= 1.0 - m:
		return _get_height_clamped(ix, iy, grid_size)

	# Left edge only (no corners)
	if fx < m and fy >= m and fy <= 1.0 - m:
		return lerp(_get_height_clamped(ix - 1, iy, grid_size), _get_height_clamped(ix, iy, grid_size), fx / m)
	# Right edge only
	if fx > 1.0 - m and fy >= m and fy <= 1.0 - m:
		return lerp(_get_height_clamped(ix, iy, grid_size), _get_height_clamped(ix + 1, iy, grid_size), (fx - (1.0 - m)) / m)
	# Bottom edge only
	if fy < m and fx >= m and fx <= 1.0 - m:
		return lerp(_get_height_clamped(ix, iy - 1, grid_size), _get_height_clamped(ix, iy, grid_size), fy / m)
	# Top edge only
	if fy > 1.0 - m and fx >= m and fx <= 1.0 - m:
		return lerp(_get_height_clamped(ix, iy, grid_size), _get_height_clamped(ix, iy + 1, grid_size), (fy - (1.0 - m)) / m)

	# Four corners: 2x2 bilinear in 10% zone; use min of 4 when any tile is water
	var ix0 = ix - 1
	var ix1 = ix
	var iy0 = iy - 1
	var iy1 = iy
	var u = 0.0
	var v = 0.0
	if fx < m and fy < m:
		ix0 = clampi(ix - 1, 0, grid_size - 1)
		ix1 = ix
		iy0 = clampi(iy - 1, 0, grid_size - 1)
		iy1 = iy
		u = fx / m
		v = fy / m
	elif fx > 1.0 - m and fy < m:
		ix0 = ix
		ix1 = clampi(ix + 1, 0, grid_size - 1)
		iy0 = clampi(iy - 1, 0, grid_size - 1)
		iy1 = iy
		u = (fx - (1.0 - m)) / m
		v = fy / m
	elif fx < m and fy > 1.0 - m:
		ix0 = clampi(ix - 1, 0, grid_size - 1)
		ix1 = ix
		iy0 = iy
		iy1 = clampi(iy + 1, 0, grid_size - 1)
		u = fx / m
		v = (fy - (1.0 - m)) / m
	else:
		ix0 = ix
		ix1 = clampi(ix + 1, 0, grid_size - 1)
		iy0 = iy
		iy1 = clampi(iy + 1, 0, grid_size - 1)
		u = (fx - (1.0 - m)) / m
		v = (fy - (1.0 - m)) / m

	var h00 = world_grid.get_height_at(Vector2i(ix0, iy0))
	var h10 = world_grid.get_height_at(Vector2i(ix1, iy0))
	var h01 = world_grid.get_height_at(Vector2i(ix0, iy1))
	var h11 = world_grid.get_height_at(Vector2i(ix1, iy1))
	var any_water = _is_water_tile(ix0, iy0, grid_size) or _is_water_tile(ix1, iy0, grid_size) or _is_water_tile(ix0, iy1, grid_size) or _is_water_tile(ix1, iy1, grid_size)
	if any_water:
		return minf(minf(h00, h10), minf(h01, h11))
	var h0 = lerp(h00, h10, u)
	var h1 = lerp(h01, h11, u)
	return lerp(h0, h1, v)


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
		Tiles.Rocks.Id:
			return Color(0.48, 0.48, 0.46)  # Rocks - grå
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
	
	var shader = load("res://game_rendering/shaders/water.gdshader")
	if shader:
		var shader_mat = ShaderMaterial.new()
		shader_mat.shader = shader
		# Deep, dark, dangerous water – where ships "vanish" into the fog
		shader_mat.set_shader_parameter("water_alpha", 0.78)  # Slightly transparent so seabed/terrain shows through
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
		# Inside map_radius = depth-based transparency; outside = fully opaque
		shader_mat.set_shader_parameter("fade_center", Vector2(world_size / 2.0, world_size / 2.0))
		shader_mat.set_shader_parameter("map_radius", world_size * 0.5)
		shader_mat.set_shader_parameter("depth_fade_near", 50.0)
		shader_mat.set_shader_parameter("depth_fade_far", 1200.0)  # Wide range = smooth transparent -> opaque
		shader_mat.set_shader_parameter("map_edge_blend", 150.0)   # Soft blend at map boundary
		# Depth-based light absorption: shallow=turquoise, deep=blue (depth/screen from engine after opaque pass)
		shader_mat.set_shader_parameter("use_depth_color_tint", true)
		shader_mat.set_shader_parameter("depth_color_consumption", Vector3(7.5, 22.0, 38.0))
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
	var shader = load("res://game_rendering/shaders/water.gdshader")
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


## Returns terrain surface at (world_x, world_z): { "position": Vector3, "normal": Vector3 } or empty if no hit. Used by TerrainDetails for slope/placement.
func get_terrain_surface_at(world_x: float, world_z: float) -> Dictionary:
	return _get_terrain_surface_at(world_x, world_z)


func get_water_level() -> float:
	return WATER_LEVEL


## Internal: terrain surface at (world_x, world_z) via raycast.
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
