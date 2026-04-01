class_name TerrainRenderer
extends Node3D
## Generates 3D terrain mesh from WorldGrid

@export var world_grid_path: NodePath = NodePath("../WorldGrid")
## When true, only terrain and water meshes are generated (no trees, rocks, crops).
@export var skip_foliage: bool = false
## When false, water mesh is not shown (e.g. for terrain-only dev view). Mesh is still created so it can be toggled on.
@export var show_water: bool = true
## Seabed expanse Y (depth). Lower = deeper. Must match terrain skirt deep edge (-100) to avoid a shelf.
@export var seabed_y: float = -100.0

var world_grid: WorldGrid

# Terrain mesh
var terrain_mesh_instance: MeshInstance3D
# Seabed expanse: low-detail land mesh under water, outside tile world (ring around play area)
var seabed_expanse_mesh_instance: MeshInstance3D

# Water rendering (ocean, waves, buoyancy)
var water_renderer: WaterRenderer

# Foliage container; details (trees, scatter) and season material lists live in TerrainDetails
var foliage_container: Node3D
var terrain_details: Node  # TerrainDetails - loaded dynamically to avoid parse-order issues

# Height offset so mesh mean matches tile mean (computed once per terrain generation)
var _height_offset: float = 0.0
# Seabed Y and ocean extent (set by terrain, used by seabed expanse for consistent meeting)
var _seabed_y: float = -100.0
var _ocean_half: float = 2500.0

# Micro-noise for organic surface detail
var _surface_noise: FastNoiseLite = null

# Season transition tween (stored so we can kill it when a new phase starts)
var _season_tween: Tween = null
# Target colors from current/previous tween (used as starting point for next)
var _season_target_terrain: Dictionary = {}
var _season_target_deciduous: Array[Color] = []
var _season_target_coniferous: Array[Color] = []
var _season_target_crop: Color = Color.WHITE
## Phase the current/last season tween was heading to (for snapping Willow + interrupt handling).
var _season_tween_target_phase: int = 0

# Constants
const TERRAIN_TRANSITION_MARGIN: float = 0.25  # Terrace model: 25% of tile at each edge is transition zone; 50% center is flat
## Below this max neighbor height diff (m): use bilinear (smooth slope, no flat center). Above threshold: terrace.
const TERRAIN_SMOOTH_HEIGHT_THRESHOLD: float = 6.0
## Post-pass: Laplacian smoothing over vertex height grid. Iterations and blend strength (0=no smooth, 1=full average).
const TERRAIN_MESH_SMOOTH_ITERATIONS: int = 3
const TERRAIN_MESH_SMOOTH_STRENGTH: float = 0.55
## Surface micro-noise added after smoothing to break up the perfectly flat terraces.
## Two octaves: coarse (large bumps/dips) + fine (small-scale surface roughness).
const TERRAIN_SURFACE_NOISE_AMPLITUDE: float = 2.5   # metres; max bump height (coarse octave)
const TERRAIN_SURFACE_NOISE_FREQUENCY: float = 0.025  # 1/period; ~40m wavelength (coarse)
const TERRAIN_SURFACE_NOISE_FINE_AMP: float = 1.0    # metres; fine detail bumps
const TERRAIN_SURFACE_NOISE_FINE_FREQ: float = 0.08  # 1/period; ~12m wavelength (fine)
const TERRAIN_SURFACE_NOISE_MIN_HEIGHT: float = 0.5  # below this (near water) noise fades to 0
const SEASON_TRANSITION_DURATION: float = 2.0
# Raycast onto terrain mesh (e.g. for foliage placement and surface queries)
const FOLIAGE_RAY_ORIGIN_HEIGHT: float = 200.0
const FOLIAGE_RAY_END_HEIGHT: float = -50.0
## Fixed Y for terrain outer edge (sea ring) – creates consistent shoreline around map
const SEA_RING_Y: float = -8.0


func _ready() -> void:
	# Get world_grid reference
	if not world_grid_path.is_empty():
		var node = get_node_or_null(world_grid_path)
		if node is WorldGrid:
			world_grid = node
	
	_setup_containers()
	print("TerrainRenderer: Ready")


func _setup_containers() -> void:
	water_renderer = WaterRenderer.new()
	water_renderer.name = "WaterRenderer"
	water_renderer.show_water = show_water
	add_child(water_renderer)

	foliage_container = Node3D.new()
	foliage_container.name = "Foliage"
	add_child(foliage_container)
	var TerrainDetailsScript: GDScript = load("res://game_rendering/terrain/terrain_details.gd") as GDScript
	if TerrainDetailsScript:
		terrain_details = TerrainDetailsScript.new()
		terrain_details.name = "TerrainDetails"
		add_child(terrain_details)
	else:
		push_error("TerrainRenderer: Could not load TerrainDetails script")


