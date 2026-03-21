extends Node3D
## Test scene showing all 12 figure outfit colors (ShipMaterials.TOP_STRAKE_COLORS).
## Each figure is created with FigureGenerator.create_figure() and placed in a 4x3 grid.

@onready var _camera_controller: CameraController = $CameraController
@onready var figures_container: Node3D = $Figures

# Figure layout: 4 columns x 3 rows, spacing in meters
const GRID_COLS: int = 4
const GRID_ROWS: int = 3
const GRID_SPACING: float = 1.8

# Same proportions as ship_crew_placer
const FIGURE_HEIGHT: float = 1.72
const FIGURE_WIDTH: float = 0.4

const LABEL_FONT_SIZE_UI: int = 18


func _ready() -> void:
	print("=== Figure Test Scene ===")
	_setup_environment()
	_setup_lighting()
	_create_figures()
	_create_ui()
	_setup_orbital_camera()
	print("Controls: Same as world camera (WASD pan, Q/E, R/F, Z/X, wheel, MMB/RMB). ESC back.")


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


func _create_figures() -> void:
	var colors: Array[Color] = ShipMaterials.TOP_STRAKE_COLORS
	for i in range(colors.size()):
		var fig = FigureGenerator.create_figure(FIGURE_HEIGHT, FIGURE_WIDTH, colors[i])
		fig.name = "Figure_%d" % (i + 1)
		var col = i % GRID_COLS
		var row = i / GRID_COLS
		# Center grid at origin: col 0..3 -> x negative to positive, row 0..2 -> z positive to negative
		fig.position = Vector3(
			(col - (GRID_COLS - 1) * 0.5) * GRID_SPACING,
			0.0,
			((GRID_ROWS - 1) * 0.5 - row) * GRID_SPACING
		)
		figures_container.add_child(fig)



func _create_ui() -> void:
	var canvas = CanvasLayer.new()
	canvas.name = "UI"
	add_child(canvas)

	var container = Control.new()
	container.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(container)

	var title = Label.new()
	title.name = "TitleLabel"
	title.text = "Figure test – 12 draktfarger (TOP_STRAKE_COLORS)"
	title.position = Vector2(20, 20)
	title.add_theme_font_size_override("font_size", LABEL_FONT_SIZE_UI)
	container.add_child(title)

	var help_label = Label.new()
	help_label.name = "HelpLabel"
	help_label.text = "Kamera som i verden (WASD/piler, Q/E, R/F, Z/X, hjul, MMB/RMB) | ESC – Tilbake"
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


func _setup_orbital_camera() -> void:
	if not _camera_controller:
		return
	var extent: float = maxf((GRID_COLS - 1) * GRID_SPACING * 0.5, 8.0) + 4.0
	_camera_controller.set_pan_bounds(-extent, extent, -extent, extent)
	_camera_controller.focus_on(Vector3(0.0, FIGURE_HEIGHT * 0.5, 0.0))
	_camera_controller.distance = 14.0
	_camera_controller.pitch = 45.0
	_camera_controller.yaw = 35.0


func _go_to_start_screen() -> void:
	get_tree().change_scene_to_file("res://start_screen/start_screen.tscn")


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_ESCAPE or event.keycode == KEY_F5:
			_go_to_start_screen()

