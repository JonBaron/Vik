extends Node3D
## Test scene for Ultimate Nature Pack by Quaternius (FBX): loads all FBX models
## from the pack, places them on a flat ground in a grid, and shows each filename with a Label3D.

const QuaterniusScale = preload("res://game_rendering/terrain/quaternius_scale.gd")
const QuaterniusBillboard = preload("res://game_rendering/terrain/quaternius_billboard.gd")
const QuaterniusSeasonColors = preload("res://game_rendering/terrain/quaternius_season_colors.gd")
const TerrainRenderer = preload("res://game_rendering/terrain/terrain_renderer.gd")

@onready var camera: Camera3D = $Camera3D

# Quaternius FBX folder (res:// path; spaces are valid)
const FBX_BASE_PATH: String = "res://game_rendering/world/assets/Ultimate Nature Pack by Quaternius/FBX/"

# Grid layout
const GRID_COLS: int = 8
const GRID_SPACING: float = 20.0  # Double spacing between assets
const BILLBOARD_OFFSET_X: float = 10.0  # Billboard placed to the right of model for comparison

# Ground plane size (4x)
const GROUND_SIZE_X: float = 400.0
const GROUND_SIZE_Z: float = 240.0

# Camera
var camera_target: Vector3 = Vector3.ZERO
var camera_distance: float = 60.0
var camera_angle: float = 0.3
var camera_pitch: float = 0.4
var camera_speed: float = 25.0

const LABEL_FONT_SIZE_UI: int = 18
const LABEL_3D_SCALE: float = 0.5  # Large so filename labels stay readable at grid distance

# Season cycle: runs through 8 phases like the actual game
const SEASON_INTERVAL: float = 2.0  # Faster in dev test to see 8 phases
const SEASON_TRANSITION_DURATION: float = 1.0
var phase_index: int = 0
var season_timer: float = 0.0
var foliage_materials: Array[StandardMaterial3D] = []
var foliage_is_deciduous: Array[bool] = []  # Parallel to foliage_materials
var billboard_materials: Array[ShaderMaterial] = []  # Texture billboards (when available)
var billboard_variants: Array[String] = []  # Parallel to billboard_materials
var title_label: Label
var ground_material: ShaderMaterial


func _ready() -> void:
	print("=== Nature Pack Test Scene (Quaternius FBX) ===")
	_setup_environment()
	_setup_lighting()
	_create_ground()
	_create_models_grid()
	_create_measurement_scale()
	_create_ui()
	_update_camera()
	_update_season_ui()
	print("Controls: WASD move, scroll zoom, right-click orbit, ESC back to main. Season cycle every 2s (green parts only).")


func _setup_environment() -> void:
	var env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky = Sky.new()
	var sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.4, 0.6, 0.9)
	sky_mat.sky_horizon_color = Color(0.7, 0.8, 0.95)
	sky_mat.ground_bottom_color = Color(0.2, 0.25, 0.3)
	sky_mat.ground_horizon_color = Color(0.5, 0.55, 0.6)
	sky_mat.sun_angle_max = 30.0
	sky.sky_material = sky_mat
	env.sky = sky

	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.48, 0.45, 0.42)
	env.ambient_light_energy = 0.45

	env.ssao_enabled = true
	env.ssao_radius = 1.0
	env.ssao_intensity = 2.0
	env.ssao_power = 1.5
	env.ssao_light_affect = 0.3
	env.glow_enabled = false
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0

	$WorldEnvironment.environment = env


func _setup_lighting() -> void:
	var sun = $DirectionalLight3D
	sun.light_color = Color(1.0, 0.95, 0.85)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.shadow_blur = 1.0
	sun.light_angular_distance = 1.0
	sun.rotation_degrees = Vector3(-35, 30, 0)

	var fill_light = DirectionalLight3D.new()
	fill_light.name = "FillLight"
	fill_light.light_color = Color(0.7, 0.8, 1.0)
	fill_light.light_energy = 0.3
	fill_light.shadow_enabled = false
	fill_light.rotation_degrees = Vector3(-20, -120, 0)
	add_child(fill_light)