## Clear all terrain meshes and foliage
func clear_terrain() -> void:
	print("TerrainRenderer: Clearing terrain...")
	
	if terrain_mesh_instance:
		terrain_mesh_instance.queue_free()
		terrain_mesh_instance = null
	if seabed_expanse_mesh_instance:
		seabed_expanse_mesh_instance.queue_free()
		seabed_expanse_mesh_instance = null
	
	if water_renderer:
		water_renderer.clear_water()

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
	if seabed_expanse_mesh_instance:
		seabed_expanse_mesh_instance.queue_free()
		seabed_expanse_mesh_instance = null
	if water_renderer:
		water_renderer.clear_water()
	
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
	seabed_expanse_mesh_instance = _create_seabed_expanse_mesh()
	add_child(seabed_expanse_mesh_instance)
	move_child(seabed_expanse_mesh_instance, 0)
	await get_tree().process_frame  # Let physics register terrain collision before foliage raycasts
	print("  Terrain mesh: %.2fs" % ((Time.get_ticks_msec() - t1) / 1000.0))
	if progress_callback.is_valid():
		progress_callback.call(50, "Bygger vann...")
	
	# Water mesh via WaterRenderer
	var t2 = Time.get_ticks_msec()
	if water_renderer:
		water_renderer.show_water = show_water
		water_renderer.generate_water(world_grid)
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
	var total_foliage := foliage_container.get_child_count()
	if terrain_details and terrain_details._chunk_mode:
		total_foliage = 0
		for chunk in foliage_container.get_children():
			total_foliage += chunk.get_child_count()
	print("  Foliage: %.2fs with %d objects" % [(Time.get_ticks_msec() - t3) / 1000.0, total_foliage])
	if progress_callback.is_valid():
		progress_callback.call(90, "Landskap ferdig")
	
	var total_time = (Time.get_ticks_msec() - start_time) / 1000.0
	print("TerrainRenderer: Complete in %.2fs with %d foliage objects" % [total_time, foliage_container.get_child_count()])


