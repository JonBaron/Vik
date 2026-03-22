class_name WaterRenderer
extends Node3D
## Generates and manages water/ocean meshes, wave simulation, and planar ship reflections

@export var show_water: bool = true

# Water foam/wake toggles (shader-driven)
@export var enable_wave_foam: bool = true
@export var enable_shore_foam: bool = true
@export var enable_ship_foam: bool = true

var world_grid: WorldGrid
var water_mesh_instance: MeshInstance3D
var ocean_expanse_mesh_instance: MeshInstance3D

## Shared seamless noise for crest foam (Fase 2); recreated after clear_water.
var _foam_noise_texture: NoiseTexture2D = null

# Planar reflection: SubViewport renders mirrored ships only
var _reflection_viewport: SubViewport
var _reflection_camera: Camera3D
var _reflection_frame_skip: int = 0

const WATER_LEVEL: float = 0.0
const SEASON_TRANSITION_DURATION: float = 2.0
const REFLECTION_LAYER: int = 2  # Visibility layer bit for ship reflections (1-indexed)
const REFLECTION_VIEWPORT_SCALE: float = 0.35  # Fraction of screen resolution


func _ready() -> void:
	_setup_reflection_viewport()


func _process(_delta: float) -> void:
	_update_reflection_camera()
	_sync_water_effect_toggles()


func _setup_reflection_viewport() -> void:
	_reflection_viewport = SubViewport.new()
	_reflection_viewport.name = "ReflectionViewport"
	var screen_size := DisplayServer.window_get_size()
	_reflection_viewport.size = Vector2i(
		int(screen_size.x * REFLECTION_VIEWPORT_SCALE),
		int(screen_size.y * REFLECTION_VIEWPORT_SCALE)
	)
	_reflection_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_reflection_viewport.transparent_bg = true
	_reflection_viewport.world_3d = get_viewport().world_3d
	_reflection_viewport.msaa_3d = Viewport.MSAA_DISABLED
	_reflection_viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	_reflection_viewport.use_debanding = false
	_reflection_viewport.positional_shadow_atlas_size = 0
	add_child(_reflection_viewport)

	_reflection_camera = Camera3D.new()
	_reflection_camera.name = "ReflectionCamera"
	_reflection_camera.cull_mask = 1 << (REFLECTION_LAYER - 1)
	_reflection_camera.fov = 60.0
	_reflection_camera.far = 2500.0
	_reflection_camera.near = 1.0
	var refl_env := Environment.new()
	refl_env.background_mode = Environment.BG_COLOR
	refl_env.background_color = Color(0, 0, 0, 0)
	refl_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	refl_env.ambient_light_color = Color(0.6, 0.65, 0.7)
	refl_env.ambient_light_energy = 0.6
	refl_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_reflection_camera.environment = refl_env
	_reflection_viewport.add_child(_reflection_camera)


func _update_reflection_camera() -> void:
	if not _reflection_camera:
		return
	var main_camera := get_viewport().get_camera_3d()
	if not main_camera:
		return

	_reflection_viewport.render_target_update_mode = SubViewport.UPDATE_ONCE

	# Mirror the main camera around Y = WATER_LEVEL
	var cam_pos := main_camera.global_position
	var mirrored_pos := Vector3(cam_pos.x, 2.0 * WATER_LEVEL - cam_pos.y, cam_pos.z)
	_reflection_camera.global_position = mirrored_pos

	# Mirror the look direction: reflect the forward vector around the Y axis
	var cam_basis := main_camera.global_basis
	var forward := -cam_basis.z
	var up := cam_basis.y
	var mirrored_forward := Vector3(forward.x, -forward.y, forward.z)
	var mirrored_up := Vector3(up.x, -up.y, up.z)
	_reflection_camera.look_at(mirrored_pos + mirrored_forward, mirrored_up)
	_reflection_camera.fov = main_camera.fov

	# Sync viewport size if screen changed
	var screen_size := DisplayServer.window_get_size()
	var target_size := Vector2i(
		int(screen_size.x * REFLECTION_VIEWPORT_SCALE),
		int(screen_size.y * REFLECTION_VIEWPORT_SCALE)
	)
	if _reflection_viewport.size != target_size:
		_reflection_viewport.size = target_size

	# Pass reflection VP matrix to water shader for correct UV projection
	_update_reflection_vp_matrix()