func _create_ground() -> void:
	var ground = MeshInstance3D.new()
	ground.name = "Ground"
	var plane = PlaneMesh.new()
	plane.size = Vector2(GROUND_SIZE_X, GROUND_SIZE_Z)
	ground.mesh = plane
	ground.position = Vector3(0.0, 0.0, 0.0)
	var shader = load("res://game_rendering/shaders/terrain.gdshader")
	ground_material = ShaderMaterial.new()
	ground_material.shader = shader
	var initial_colors = TerrainRenderer.get_terrain_colors_for_phase(0)
	TerrainRenderer.set_terrain_colors(ground_material, initial_colors)
	
	# Pass some basic uniforms so the shader works stand-alone
	ground_material.set_shader_parameter("water_level", -10.0) # Hide water transition
	ground_material.set_shader_parameter("shore_low", -10.0)
	ground_material.set_shader_parameter("shore_high", -8.0)
	
	ground.material_override = ground_material
	add_child(ground)


func _create_measurement_scale() -> void:
	## 1m scale in center: alternating white/red boxes, each 1x1x1 m.
	const HEIGHT_M: int = 20
	var container = Node3D.new()
	container.name = "MeasurementScale"
	container.position = Vector3(0.0, 0.0, 0.0)
	add_child(container)
	var box_mesh = BoxMesh.new()
	box_mesh.size = Vector3(1.0, 1.0, 1.0)
	var mat_white = StandardMaterial3D.new()
	mat_white.albedo_color = Color(1.0, 1.0, 1.0)
	mat_white.roughness = 0.9
	var mat_red = StandardMaterial3D.new()
	mat_red.albedo_color = Color(0.9, 0.2, 0.2)
	mat_red.roughness = 0.9
	for i in range(HEIGHT_M):
		var box = MeshInstance3D.new()
		box.mesh = box_mesh
		box.position = Vector3(0.0, 0.5 + float(i), 0.0)
		box.material_override = mat_white if i % 2 == 0 else mat_red
		box.name = "Scale_%dm" % (i + 1)
		container.add_child(box)


func _get_fbx_files() -> PackedStringArray:
	var files: PackedStringArray = []
	var dir = DirAccess.open(FBX_BASE_PATH)
	if not dir:
		push_error("NaturePackTestScene: Could not open directory: %s" % FBX_BASE_PATH)
		return files
	var list = dir.get_files()
	for f in list:
		if f.to_lower().ends_with(".fbx"):
			files.append(f)
	files.sort()
	return files


## Calculate model height from its visual bounds (scaled). Returns height in world units.
func _get_model_height(instance: Node3D) -> float:
	var aabb := AABB()
	for child in instance.find_children("*", "GeometryInstance3D"):
		if child is GeometryInstance3D:
			var geo: GeometryInstance3D = child
			var mesh_aabb: AABB = geo.get_aabb()
			var global_aabb := geo.global_transform * mesh_aabb
			if aabb.size == Vector3.ZERO:
				aabb = global_aabb
			else:
				aabb = aabb.merge(global_aabb)
	return aabb.size.y if aabb.size.y > 0.0 else 1.0