## Apply season visuals; animate over SEASON_TRANSITION_DURATION if animate is true (e.g. on advance_turn).
## phase: 0-7 (tidlig vinter, sen vinter, tidlig vår, sen vår, tidlig sommer, sen sommer, tidlig høst, sen høst).
## When called right after terrain generation, use animate = false for instant apply.
func apply_season(phase: int, animate: bool = true) -> void:
	phase = clampi(phase, 0, 7)
	if not terrain_mesh_instance or not terrain_details:
		return
	var terrain_mat = terrain_mesh_instance.material_override as ShaderMaterial
	if not terrain_mat or not terrain_mat.shader:
		return

	# Delegate water season to WaterRenderer
	if water_renderer:
		water_renderer.apply_season(phase, animate)

	var target_terrain = _get_terrain_colors_for_phase(phase)
	var target_deciduous_colors = terrain_details.get_deciduous_colors_for_phase(phase)
	var target_coniferous_colors = terrain_details.get_coniferous_colors_for_phase(phase)
	var target_crop_color = terrain_details.get_farmland_crop_season_color_for_phase(phase)
	var deciduous_mats = terrain_details.deciduous_foliage_materials
	var coniferous_mats = terrain_details.coniferous_foliage_materials
	var crops = terrain_details.farmland_crops
	if not animate:
		set_terrain_colors(terrain_mat, target_terrain)
		for i in range(deciduous_mats.size()):
			if i < target_deciduous_colors.size():
				deciduous_mats[i].albedo_color = target_deciduous_colors[i]
		for i in range(coniferous_mats.size()):
			if i < target_coniferous_colors.size():
				coniferous_mats[i].albedo_color = target_coniferous_colors[i]
		terrain_details.apply_billboard_season(phase)
		for crop in crops:
			if crop.material_override is StandardMaterial3D:
				(crop.material_override as StandardMaterial3D).albedo_color = target_crop_color
		if terrain_details.has_method("apply_willow_leaf_season"):
			terrain_details.apply_willow_leaf_season(phase)
		_season_tween_target_phase = phase
		return
	# Kill any existing season tween and snap to its target before starting new one
	if _season_tween and _season_tween.is_valid():
		_season_tween.kill()
		_season_tween = null
		# Snap to previous target (avoids starting from mid-transition color)
		if _season_target_terrain.size() > 0:
			set_terrain_colors(terrain_mat, _season_target_terrain)
		if terrain_details.has_method("apply_willow_leaf_season"):
			terrain_details.apply_willow_leaf_season(_season_tween_target_phase)
		for i in range(deciduous_mats.size()):
			if i < _season_target_deciduous.size():
				deciduous_mats[i].albedo_color = _season_target_deciduous[i]
		for i in range(coniferous_mats.size()):
			if i < _season_target_coniferous.size():
				coniferous_mats[i].albedo_color = _season_target_coniferous[i]
		for crop in crops:
			if crop.material_override is StandardMaterial3D:
				(crop.material_override as StandardMaterial3D).albedo_color = _season_target_crop
	# Save targets so we can snap to them if interrupted
	_season_target_terrain = target_terrain
	_season_target_deciduous.clear()
	_season_target_deciduous.append_array(target_deciduous_colors)
	_season_target_coniferous.clear()
	_season_target_coniferous.append_array(target_coniferous_colors)
	_season_target_crop = target_crop_color
	_season_tween_target_phase = phase
	# Animated transition: read current colors (now correctly snapped), then tween
	var start_terrain: Dictionary = {}
	if terrain_mat:
		start_terrain = get_current_terrain_colors(terrain_mat)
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
	# Billboards: spread texture updates over SEASON_TRANSITION_DURATION to avoid performance spike
	terrain_details.apply_billboard_season_gradual(phase, SEASON_TRANSITION_DURATION)
	_season_tween = create_tween()
	_season_tween.tween_method(func(t: float) -> void:
		var st = lerp_terrain_colors(start_terrain, target_terrain, t)
		set_terrain_colors(terrain_mat, st)
		for i in range(deciduous_mats.size()):
			if i < start_deciduous.size() and i < target_deciduous_colors.size():
				var mat = deciduous_mats[i]
				if is_instance_valid(mat):
					mat.albedo_color = start_deciduous[i].lerp(target_deciduous_colors[i], t)
		for i in range(coniferous_mats.size()):
			if i < start_coniferous.size() and i < target_coniferous_colors.size():
				var mat = coniferous_mats[i]
				if is_instance_valid(mat):
					mat.albedo_color = start_coniferous[i].lerp(target_coniferous_colors[i], t)
		for i in range(crops.size()):
			if i < start_crop_colors.size():
				var crop = crops[i]
				if is_instance_valid(crop) and crop.material_override is StandardMaterial3D:
					(crop.material_override as StandardMaterial3D).albedo_color = start_crop_colors[i].lerp(target_crop_color, t)
		if terrain_details.has_method("apply_willow_leaf_season"):
			terrain_details.apply_willow_leaf_season(phase)
	, 0.0, 1.0, SEASON_TRANSITION_DURATION)