func _update_reflection_vp_matrix() -> void:
	var mat := _get_active_water_material()
	if not mat:
		return
	var aspect := float(_reflection_viewport.size.x) / float(_reflection_viewport.size.y)
	var proj := Projection.create_perspective(_reflection_camera.fov, aspect, _reflection_camera.near, _reflection_camera.far)
	var view := Projection(_reflection_camera.global_transform.affine_inverse())
	var vp := proj * view
	mat.set_shader_parameter("reflection_vp_matrix", vp)


func _apply_foam_toggles(mat: ShaderMaterial) -> void:
	if not mat:
		return
	mat.set_shader_parameter("enable_wave_foam", enable_wave_foam)
	mat.set_shader_parameter("enable_shore_foam", enable_shore_foam)
	mat.set_shader_parameter("enable_ship_foam", enable_ship_foam)


func _sync_water_effect_toggles() -> void:
	var mat := _get_active_water_material()
	if mat:
		_apply_foam_toggles(mat)


## Set visibility layer on all MeshInstance3D children of a ship node so the reflection camera can see them.
## Call this after adding a ship to the scene tree.
static func tag_ship_for_reflection(ship_node: Node3D) -> void:
	var layer_bit := 1 << (REFLECTION_LAYER - 1)
	for child in ship_node.get_children():
		if child is MeshInstance3D:
			child.layers |= layer_bit
		if child is Node3D:
			tag_ship_for_reflection(child)


## Get the reflection viewport texture (for passing to the water shader).
func get_reflection_texture() -> Texture:
	if _reflection_viewport:
		return _reflection_viewport.get_texture()
	return null


func clear_water() -> void:
	if water_mesh_instance:
		water_mesh_instance.queue_free()
		water_mesh_instance = null
	if ocean_expanse_mesh_instance:
		ocean_expanse_mesh_instance.queue_free()
		ocean_expanse_mesh_instance = null
	_foam_noise_texture = null


func generate_water(p_world_grid: WorldGrid) -> void:
	world_grid = p_world_grid
	clear_water()
	ocean_expanse_mesh_instance = _create_ocean_expanse_mesh()
	ocean_expanse_mesh_instance.visible = show_water
	add_child(ocean_expanse_mesh_instance)
	_bind_reflection_texture()


func _bind_reflection_texture() -> void:
	if not _reflection_viewport:
		return
	var tex := _reflection_viewport.get_texture()
	if not tex:
		return
	var mat := _get_active_water_material()
	if mat:
		mat.set_shader_parameter("reflection_texture", tex)
		mat.set_shader_parameter("has_reflection_texture", true)


func set_water_visible(visible: bool) -> void:
	show_water = visible
	if ocean_expanse_mesh_instance:
		ocean_expanse_mesh_instance.visible = visible


func set_grid_visible(visible: bool) -> void:
	if water_mesh_instance:
		var water_mat = water_mesh_instance.material_override as ShaderMaterial
		if water_mat and water_mat.shader:
			water_mat.set_shader_parameter("show_grid", visible)
	if ocean_expanse_mesh_instance:
		var ocean_mat = ocean_expanse_mesh_instance.material_override as ShaderMaterial
		if ocean_mat and ocean_mat.shader:
			ocean_mat.set_shader_parameter("show_grid", visible)


func get_water_level() -> float:
	return WATER_LEVEL


# --- Season ---