func _create_models_grid() -> void:
	var fbx_files = _get_fbx_files()
	if fbx_files.is_empty():
		push_warning("NaturePackTestScene: No .fbx files found in %s" % FBX_BASE_PATH)
		camera_target = Vector3.ZERO
		return

	var models_container = Node3D.new()
	models_container.name = "Models"
	add_child(models_container)

	var labels_container = Node3D.new()
	labels_container.name = "Labels"
	add_child(labels_container)

	var count = fbx_files.size()
	var rows = int(ceil(count / float(GRID_COLS)))
	var grid_center_x = (GRID_COLS - 1) * GRID_SPACING * 0.5
	var grid_center_z = (rows - 1) * GRID_SPACING * 0.5

	for i in range(count):
		var filename = fbx_files[i]
		var col = i % GRID_COLS
		var row = i / GRID_COLS
		var pos = Vector3(
			col * GRID_SPACING - grid_center_x,
			0.0,
			row * GRID_SPACING - grid_center_z
		)

		var path = FBX_BASE_PATH.path_join(filename)
		var scene = load(path) as PackedScene
		if not scene:
			push_warning("NaturePackTestScene: Could not load: %s" % path)
			continue
		var instance = scene.instantiate()
		instance.position = pos
		instance.scale = Vector3(QuaterniusScale.ASSET_SCALE, QuaterniusScale.ASSET_SCALE, QuaterniusScale.ASSET_SCALE)
		instance.name = filename.get_basename()
		models_container.add_child(instance)
		var is_deciduous: bool = QuaterniusBillboard.is_deciduous_tree(filename)
		_apply_foliage_season_to_instance(instance, phase_index, is_deciduous)

		if QuaterniusBillboard.is_tree_with_billboard(filename):
			var variant: String = filename.get_basename()
			var billboard_pos: Vector3 = pos + Vector3(BILLBOARD_OFFSET_X, 0.0, 0.0)
			# Scale billboard to match actual mesh height
			var model_height: float = _get_model_height(instance)
			var billboard_base_height: float = QuaterniusBillboard.BILLBOARD_SIZE.y
			var bb_scale: float = model_height / billboard_base_height if billboard_base_height > 0.0 else 1.0
			if QuaterniusBillboard.has_textures():
				var mat: ShaderMaterial = QuaterniusBillboard.create_material_for_billboard(variant, phase_index, is_deciduous)
				var billboard: MeshInstance3D = MeshInstance3D.new()
				billboard.mesh = QuaterniusBillboard.create_mesh()
				var ground_y: float = QuaterniusBillboard.get_ground_offset(bb_scale)
				billboard.position = billboard_pos + Vector3(0.0, ground_y, 0.0)
				billboard.scale = Vector3(bb_scale, bb_scale, bb_scale)
				billboard.material_override = mat
				billboard.name = "Billboard_" + variant
				models_container.add_child(billboard)
				billboard_materials.append(mat)
				billboard_variants.append(variant)
			else:
				var season_color: Color = QuaterniusSeasonColors.get_foliage_color(phase_index, foliage_materials.size(), is_deciduous)
				var billboard: MeshInstance3D = QuaterniusBillboard.create_instance(billboard_pos, is_deciduous, bb_scale, season_color, foliage_materials)
				billboard.name = "Billboard_" + variant
				models_container.add_child(billboard)
				foliage_is_deciduous.append(is_deciduous)

		var label = _create_3d_label(filename)
		label.position = pos + Vector3(0.0, 2.0, GRID_SPACING * 0.4)
		label.name = "Label_%s" % filename.get_basename()
		labels_container.add_child(label)

	camera_target = Vector3(0.0, 4.0, 0.0)


func _is_green_material(mat: Material) -> bool:
	## Treat as foliage if green is dominant; exclude white/light gray (birch trunk) and brown.
	## Threshold 0.05: white (0.92,0.92,0.88) -> 0, birch trunk stays out; foliage (0.35,0.45,0.35) -> 0.10, in.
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


func _apply_foliage_season_to_instance(instance: Node, phase: int, is_deciduous: bool) -> void:
	for mesh_instance in _find_mesh_instances(instance):
		var mesh = mesh_instance.mesh
		if not mesh:
			continue
		for surface_idx in range(mesh.get_surface_count()):
			var orig_mat = mesh.surface_get_material(surface_idx)
			if not orig_mat or not _is_green_material(orig_mat):
				continue
			var mat = orig_mat.duplicate() as StandardMaterial3D
			# Use get_foliage_color_for_phase for proper phase-to-season mapping
			mat.albedo_color = QuaterniusSeasonColors.get_foliage_color_for_phase(phase, foliage_materials.size(), is_deciduous)
			mesh_instance.set_surface_override_material(surface_idx, mat)
			foliage_materials.append(mat)
			foliage_is_deciduous.append(is_deciduous)