static func get_terrain_season_colors(season_index: int) -> Dictionary:
	# winter=0, spring=1, summer=2, autumn=3. Multi-tone grass/rock lerped per season.
	match season_index:
		0:  # winter - muted snow/frost, gray-blue undertones (Vestland overcast winter)
			return {
				"beach_color": Color(0.55, 0.53, 0.50),
				"bog_color": Color(0.38, 0.37, 0.38),
				"grass_color": Color(0.82, 0.84, 0.86),
				"grass_moss": Color(0.78, 0.80, 0.82),
				"grass_yellow_green": Color(0.80, 0.82, 0.84),
				"grass_straw": Color(0.78, 0.78, 0.80),
				"grass_heather": Color(0.76, 0.78, 0.82),
				"grass_bilberry": Color(0.74, 0.76, 0.80),
				"rock_color": Color(0.42, 0.42, 0.44),
				"rock_light": Color(0.58, 0.58, 0.60),
				"rock_rust": Color(0.48, 0.45, 0.44),
				"rock_moss": Color(0.45, 0.47, 0.48),
				"forest_color": Color(0.75, 0.78, 0.80),
				"snow_color": Color(0.88, 0.90, 0.92),
				"snow_amount": 1.0,
				"farmland_color": Color(0.85, 0.87, 0.90)
			}
		1:  # spring - soft, cool greens emerging (Norwegian late spring)
			return {
				"beach_color": Color(0.62, 0.58, 0.48),
				"bog_color": Color(0.40, 0.38, 0.32),
				"grass_color": Color(0.34, 0.44, 0.28),
				"grass_moss": Color(0.30, 0.40, 0.26),
				"grass_yellow_green": Color(0.38, 0.44, 0.26),
				"grass_straw": Color(0.45, 0.44, 0.32),
				"grass_heather": Color(0.32, 0.38, 0.28),
				"grass_bilberry": Color(0.28, 0.36, 0.28),
				"rock_color": Color(0.36, 0.35, 0.33),
				"rock_light": Color(0.50, 0.49, 0.47),
				"rock_rust": Color(0.40, 0.34, 0.30),
				"rock_moss": Color(0.34, 0.38, 0.34),
				"forest_color": Color(0.24, 0.35, 0.22),
				"snow_color": Color(0.85, 0.87, 0.90),
				"snow_amount": 0.0,
				"farmland_color": Color(0.42, 0.36, 0.26)
			}
		2:  # summer - rich but muted greens (Norwegian coastal summer, not tropical)
			return {
				"beach_color": Color(0.64, 0.60, 0.48),
				"bog_color": Color(0.42, 0.38, 0.30),
				"grass_color": Color(0.28, 0.38, 0.22),
				"grass_moss": Color(0.24, 0.34, 0.22),
				"grass_yellow_green": Color(0.34, 0.40, 0.22),
				"grass_straw": Color(0.44, 0.42, 0.28),
				"grass_heather": Color(0.28, 0.32, 0.24),
				"grass_bilberry": Color(0.22, 0.30, 0.24),
				"rock_color": Color(0.36, 0.35, 0.33),
				"rock_light": Color(0.46, 0.45, 0.43),
				"rock_rust": Color(0.36, 0.28, 0.24),
				"rock_moss": Color(0.28, 0.33, 0.26),
				"forest_color": Color(0.18, 0.28, 0.16),
				"snow_color": Color(0.90, 0.92, 0.94),
				"snow_amount": 0.0,
				"farmland_color": Color(0.34, 0.42, 0.24)
			}
		3:  # autumn - golden/amber tones, not vivid orange (Norwegian birch autumn)
			return {
				"beach_color": Color(0.55, 0.52, 0.45),
				"bog_color": Color(0.40, 0.37, 0.30),
				"grass_color": Color(0.46, 0.42, 0.28),
				"grass_moss": Color(0.40, 0.38, 0.26),
				"grass_yellow_green": Color(0.48, 0.44, 0.26),
				"grass_straw": Color(0.50, 0.46, 0.30),
				"grass_heather": Color(0.42, 0.38, 0.28),
				"grass_bilberry": Color(0.38, 0.35, 0.28),
				"rock_color": Color(0.38, 0.37, 0.35),
				"rock_light": Color(0.48, 0.47, 0.45),
				"rock_rust": Color(0.40, 0.32, 0.27),
				"rock_moss": Color(0.34, 0.36, 0.32),
				"forest_color": Color(0.44, 0.34, 0.18),
				"snow_color": Color(0.86, 0.88, 0.90),
				"snow_amount": 0.0,
				"farmland_color": Color(0.55, 0.48, 0.26)
			}
		_:
			return get_terrain_season_colors(2)


## Phase 0-7: lerp between seasons using SeasonPhase mapping.
static func get_terrain_colors_for_phase(phase: int) -> Dictionary:
	var info := SeasonPhase.get_season_info(phase)
	var blend: float = info.blend
	# Force pure winter color, do not blend towards Spring in Late Winter
	if info.season_a == 0:
		blend = 0.0
	return lerp_terrain_colors(get_terrain_season_colors(info.season_a), get_terrain_season_colors(info.season_b), blend)

func _get_terrain_colors_for_phase(phase: int) -> Dictionary:
	return get_terrain_colors_for_phase(phase)


static func get_current_terrain_colors(mat: ShaderMaterial) -> Dictionary:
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
		"snow_amount": mat.get_shader_parameter("snow_amount"),
		"farmland_color": mat.get_shader_parameter("farmland_color")
	}


## Shader parameters may come back as Color or Vector4; ensure we have Color for lerp.
static func _param_to_color(v) -> Color:
	if v is Color:
		return v
	if v is Vector4:
		return Color(v.x, v.y, v.z, v.w)
	return Color.WHITE


static func lerp_terrain_colors(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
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
		"snow_amount": lerpf(a.get("snow_amount", 0.0), b.get("snow_amount", 0.0), t),
		"farmland_color": lerp_key.call("farmland_color")
	}


static func set_terrain_colors(mat: ShaderMaterial, colors: Dictionary) -> void:
	for key in colors:
		mat.set_shader_parameter(key, colors[key])


## Show or hide water mesh (e.g. for terrain-only dev view). No need to regenerate.
func set_water_visible(visible: bool) -> void:
	show_water = visible
	if water_renderer:
		water_renderer.set_water_visible(visible)


