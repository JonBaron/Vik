extends Node3D
## Test scene for the procedural building generators: a 4x4 grid of log (laft) buildings with
## random parameters, smallest first. "Regenerer" makes a new set.

@onready var _camera_controller: CameraController = $CameraController
@onready var _buildings: Node3D = $Buildings

const GRID: int = 4
const CELL: float = 26.0
const LABEL_FONT_SIZE_UI: int = 18

var _seed: int = 1


func _ready() -> void:
	_setup_environment()
	_create_ground()
	_create_buildings()
	_create_ui()
	_setup_orbital_camera()


func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.4, 0.6, 0.9)
	sky_mat.sky_horizon_color = Color(0.7, 0.8, 0.95)
	sky_mat.ground_bottom_color = Color(0.2, 0.25, 0.3)
	sky_mat.ground_horizon_color = Color(0.5, 0.55, 0.6)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.ssao_enabled = true
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	$WorldEnvironment.environment = env
	var sun := $DirectionalLight3D as DirectionalLight3D
	sun.rotation_degrees = Vector3(-40, -35, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 200.0


func _create_ground() -> void:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(CELL * GRID + 40.0, CELL * GRID + 40.0)
	ground.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.36, 0.42, 0.24)
	mat.roughness = 1.0
	ground.material_override = mat
	add_child(ground)


func _create_buildings() -> void:
	for child in _buildings.get_children():
		child.queue_free()
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	var count := GRID * GRID
	var params: Array[Dictionary] = []
	for i in count:
		var size := (float(i) + rng.randf_range(-0.3, 0.3)) / float(count - 1)
		params.append(LogBuildingGenerator.random_params(rng, clampf(size, 0.0, 1.0)))
	params.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.length) * float(a.width) < float(b.length) * float(b.width))
	var origin := -CELL * (GRID - 1) * 0.5
	for i in count:
		var p := params[i]
		var building := LogBuildingGenerator.build(p)
		building.position = Vector3(origin + (i % GRID) * CELL, 0.0, origin + (i / GRID) * CELL)
		_buildings.add_child(building)
		var label := Label3D.new()
		label.text = "%d: %.1f × %.1f m\n%s, dør i %s" % [i + 1, p.length, p.width,
			"torvtak" if p.roof_type == "turf" else "bordtak", "langvegg" if p.door_wall == "long" else "gavl"]
		label.font_size = 16
		label.pixel_size = 0.001
		label.fixed_size = true
		label.outline_size = 5
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.position = Vector3(0.0, float(building.get_meta("ridge_height")) + 1.5, 0.0)
		building.add_child(label)


func _create_ui() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var container := Control.new()
	container.set_anchors_preset(Control.PRESET_FULL_RECT)
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(container)

	var title := Label.new()
	title.text = "Bygningstest – laftede bygninger (minst til størst)"
	title.position = Vector2(20, 20)
	title.add_theme_font_size_override("font_size", LABEL_FONT_SIZE_UI)
	container.add_child(title)

	var regen := Button.new()
	regen.text = "Regenerer"
	regen.position = Vector2(20, 56)
	regen.focus_mode = Control.FOCUS_NONE
	regen.pressed.connect(func():
		_seed += 1
		_create_buildings())
	container.add_child(regen)

	var help := Label.new()
	help.text = "Kamera som i verden (WASD/piler, Q/E, R/F, Z/X, hjul, MMB/RMB) | ESC – Tilbake"
	help.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	help.position = Vector2(20, -40)
	help.add_theme_font_size_override("font_size", LABEL_FONT_SIZE_UI)
	container.add_child(help)

	var close_btn := Button.new()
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
	var extent := CELL * GRID * 0.5 + 10.0
	_camera_controller.set_pan_bounds(-extent, extent, -extent, extent)
	_camera_controller.min_distance = 6.0
	_camera_controller.max_distance = 220.0
	_camera_controller.focus_on(Vector3(0.0, 2.0, 0.0))
	_camera_controller.distance = 115.0
	_camera_controller.pitch = 42.0
	_camera_controller.yaw = 20.0


func _go_to_start_screen() -> void:
	get_tree().change_scene_to_file("res://start_screen/start_screen.tscn")


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_go_to_start_screen()