func _apply_season(phase: int) -> void:
	for i in range(foliage_materials.size()):
		var is_deciduous: bool = foliage_is_deciduous[i] if i < foliage_is_deciduous.size() else true
		# Use get_foliage_color_for_phase for proper phase-to-season mapping (same as terrain_details.gd)
		foliage_materials[i].albedo_color = QuaterniusSeasonColors.get_foliage_color_for_phase(phase, i, is_deciduous)
	for i in range(billboard_materials.size()):
		var variant: String = billboard_variants[i] if i < billboard_variants.size() else ""
		var is_deciduous: bool = QuaterniusBillboard.is_deciduous_tree(variant + ".fbx")
		# Use SeasonPhase for billboard texture selection
		var texture_season: int = SeasonPhase.phase_to_billboard_season(phase)
		var tex: Texture2D = QuaterniusBillboard.get_texture(variant, texture_season)
		if tex:
			billboard_materials[i].set_shader_parameter("tree_texture", tex)
			billboard_materials[i].set_shader_parameter("use_texture", true)
			billboard_materials[i].set_shader_parameter("fallback_color", Color.WHITE)
		else:
			billboard_materials[i].set_shader_parameter("use_texture", false)
			billboard_materials[i].set_shader_parameter("fallback_color", QuaterniusSeasonColors.get_foliage_color_for_phase(phase, 0, is_deciduous))
	var terrain_colors = TerrainRenderer.get_terrain_colors_for_phase(phase)
	TerrainRenderer.set_terrain_colors(ground_material, terrain_colors)


func _apply_season_animated(phase: int) -> void:
	var start_colors: Array[Color] = []
	for i in range(foliage_materials.size()):
		start_colors.append(foliage_materials[i].albedo_color)
	var target_colors: Array[Color] = []
	for i in range(foliage_materials.size()):
		var is_deciduous: bool = foliage_is_deciduous[i] if i < foliage_is_deciduous.size() else true
		target_colors.append(QuaterniusSeasonColors.get_foliage_color_for_phase(phase, i, is_deciduous))
	
	var start_fallbacks: Array[Color] = []
	for mat in billboard_materials:
		start_fallbacks.append(TerrainRenderer._param_to_color(mat.get_shader_parameter("fallback_color")))
	var target_fallbacks: Array[Color] = []
	for i in range(billboard_materials.size()):
		var variant: String = billboard_variants[i] if i < billboard_variants.size() else ""
		var is_deciduous: bool = QuaterniusBillboard.is_deciduous_tree(variant + ".fbx")
		target_fallbacks.append(QuaterniusSeasonColors.get_foliage_color_for_phase(phase, 0, is_deciduous))
		
	var start_terrain = TerrainRenderer.get_current_terrain_colors(ground_material)
	var target_terrain = TerrainRenderer.get_terrain_colors_for_phase(phase)

	var tween = create_tween()
	tween.set_parallel(true)
	tween.tween_method(func(t: float) -> void:
		for i in range(foliage_materials.size()):
			if i < start_colors.size() and i < target_colors.size():
				foliage_materials[i].albedo_color = start_colors[i].lerp(target_colors[i], t)
		for i in range(billboard_materials.size()):
			if i < start_fallbacks.size() and i < target_fallbacks.size():
				billboard_materials[i].set_shader_parameter("fallback_color", start_fallbacks[i].lerp(target_fallbacks[i], t))
		
		var st = TerrainRenderer.lerp_terrain_colors(start_terrain, target_terrain, t)
		TerrainRenderer.set_terrain_colors(ground_material, st)
	, 0.0, 1.0, SEASON_TRANSITION_DURATION)
	tween.chain().tween_callback(func() -> void:
		_apply_season(phase)
	)