func apply_season(phase: int, animate: bool = true) -> void:
	phase = clampi(phase, 0, 7)
	var water_mat := _get_active_water_material()
	if not water_mat or not water_mat.shader:
		return
	var target := get_colors_for_phase(phase)
	if not animate:
		_set_colors(water_mat, target)
		return
	var start := _get_current_colors(water_mat)
	var tween = create_tween()
	tween.tween_method(func(t: float) -> void:
		var blended := _lerp_colors(start, target, t)
		_set_colors(water_mat, blended)
	, 0.0, 1.0, SEASON_TRANSITION_DURATION)


func _get_active_water_material() -> ShaderMaterial:
	if water_mesh_instance:
		return water_mesh_instance.material_override as ShaderMaterial
	if ocean_expanse_mesh_instance:
		return ocean_expanse_mesh_instance.material_override as ShaderMaterial
	return null


func get_season_colors(season_index: int) -> Dictionary:
	match season_index:
		0:  # winter - dark, cold North Sea gray
			return {
				"deep_color": Color(0.03, 0.05, 0.10, 0.92),
				"mid_color": Color(0.05, 0.08, 0.14, 0.90),
				"shallow_color": Color(0.08, 0.12, 0.20, 0.85),
				"foam_color": Color(0.92, 0.92, 0.92, 1.0)
			}
		1:  # spring - cool gray-blue, ice melt
			return {
				"deep_color": Color(0.04, 0.10, 0.20, 0.88),
				"mid_color": Color(0.08, 0.18, 0.30, 0.84),
				"shallow_color": Color(0.14, 0.26, 0.36, 0.78),
				"foam_color": Color(0.96, 0.96, 0.96, 1.0)
			}
		2:  # summer - Norwegian fjord: deep teal-gray, not tropical blue
			return {
				"deep_color": Color(0.05, 0.12, 0.22, 0.88),
				"mid_color": Color(0.10, 0.22, 0.34, 0.82),
				"shallow_color": Color(0.16, 0.32, 0.42, 0.76),
				"foam_color": Color(1.0, 1.0, 1.0, 1.0)
			}
		3:  # autumn - darker, moodier waters
			return {
				"deep_color": Color(0.04, 0.10, 0.20, 0.90),
				"mid_color": Color(0.08, 0.18, 0.28, 0.84),
				"shallow_color": Color(0.14, 0.26, 0.36, 0.78),
				"foam_color": Color(0.95, 0.95, 0.95, 1.0)
			}
		_:
			return get_season_colors(2)


## Phase 0-7: lerp between seasons. 0,2,4,6 = full season; 1,3,5,7 = 50% blend to next.
func get_colors_for_phase(phase: int) -> Dictionary:
	phase = clampi(phase, 0, 7)
	var season_a: int = phase / 2
	var season_b: int = (season_a + 1) % 4
	var blend: float = 0.5 if phase % 2 == 1 else 0.0
	return _lerp_colors(get_season_colors(season_a), get_season_colors(season_b), blend)


func _get_current_colors(mat: ShaderMaterial) -> Dictionary:
	return {
		"deep_color": mat.get_shader_parameter("deep_color"),
		"mid_color": mat.get_shader_parameter("mid_color"),
		"shallow_color": mat.get_shader_parameter("shallow_color"),
		"foam_color": mat.get_shader_parameter("foam_color")
	}