## Set tile grid overlay on terrain and water. Use for UI toggle or after regenerate.
func set_grid_visible(visible: bool) -> void:
	if terrain_mesh_instance:
		var terrain_mat = terrain_mesh_instance.material_override as ShaderMaterial
		if terrain_mat and terrain_mat.shader:
			terrain_mat.set_shader_parameter("show_grid", visible)
	if water_renderer:
		water_renderer.set_grid_visible(visible)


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
	# _seabed_y is set below after seabed_deep_y is computed (proportional to world size)
	# Outer edge keeps natural tile heights so terrain flows seamlessly into
	# terrain skirts (no forced SEA_RING_Y that would create a shelf/drawer).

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
	
	# Ocean expanse: extends proportionally beyond the world edge on each side
	# ocean_half measured from world center; expanse_margin is the extra distance beyond the world edge
	var world_size_f: float = float(grid_size) * tile_size
	var half_world: float = world_size_f * 0.5
	var expanse_margin: float = half_world * 0.75  # 75% of half-world beyond each edge
	var ocean_half: float = half_world + expanse_margin
	_ocean_half = ocean_half
	var seabed_deep_y: float = -clampf(world_size_f * 0.035, 20.0, 200.0)  # Proportional depth, clamped
	_seabed_y = seabed_deep_y  # Used by seabed corner quads
	var beach_col: Color = _get_terrain_color(Tiles.Coast.Id)
	var uv2_zero: Vector2 = _farmland_uv2(false, 0, 0, 1)
	for vz in range(n - 1):
		var wz0: float = vz * sub_size
		var wz1: float = (vz + 1) * sub_size
		var h0: float = heights[0][vz]
		var h1: float = heights[0][vz + 1]
		var p_inner_0 := Vector3(0.0, h0, wz0)
		var p_inner_1 := Vector3(0.0, h1, wz1)
		var p_outer_0 := Vector3(world_size_f / 2 - ocean_half, seabed_deep_y, wz0)
		var p_outer_1 := Vector3(world_size_f / 2 - ocean_half, seabed_deep_y, wz1)
		_add_triangle(surface_tool, p_inner_0, p_inner_1, p_outer_1, beach_col, uv2_zero, uv2_zero, uv2_zero)
		_add_triangle(surface_tool, p_inner_0, p_outer_1, p_outer_0, beach_col, uv2_zero, uv2_zero, uv2_zero)
	for vz in range(n - 1):
		var wz0: float = vz * sub_size
		var wz1: float = (vz + 1) * sub_size
		var h0: float = heights[n - 1][vz]
		var h1: float = heights[n - 1][vz + 1]
		var p_inner_0 := Vector3(world_size_f, h0, wz0)
		var p_inner_1 := Vector3(world_size_f, h1, wz1)
		var p_outer_0 := Vector3(world_size_f / 2 + ocean_half, seabed_deep_y, wz0)
		var p_outer_1 := Vector3(world_size_f / 2 + ocean_half, seabed_deep_y, wz1)
		_add_triangle(surface_tool, p_inner_0, p_outer_1, p_inner_1, beach_col, uv2_zero, uv2_zero, uv2_zero)
		_add_triangle(surface_tool, p_inner_0, p_outer_0, p_outer_1, beach_col, uv2_zero, uv2_zero, uv2_zero)
	for vx in range(n - 1):
		var wx0: float = vx * sub_size
		var wx1: float = (vx + 1) * sub_size
		var h0: float = heights[vx][0]
		var h1: float = heights[vx + 1][0]
		var p_inner_0 := Vector3(wx0, h0, 0.0)
		var p_inner_1 := Vector3(wx1, h1, 0.0)
		var p_outer_0 := Vector3(wx0, seabed_deep_y, world_size_f / 2 - ocean_half)
		var p_outer_1 := Vector3(wx1, seabed_deep_y, world_size_f / 2 - ocean_half)
		_add_triangle(surface_tool, p_inner_0, p_outer_1, p_inner_1, beach_col, uv2_zero, uv2_zero, uv2_zero)
		_add_triangle(surface_tool, p_inner_0, p_outer_0, p_outer_1, beach_col, uv2_zero, uv2_zero, uv2_zero)
	for vx in range(n - 1):
		var wx0: float = vx * sub_size
		var wx1: float = (vx + 1) * sub_size
		var h0: float = heights[vx][n - 1]
		var h1: float = heights[vx + 1][n - 1]
		var p_inner_0 := Vector3(wx0, h0, world_size_f)
		var p_inner_1 := Vector3(wx1, h1, world_size_f)
		var p_outer_0 := Vector3(wx0, seabed_deep_y, world_size_f / 2 + ocean_half)
		var p_outer_1 := Vector3(wx1, seabed_deep_y, world_size_f / 2 + ocean_half)
		_add_triangle(surface_tool, p_inner_0, p_inner_1, p_outer_1, beach_col, uv2_zero, uv2_zero, uv2_zero)
		_add_triangle(surface_tool, p_inner_0, p_outer_1, p_outer_0, beach_col, uv2_zero, uv2_zero, uv2_zero)
	
	# 4 corner triangles: fill the diagonal gaps between terrain skirts
	var wc: float = world_size_f / 2.0
	# Bottom-left (x=0, z=0)
	var bl_inner := Vector3(0.0, heights[0][0], 0.0)
	var bl_left  := Vector3(wc - ocean_half, seabed_deep_y, 0.0)
	var bl_bot   := Vector3(0.0, seabed_deep_y, wc - ocean_half)
	_add_triangle(surface_tool, bl_inner, bl_left, bl_bot, beach_col, uv2_zero, uv2_zero, uv2_zero)
	# Bottom-right (x=ws, z=0)
	var br_inner := Vector3(world_size_f, heights[n - 1][0], 0.0)
	var br_right := Vector3(wc + ocean_half, seabed_deep_y, 0.0)
	var br_bot   := Vector3(world_size_f, seabed_deep_y, wc - ocean_half)
	_add_triangle(surface_tool, br_inner, br_bot, br_right, beach_col, uv2_zero, uv2_zero, uv2_zero)
	# Top-left (x=0, z=ws)
	var tl_inner := Vector3(0.0, heights[0][n - 1], world_size_f)
	var tl_left  := Vector3(wc - ocean_half, seabed_deep_y, world_size_f)
	var tl_top   := Vector3(0.0, seabed_deep_y, wc + ocean_half)
	_add_triangle(surface_tool, tl_inner, tl_top, tl_left, beach_col, uv2_zero, uv2_zero, uv2_zero)
	# Top-right (x=ws, z=ws)
	var tr_inner := Vector3(world_size_f, heights[n - 1][n - 1], world_size_f)
	var tr_right := Vector3(wc + ocean_half, seabed_deep_y, world_size_f)
	var tr_top   := Vector3(world_size_f, seabed_deep_y, wc + ocean_half)
	_add_triangle(surface_tool, tr_inner, tr_right, tr_top, beach_col, uv2_zero, uv2_zero, uv2_zero)
	
	surface_tool.generate_normals()
	
	var mesh = surface_tool.commit()
	mesh_instance.mesh = mesh
	
	# Try to load terrain shader for enhanced visuals
	var shader = load("res://game_rendering/shaders/terrain.gdshader")
	if shader:
		var shader_mat = ShaderMaterial.new()
		shader_mat.shader = shader
		
		# Set shader parameters for Norwegian terrain
		shader_mat.set_shader_parameter("beach_color", Color(0.64, 0.60, 0.48))
		shader_mat.set_shader_parameter("bog_color", Color(0.42, 0.38, 0.30))
		shader_mat.set_shader_parameter("grass_color", Color(0.28, 0.38, 0.22))
		shader_mat.set_shader_parameter("grass_moss", Color(0.24, 0.34, 0.22))
		shader_mat.set_shader_parameter("grass_yellow_green", Color(0.34, 0.40, 0.22))
		shader_mat.set_shader_parameter("grass_straw", Color(0.44, 0.42, 0.28))
		shader_mat.set_shader_parameter("grass_heather", Color(0.28, 0.32, 0.24))
		shader_mat.set_shader_parameter("grass_bilberry", Color(0.22, 0.30, 0.24))
		shader_mat.set_shader_parameter("rock_color", Color(0.30, 0.29, 0.27))
		shader_mat.set_shader_parameter("rock_light", Color(0.46, 0.45, 0.43))
		shader_mat.set_shader_parameter("rock_rust", Color(0.36, 0.28, 0.24))
		shader_mat.set_shader_parameter("rock_moss", Color(0.28, 0.33, 0.26))
		shader_mat.set_shader_parameter("forest_color", Color(0.18, 0.28, 0.16))
		shader_mat.set_shader_parameter("farmland_color", Color(0.42, 0.36, 0.26))
		shader_mat.set_shader_parameter("grass_variation_scale", 0.02)
		shader_mat.set_shader_parameter("rock_variation_scale", 0.03)
		
		shader_mat.set_shader_parameter("water_level", WaterRenderer.WATER_LEVEL)
		shader_mat.set_shader_parameter("underwater_mud", Color(0.38, 0.32, 0.26))
		shader_mat.set_shader_parameter("underwater_sand", Color(0.52, 0.48, 0.40))
		shader_mat.set_shader_parameter("underwater_rock", Color(0.28, 0.30, 0.32))
		shader_mat.set_shader_parameter("underwater_seaweed", Color(0.22, 0.32, 0.24))
		shader_mat.set_shader_parameter("underwater_variation_scale", 0.008)
		shader_mat.set_shader_parameter("beach_band_height", 4.0)
		shader_mat.set_shader_parameter("deep_water_color", Color(0.02, 0.04, 0.10))
		shader_mat.set_shader_parameter("deep_water_blend_start", half_world * 0.85)
		shader_mat.set_shader_parameter("deep_water_blend_extent", ocean_half - half_world * 0.85)
		shader_mat.set_shader_parameter("beach_height", 6.0)
		shader_mat.set_shader_parameter("bog_height", 18.0)
		
		shader_mat.set_shader_parameter("detail_scale", 0.08)
		shader_mat.set_shader_parameter("detail_strength", 0.25)
		shader_mat.set_shader_parameter("slope_rock_threshold", 0.04)
		shader_mat.set_shader_parameter("slope_rock_blend_width", 0.35)
		shader_mat.set_shader_parameter("beach_grass_blend_width", 14.0)
		shader_mat.set_shader_parameter("beach_transition_noise", 0.6)
		shader_mat.set_shader_parameter("transition_noise_strength", 0.4)
		shader_mat.set_shader_parameter("bog_flatness_threshold", 0.12)
		shader_mat.set_shader_parameter("world_size", grid_size * tile_size)
		shader_mat.set_shader_parameter("edge_fade_outer", ocean_half)
		# Fade over outer 50% of the expanse (terrain edge to outer perimeter); never inside game world
		var expanse_dist: float = ocean_half - half_world
		shader_mat.set_shader_parameter("edge_fade_world", expanse_dist * 0.5)
		shader_mat.set_shader_parameter("horizon_blend_color", Color(0.28, 0.36, 0.44))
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