func _update_season_ui() -> void:
	if not title_label:
		return
	var phase_desc: String = SeasonPhase.get_phase_description(phase_index)
	var tex_info: String = " | Billboards: tekstur" if QuaterniusBillboard.has_textures() else " | Billboards: fallback-farge"
	title_label.text = "Nature Pack | Fase %d/8: %s (bytter om %.0fs)%s" % [phase_index, phase_desc, SEASON_INTERVAL, tex_info]


func _create_3d_label(text: String) -> Label3D:
	var label = Label3D.new()
	label.text = text
	label.font_size = int(160 * LABEL_3D_SCALE)
	label.outline_size = int(16 * LABEL_3D_SCALE)
	label.modulate = Color(1, 1, 0.9)
	label.outline_modulate = Color(0.1, 0.1, 0.1)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


func _create_ui() -> void:
	var canvas = CanvasLayer.new()
	canvas.name = "UI"
	add_child(canvas)

	var container = Control.new()
	container.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(container)

	title_label = Label.new()
	title_label.name = "TitleLabel"
	title_label.text = "Nature Pack - Quaternius (FBX)"
	title_label.position = Vector2(20, 20)
	title_label.add_theme_font_size_override("font_size", LABEL_FONT_SIZE_UI)
	container.add_child(title_label)

	var help_label = Label.new()
	help_label.name = "HelpLabel"
	help_label.text = "WASD - Flytt | Scroll - Zoom | Hoyreklikk+dra - Roter | ESC - Tilbake"
	help_label.position = Vector2(20, 0)
	help_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	help_label.position.y = -40
	help_label.add_theme_font_size_override("font_size", LABEL_FONT_SIZE_UI)
	container.add_child(help_label)

	var close_btn = Button.new()
	close_btn.name = "CloseBtn"
	close_btn.text = "Lukk"
	close_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	close_btn.offset_left = -90
	close_btn.offset_top = 10
	close_btn.offset_right = -10
	close_btn.offset_bottom = 50
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.pressed.connect(_go_to_start_screen)
	container.add_child(close_btn)


func _update_camera() -> void:
	var offset = Vector3(
		sin(camera_angle) * camera_distance,
		camera_distance * camera_pitch,
		cos(camera_angle) * camera_distance
	)
	camera.global_position = camera_target + offset
	camera.look_at(camera_target + Vector3(0, 1.0, 0))


func _go_to_start_screen() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().change_scene_to_file("res://start_screen/start_screen.tscn")


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_ESCAPE or event.keycode == KEY_F5:
			_go_to_start_screen()

	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			if event.pressed:
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
			else:
				Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera_distance = max(20.0, camera_distance - 5.0)
			_update_camera()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera_distance = min(200.0, camera_distance + 5.0)
			_update_camera()

	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		camera_angle += event.relative.x * 0.01
		camera_pitch = clamp(camera_pitch - event.relative.y * 0.005, 0.1, 2.0)
		_update_camera()


func _process(delta: float) -> void:
	season_timer += delta
	if season_timer >= SEASON_INTERVAL:
		season_timer = 0.0
		phase_index = (phase_index + 1) % 8
		_apply_season_animated(phase_index)
		_update_season_ui()

	var move_dir = Vector3.ZERO
	if Input.is_key_pressed(KEY_W):
		move_dir.z -= 1
	if Input.is_key_pressed(KEY_S):
		move_dir.z += 1
	if Input.is_key_pressed(KEY_A):
		move_dir.x -= 1
	if Input.is_key_pressed(KEY_D):
		move_dir.x += 1
	if Input.is_key_pressed(KEY_Q):
		move_dir.y -= 1
	if Input.is_key_pressed(KEY_E):
		move_dir.y += 1

	if move_dir != Vector3.ZERO:
		var forward = Vector3(sin(camera_angle), 0, cos(camera_angle))
		var right = Vector3(cos(camera_angle), 0, -sin(camera_angle))
		camera_target += forward * move_dir.z * camera_speed * delta
		camera_target += right * move_dir.x * camera_speed * delta
		camera_target.y += move_dir.y * camera_speed * delta

		_update_camera()
