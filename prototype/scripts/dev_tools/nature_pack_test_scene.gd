extends Node3D
## Test scene for Ultimate Nature Pack by Quaternius (FBX): loads all FBX models
## from the pack, places them on a flat ground in a grid, and shows each filename with a Label3D.

@onready var camera: Camera3D = $Camera3D

# Quaternius FBX folder (res:// path; spaces are valid)
const FBX_BASE_PATH: String = "res://assets/models/Ultimate Nature Pack by Quaternius/FBX/"

# Grid layout
const GRID_COLS: int = 8
const GRID_SPACING: float = 10.0

# Ground plane size
const GROUND_SIZE_X: float = 100.0
const GROUND_SIZE_Z: float = 60.0

# Camera
var camera_target: Vector3 = Vector3.ZERO
var camera_distance: float = 60.0
var camera_angle: float = 0.3
var camera_pitch: float = 0.4
var camera_speed: float = 25.0

const LABEL_FONT_SIZE_UI: int = 18
const LABEL_3D_SCALE: float = 0.015


func _ready() -> void:
	print("=== Nature Pack Test Scene (Quaternius FBX) ===")
	_setup_environment()
	_setup_lighting()
	_create_ground()
	_create_models_grid()
	_create_ui()
	_update_camera()
	print("Controls: WASD move, scroll zoom, right-click orbit, ESC back to main")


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
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.28, 0.38, 0.22)
	mat.roughness = 0.9
	ground.material_override = mat
	add_child(ground)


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
		instance.name = filename.get_basename()
		models_container.add_child(instance)

		var label = _create_3d_label(filename)
		label.position = pos + Vector3(0.0, 2.0, GRID_SPACING * 0.4)
		label.name = "Label_%s" % filename.get_basename()
		labels_container.add_child(label)

	camera_target = Vector3(0.0, 4.0, 0.0)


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

	var title = Label.new()
	title.name = "TitleLabel"
	title.text = "Nature Pack Test – Quaternius (FBX)"
	title.position = Vector2(20, 20)
	title.add_theme_font_size_override("font_size", LABEL_FONT_SIZE_UI)
	container.add_child(title)

	var help_label = Label.new()
	help_label.name = "HelpLabel"
	help_label.text = "WASD – Flytt | Scroll – Zoom | Høyreklikk+dra – Roter | ESC – Tilbake"
	help_label.position = Vector2(20, 0)
	help_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	help_label.position.y = -40
	help_label.add_theme_font_size_override("font_size", LABEL_FONT_SIZE_UI)
	container.add_child(help_label)


func _update_camera() -> void:
	var offset = Vector3(
		sin(camera_angle) * camera_distance,
		camera_distance * camera_pitch,
		cos(camera_angle) * camera_distance
	)
	camera.global_position = camera_target + offset
	camera.look_at(camera_target + Vector3(0, 1.0, 0))


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_ESCAPE or event.keycode == KEY_F5:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
			get_tree().change_scene_to_file("res://scenes/start_screen/start_screen.tscn")

	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			if event.pressed:
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
			else:
				Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera_distance = max(20.0, camera_distance - 5.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera_distance = min(200.0, camera_distance + 5.0)

	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		camera_angle += event.relative.x * 0.01
		camera_pitch = clamp(camera_pitch - event.relative.y * 0.005, 0.1, 2.0)
		_update_camera()


func _process(delta: float) -> void:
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