## Seabed corner quads filling the 4 diagonal gaps between terrain skirts.
## Terrain skirts handle the 4 edge slopes; these corners complete the ring at the deep level.
func _create_seabed_expanse_mesh() -> MeshInstance3D:
	var grid_size: int = world_grid.grid_size
	var tile_size: float = world_grid.TILE_SIZE
	var world_size: float = float(grid_size) * tile_size
	var ocean_half: float = _ocean_half
	var inner: float = world_size * 0.5
	var deep_y: float = _seabed_y  # Deep seabed matching terrain skirt outer edge
	var oh: float = ocean_half
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uv2s := PackedVector2Array()
	var idx := PackedInt32Array()
	var col_default := Color(0, 0, 0, 1)
	var uv2_default := Vector2(0, 0)
	var base: int = 0
	var up := Vector3.UP
	# 4 corner quads only (side strips removed — terrain skirts already cover those areas).
	# All at deep_y to match the outer edge of the terrain skirts.
	var quads: Array = [
		# Bottom-left corner
		[Vector3(-inner, deep_y, -oh), Vector3(-oh, deep_y, -oh), Vector3(-oh, deep_y, -inner), Vector3(-inner, deep_y, -inner)],
		# Bottom-right corner
		[Vector3(inner, deep_y, -oh), Vector3(inner, deep_y, -inner), Vector3(oh, deep_y, -inner), Vector3(oh, deep_y, -oh)],
		# Top-left corner
		[Vector3(-oh, deep_y, oh), Vector3(-inner, deep_y, oh), Vector3(-inner, deep_y, inner), Vector3(-oh, deep_y, inner)],
		# Top-right corner
		[Vector3(inner, deep_y, oh), Vector3(oh, deep_y, oh), Vector3(oh, deep_y, inner), Vector3(inner, deep_y, inner)],
	]
	for q in quads:
		verts.append_array(q)
		for i in 4:
			norms.append(up)
			cols.append(col_default)
			uv2s.append(uv2_default)
		# Single-sided, facing up (seen from above through water)
		idx.append_array([base, base+1, base+2, base, base+2, base+3])
		base += 4
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = idx
	var arr_mesh = ArrayMesh.new()
	arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "SeabedExpanse"
	mesh_instance.mesh = arr_mesh
	mesh_instance.position = Vector3(world_size / 2, 0.0, world_size / 2)
	# Use same terrain shader as main terrain (beach/sand, edge fade at seabed extent)
	var terrain_shader = load("res://game_rendering/shaders/terrain.gdshader")
	if terrain_shader:
		var shader_mat = ShaderMaterial.new()
		shader_mat.shader = terrain_shader
		shader_mat.set_shader_parameter("beach_color", Color(0.64, 0.60, 0.48))
		shader_mat.set_shader_parameter("grass_color", Color(0.28, 0.38, 0.22))
		shader_mat.set_shader_parameter("rock_color", Color(0.30, 0.29, 0.27))
		shader_mat.set_shader_parameter("water_level", WaterRenderer.WATER_LEVEL)
		shader_mat.set_shader_parameter("shore_low", -150.0)  # Seabed always underwater; ensure underwater + deep_water blend
		shader_mat.set_shader_parameter("underwater_mud", Color(0.38, 0.32, 0.26))
		shader_mat.set_shader_parameter("underwater_sand", Color(0.52, 0.48, 0.40))
		shader_mat.set_shader_parameter("underwater_rock", Color(0.28, 0.30, 0.32))
		shader_mat.set_shader_parameter("underwater_seaweed", Color(0.22, 0.32, 0.24))
		shader_mat.set_shader_parameter("underwater_variation_scale", 0.008)
		shader_mat.set_shader_parameter("world_size", world_size)
		shader_mat.set_shader_parameter("edge_fade_outer", ocean_half)
		shader_mat.set_shader_parameter("edge_fade_world", (ocean_half - inner) * 0.5)
		# Deep water illusion: blend from inner edge (terrain) to outer edge (deep blue)
		shader_mat.set_shader_parameter("deep_water_color", Color(0.03, 0.06, 0.14))
		shader_mat.set_shader_parameter("deep_water_blend_start", inner)
		shader_mat.set_shader_parameter("deep_water_blend_extent", ocean_half - inner)
		shader_mat.set_shader_parameter("show_grid", false)
		shader_mat.set_shader_parameter("tile_size", tile_size)
		mesh_instance.material_override = shader_mat
	else:
		var mat = StandardMaterial3D.new()
		mat.albedo_color = Color(0.02, 0.04, 0.10)
		mat.roughness = 0.95
		mat.metallic = 0.05
		mesh_instance.material_override = mat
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
		print("  Surface noise: SKIPPED (_surface_noise is null)")
		return
	var fine_noise := FastNoiseLite.new()
	fine_noise.noise_type = FastNoiseLite.TYPE_PERLIN
	fine_noise.frequency = TERRAIN_SURFACE_NOISE_FINE_FREQ
	fine_noise.seed = _surface_noise.seed + 7919
	var affected: int = 0
	var max_displacement: float = 0.0
	for vx in range(n):
		for vz in range(n):
			var h: float = heights[vx][vz]
			if h <= TERRAIN_SURFACE_NOISE_MIN_HEIGHT:
				continue
			var fade: float = clampf((h - TERRAIN_SURFACE_NOISE_MIN_HEIGHT) / 3.0, 0.0, 1.0)
			var wx: float = vx * sub_size
			var wz: float = vz * sub_size
			var coarse: float = _surface_noise.get_noise_2d(wx, wz) * TERRAIN_SURFACE_NOISE_AMPLITUDE
			var fine: float = fine_noise.get_noise_2d(wx, wz) * TERRAIN_SURFACE_NOISE_FINE_AMP
			var displacement: float = (coarse + fine) * fade
			heights[vx][vz] = h + displacement
			affected += 1
			max_displacement = maxf(max_displacement, absf(displacement))
	print("  Surface noise: %d/%d vertices affected, max displacement %.2fm" % [affected, n * n, max_displacement])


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
	match terrain_type:
		Tiles.DeepSea.Id:
			return Color(0.08, 0.14, 0.20)
		Tiles.Coast.Id:
			return Color(0.12, 0.20, 0.26)
		Tiles.HardWoodForest.Id:
			return Color(0.20, 0.30, 0.20)
		Tiles.SoftWoodForest.Id:
			return Color(0.16, 0.24, 0.18)
		Tiles.Bog.Id:
			return Color(0.34, 0.35, 0.28)
		Tiles.Meadow.Id:
			return Color(0.34, 0.42, 0.28)
		Tiles.Farmland.Id:
			return Color(0.40, 0.44, 0.30)
		Tiles.Rocks.Id:
			return Color(0.42, 0.42, 0.40)
		_:
			return Color(0.36, 0.38, 0.34)


# --- Proxy methods for backward compatibility (delegates to WaterRenderer) ---


## Returns world-space water surface height at (world_x, world_z). Used by ships for buoyancy.
func get_water_height_at(world_x: float, world_z: float) -> float:
	if water_renderer:
		return water_renderer.get_water_height_at(world_x, world_z)
	return WaterRenderer.WATER_LEVEL - 0.3


## Returns wave slope (dx, dz) at (world_x, world_z) for ship pitch/roll.
func get_water_gradient_at(world_x: float, world_z: float) -> Vector2:
	if water_renderer:
		return water_renderer.get_water_gradient_at(world_x, world_z)
	return Vector2.ZERO


func get_water_level() -> float:
	return WaterRenderer.WATER_LEVEL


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