func _lerp_colors(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	return {
		"deep_color": _param_to_color(a.get("deep_color", Color.WHITE)).lerp(_param_to_color(b.get("deep_color", Color.WHITE)), t),
		"mid_color": _param_to_color(a.get("mid_color", Color.WHITE)).lerp(_param_to_color(b.get("mid_color", Color.WHITE)), t),
		"shallow_color": _param_to_color(a.get("shallow_color", Color.WHITE)).lerp(_param_to_color(b.get("shallow_color", Color.WHITE)), t),
		"foam_color": _param_to_color(a.get("foam_color", Color.WHITE)).lerp(_param_to_color(b.get("foam_color", Color.WHITE)), t)
	}


func _set_colors(mat: ShaderMaterial, colors: Dictionary) -> void:
	for key in colors:
		mat.set_shader_parameter(key, colors[key])


func _param_to_color(v) -> Color:
	if v is Color:
		return v
	if v is Vector4:
		return Color(v.x, v.y, v.z, v.w)
	return Color.WHITE


# --- Wave simulation ---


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


func _read_wave_params() -> Dictionary:
	var wave_speed: float = 0.3
	var wave_height: float = 1.5
	var wave_frequency: float = 0.026
	var wind_direction: float = 0.2
	if not ocean_expanse_mesh_instance:
		return {"speed": wave_speed, "height": wave_height, "frequency": wave_frequency, "wind": wind_direction}
	var mat := ocean_expanse_mesh_instance.material_override as ShaderMaterial
	if mat and mat.shader:
		var p: Variant = mat.get_shader_parameter("wave_speed")
		if p != null: wave_speed = float(p)
		p = mat.get_shader_parameter("wave_height")
		if p != null: wave_height = float(p)
		p = mat.get_shader_parameter("wave_frequency")
		if p != null: wave_frequency = float(p)
		p = mat.get_shader_parameter("wind_direction")
		if p != null: wind_direction = float(p)
	return {"speed": wave_speed, "height": wave_height, "frequency": wave_frequency, "wind": wind_direction}


## Returns world-space water surface height at (world_x, world_z). Used by ships for buoyancy.
func get_water_height_at(world_x: float, world_z: float) -> float:
	if not ocean_expanse_mesh_instance:
		return WATER_LEVEL - 0.3
	var wp = _read_wave_params()
	var time: float = Time.get_ticks_msec() / 1000.0 * float(wp.speed)
	var uv_large: Vector2 = Vector2(world_x, world_z) * (float(wp.frequency) * 2.5)
	var uv_medium: Vector2 = Vector2(world_x, world_z) * (float(wp.frequency) * 6.0)
	var uv_small: Vector2 = Vector2(world_x, world_z) * (float(wp.frequency) * 18.0)
	var h_large := _wave_sum(uv_large, time, float(wp.wind))
	var h_medium := _wave_sum(uv_medium, time * 1.1, float(wp.wind) + 0.3)
	var h_small := _wave_sum(uv_small, time * 1.2, float(wp.wind) - 0.2)
	const WAVE_SUM_RANGE := 2.8
	var total_raw := 1.0 * h_large + 0.5 * h_medium + 0.2 * h_small
	var displacement := total_raw * (float(wp.height) / WAVE_SUM_RANGE)
	return (WATER_LEVEL - 0.3) + displacement


## Returns wave slope (dx, dz) at (world_x, world_z) for ship pitch/roll.
func get_water_gradient_at(world_x: float, world_z: float) -> Vector2:
	if not ocean_expanse_mesh_instance:
		return Vector2.ZERO
	var wp = _read_wave_params()
	var time: float = Time.get_ticks_msec() / 1000.0 * float(wp.speed)
	var scale_large: float = float(wp.frequency) * 2.5
	var scale_medium: float = float(wp.frequency) * 6.0
	var scale_small: float = float(wp.frequency) * 18.0
	var uv_large := Vector2(world_x, world_z) * scale_large
	var uv_medium := Vector2(world_x, world_z) * scale_medium
	var uv_small := Vector2(world_x, world_z) * scale_small
	var wind: float = float(wp.wind)
	var g_large := _wave_sum_derivatives(uv_large, time, wind) * (1.0 * scale_large)
	var g_medium := _wave_sum_derivatives(uv_medium, time * 1.1, wind + 0.3) * (0.5 * scale_medium)
	var g_small := _wave_sum_derivatives(uv_small, time * 1.2, wind - 0.2) * (0.2 * scale_small)
	const WAVE_SUM_RANGE := 2.8
	return (g_large + g_medium + g_small) * (float(wp.height) / WAVE_SUM_RANGE)


# --- Mesh creation ---


func _ensure_foam_noise_texture() -> NoiseTexture2D:
	if _foam_noise_texture != null:
		return _foam_noise_texture
	var tex := NoiseTexture2D.new()
	tex.width = 512
	tex.height = 512
	tex.seamless = true
	var noise := FastNoiseLite.new()
	noise.seed = 77231
	noise.frequency = 0.015
	noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	noise.fractal_octaves = 5
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	tex.noise = noise
	_foam_noise_texture = tex
	return tex


func _bind_foam_noise_to_material(shader_mat: ShaderMaterial) -> void:
	shader_mat.set_shader_parameter("foam_noise", _ensure_foam_noise_texture())
	shader_mat.set_shader_parameter("foam_noise_strength", 0.52)
	shader_mat.set_shader_parameter("foam_noise_scale", 0.085)


## Builds a 1D list of positions from 0 to extent with variable step: inner_step from 0 to inner_radius,
## then mid_step to mid_radius, then outer_step to extent.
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


## Variable LOD ocean mesh: high detail over tile world, coarser toward horizon.
func _create_ocean_variable_lod_mesh(world_size: float, ocean_half_extent: float, inner_subdiv: int) -> ArrayMesh:
	var inner_radius := world_size * 0.5
	var mid_radius := inner_radius + (ocean_half_extent - inner_radius) * 0.35
	var inner_step := world_size / float(inner_subdiv)
	var x_positions := _ocean_grid_axis_positions(inner_radius, mid_radius, ocean_half_extent, inner_step)
	var z_positions := _ocean_grid_axis_positions(inner_radius, mid_radius, ocean_half_extent, inner_step)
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


func _create_ocean_expanse_mesh() -> MeshInstance3D:
	var grid_size = world_grid.grid_size
	var tile_size = world_grid.TILE_SIZE
	var world_size = grid_size * tile_size

	const OCEAN_EXPANSE_SIZE: float = 5000.0
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "OceanExpanse"

	var ocean_half := OCEAN_EXPANSE_SIZE * 0.5
	var inner_subdiv := 120
	var ocean_mesh := _create_ocean_variable_lod_mesh(world_size, ocean_half, inner_subdiv)
	mesh_instance.mesh = ocean_mesh
	mesh_instance.position = Vector3(world_size / 2, WATER_LEVEL - 0.3, world_size / 2)

	var shader = load("res://game_rendering/shaders/water.gdshader")
	if shader:
		var shader_mat = ShaderMaterial.new()
		shader_mat.shader = shader
		shader_mat.set_shader_parameter("water_alpha", 0.78)
		shader_mat.set_shader_parameter("deep_color", Color(0.02, 0.05, 0.10, 0.95))
		shader_mat.set_shader_parameter("mid_color", Color(0.04, 0.08, 0.16, 0.92))
		shader_mat.set_shader_parameter("shallow_color", Color(0.06, 0.14, 0.22, 0.88))
		shader_mat.set_shader_parameter("foam_color", Color(1.0, 1.0, 1.0, 1.0))
		shader_mat.set_shader_parameter("wave_speed", 0.3)
		shader_mat.set_shader_parameter("wave_height", 1.5)
		shader_mat.set_shader_parameter("wave_frequency", 0.026)
		shader_mat.set_shader_parameter("ripple_speed", 0.6)
		shader_mat.set_shader_parameter("ripple_scale", 0.04)
		shader_mat.set_shader_parameter("ripple_frequency", 0.05)
		shader_mat.set_shader_parameter("foam_amount", 0.12)
		shader_mat.set_shader_parameter("foam_sharpness", 4.0)
		shader_mat.set_shader_parameter("metallic", 0.15)
		shader_mat.set_shader_parameter("roughness", 0.25)
		shader_mat.set_shader_parameter("sun_direction", Vector3(0.5, 0.707, 0.5))
		shader_mat.set_shader_parameter("sun_intensity", 0.04)
		shader_mat.set_shader_parameter("fade_center", Vector2(world_size / 2.0, world_size / 2.0))
		shader_mat.set_shader_parameter("map_radius", world_size * 0.5)
		shader_mat.set_shader_parameter("depth_fade_near", 50.0)
		shader_mat.set_shader_parameter("depth_fade_far", 1200.0)
		shader_mat.set_shader_parameter("map_edge_blend", 150.0)
		shader_mat.set_shader_parameter("horizon_fade_start", 1900.0)
		shader_mat.set_shader_parameter("horizon_fade_extent", 650.0)
		shader_mat.set_shader_parameter("reflection_plane_y", WATER_LEVEL)
		shader_mat.set_shader_parameter("use_depth_color_tint", true)
		shader_mat.set_shader_parameter("depth_color_consumption", Vector3(7.5, 22.0, 38.0))
		shader_mat.set_shader_parameter("show_grid", false)
		shader_mat.set_shader_parameter("tile_size", tile_size)
		shader_mat.set_shader_parameter("grid_line_color", Color(0.08, 0.12, 0.18, 0.7))
		shader_mat.set_shader_parameter("grid_line_width", 0.015)
		_bind_foam_noise_to_material(shader_mat)
		_apply_foam_toggles(shader_mat)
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

	var plane_mesh = PlaneMesh.new()
	plane_mesh.size = Vector2(world_size, world_size)
	plane_mesh.subdivide_width = 200
	plane_mesh.subdivide_depth = 200

	mesh_instance.mesh = plane_mesh
	mesh_instance.position = Vector3(world_size / 2, WATER_LEVEL - 0.3, world_size / 2)

	var shader = load("res://game_rendering/shaders/water.gdshader")
	if shader:
		var shader_mat = ShaderMaterial.new()
		shader_mat.shader = shader
		shader_mat.set_shader_parameter("deep_color", Color(0.05, 0.12, 0.22, 0.88))
		shader_mat.set_shader_parameter("mid_color", Color(0.10, 0.22, 0.34, 0.82))
		shader_mat.set_shader_parameter("shallow_color", Color(0.16, 0.32, 0.42, 0.76))
		shader_mat.set_shader_parameter("foam_color", Color(1.0, 1.0, 1.0, 1.0))
		shader_mat.set_shader_parameter("wave_speed", 0.3)
		shader_mat.set_shader_parameter("wave_height", 0.2)
		shader_mat.set_shader_parameter("wave_frequency", 0.012)
		shader_mat.set_shader_parameter("ripple_speed", 1.0)
		shader_mat.set_shader_parameter("ripple_scale", 0.06)
		shader_mat.set_shader_parameter("ripple_frequency", 0.08)
		shader_mat.set_shader_parameter("foam_amount", 0.1)
		shader_mat.set_shader_parameter("foam_sharpness", 6.0)
		shader_mat.set_shader_parameter("metallic", 0.2)
		shader_mat.set_shader_parameter("roughness", 0.15)
		shader_mat.set_shader_parameter("sun_direction", Vector3(0.5, 0.707, 0.5))
		shader_mat.set_shader_parameter("sun_intensity", 0.2)
		shader_mat.set_shader_parameter("reflection_plane_y", WATER_LEVEL)
		shader_mat.set_shader_parameter("show_grid", false)
		shader_mat.set_shader_parameter("tile_size", tile_size)
		shader_mat.set_shader_parameter("grid_line_color", Color(0.08, 0.12, 0.18, 0.7))
		shader_mat.set_shader_parameter("grid_line_width", 0.015)
		_bind_foam_noise_to_material(shader_mat)
		_apply_foam_toggles(shader_mat)
		mesh_instance.material_override = shader_mat
		print("WaterRenderer: Using advanced water shader with foam")
	else:
		var mat = StandardMaterial3D.new()
		mat.albedo_color = Color(0.08, 0.18, 0.28, 1.0)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
		mat.roughness = 0.05
		mat.metallic = 0.6
		mat.rim_enabled = true
		mat.rim = 0.3
		mesh_instance.material_override = mat
		print("WaterRenderer: Using fallback water material")

	return mesh_instance
