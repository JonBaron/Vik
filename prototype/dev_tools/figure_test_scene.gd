extends Node3D
## Test scene for procedurally modelled people (HumanGenerator): one row per kind of figure,
## each row a set of different generated people (body, hair, clothes). "Regenerer" makes new
## people; the pose button cycles through the poses.

@onready var _camera_controller: CameraController = $CameraController
@onready var figures_container: Node3D = $Figures

const ROWS: Array[String] = ["man", "woman", "elder_man", "elder_woman", "boy", "girl", "toddler", "crew"]
const ROW_NAMES: Dictionary = {
	"man": "Mann", "woman": "Kvinne", "elder_man": "Eldre mann", "elder_woman": "Eldre kvinne",
	"boy": "Gutt", "girl": "Jente", "toddler": "Småbarn", "crew": "Mannskap",
}
const PER_ROW: int = 10
const SPACING: float = 0.9
const ROW_SPACING: float = 1.9
const LABEL_FONT_SIZE_UI: int = 18

var _seed: int = 1
var _pose_index: int = 0
var _pose_btn: Button
var _family_mode := false
var _family_running := false
var _family_tick := 0
var _family_elapsed := 0.0
var _family_players: Array = []
var _family_status: Label
var _family_events := 0


func _ready() -> void:
	print("=== Figure Test Scene ===")
	_setup_environment()
	_setup_lighting()
	_create_ground()
	_create_figures()
	_create_ui()
	_setup_orbital_camera()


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
	env.ambient_light_color = Color(0.6, 0.6, 0.62)
	env.ambient_light_energy = 0.6

	env.ssao_enabled = true
	env.ssao_radius = 0.5
	env.ssao_intensity = 1.5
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
	sun.rotation_degrees = Vector3(-40, 25, 0)

	var fill_light = DirectionalLight3D.new()
	fill_light.name = "FillLight"
	fill_light.light_color = Color(0.7, 0.8, 1.0)
	fill_light.light_energy = 0.35
	fill_light.shadow_enabled = false
	fill_light.rotation_degrees = Vector3(-20, -140, 0)
	add_child(fill_light)


func _create_ground() -> void:
	var ground := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(PER_ROW * SPACING + 12.0, ROWS.size() * ROW_SPACING + 12.0)
	ground.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.56, 0.55)
	mat.roughness = 1.0
	ground.material_override = mat
	add_child(ground)


func _create_figures() -> void:
	for child in figures_container.get_children():
		figures_container.remove_child(child)
		child.queue_free()
	if _family_mode:
		_draw_families()
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	var pose: String = HumanPoses.names()[_pose_index]
	var seated := pose in HumanPoses.SEATED
	for r in ROWS.size():
		var z := (r - (ROWS.size() - 1) * 0.5) * ROW_SPACING
		var row_label := Label3D.new()
		row_label.text = ROW_NAMES[ROWS[r]]
		row_label.font_size = 18
		row_label.pixel_size = 0.001
		row_label.fixed_size = true
		row_label.outline_size = 5
		row_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row_label.position = Vector3(-(PER_ROW - 1) * 0.5 * SPACING - 0.7, 0.9, z)
		figures_container.add_child(row_label)
		for c in PER_ROW:
			var person := HumanGenerator.random_person(rng, ROWS[r], pose)
			person.position = Vector3((c - (PER_ROW - 1) * 0.5) * SPACING, 0.0, z)
			figures_container.add_child(person)
			if seated:
				var seat := MeshInstance3D.new()
				var box := BoxMesh.new()
				var h: float = person.get_meta("seat_height")
				box.size = Vector3(0.5, h, 0.38)
				seat.mesh = box
				seat.position = person.position + Vector3(0.0, h * 0.5, -0.06)
				figures_container.add_child(seat)


func _create_ui() -> void:
	var canvas = CanvasLayer.new()
	canvas.name = "UI"
	add_child(canvas)

	var container = Control.new()
	container.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(container)

	var title = Label.new()
	title.name = "TitleLabel"
	title.text = "Figurtest – prosedyrisk modellerte folk"
	title.position = Vector2(20, 20)
	title.add_theme_font_size_override("font_size", LABEL_FONT_SIZE_UI)
	container.add_child(title)

	var buttons := HBoxContainer.new()
	buttons.position = Vector2(20, 56)
	container.add_child(buttons)
	var new_btn := Button.new()
	new_btn.text = "Regenerer"
	new_btn.focus_mode = Control.FOCUS_NONE
	new_btn.pressed.connect(func():
		_seed += 1
		if _family_mode:
			_reset_families()
		_create_figures())
	buttons.add_child(new_btn)
	_pose_btn = Button.new()
	_pose_btn.focus_mode = Control.FOCUS_NONE
	_pose_btn.pressed.connect(_on_next_pose)
	buttons.add_child(_pose_btn)
	_update_pose_label()
	var family_btn := Button.new()
	family_btn.text = "Familier / figurer"
	family_btn.pressed.connect(func():
		_family_mode = not _family_mode
		_family_running = false
		if _family_mode:
			_reset_families()
		else:
			_family_status.text = ""
		_create_figures())
	buttons.add_child(family_btn)
	var step_btn := Button.new()
	step_btn.text = "+1 år"
	step_btn.pressed.connect(func():
		if _family_mode:
			_step_families())
	buttons.add_child(step_btn)
	var play_btn := Button.new()
	play_btn.text = "Auto / pause"
	play_btn.pressed.connect(func():
		if _family_mode:
			_family_running = not _family_running)
	buttons.add_child(play_btn)
	_family_status = Label.new()
	_family_status.position = Vector2(20, 100)
	container.add_child(_family_status)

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


func _on_next_pose() -> void:
	_pose_index = (_pose_index + 1) % HumanPoses.names().size()
	_update_pose_label()
	_create_figures()


func _update_pose_label() -> void:
	_pose_btn.text = "Positur: %s" % HumanPoses.names()[_pose_index]


func _setup_orbital_camera() -> void:
	if not _camera_controller:
		return
	var extent: float = maxf(PER_ROW * SPACING, ROWS.size() * ROW_SPACING) * 0.5 + 4.0
	_camera_controller.set_pan_bounds(-extent, extent, -extent, extent)
	_camera_controller.min_distance = 1.5
	_camera_controller.focus_on(Vector3(0.0, 0.5, 1.2))
	_camera_controller.distance = 13.5
	_camera_controller.pitch = 42.0
	_camera_controller.yaw = 0.0


func _go_to_start_screen() -> void:
	get_tree().change_scene_to_file("res://start_screen/start_screen.tscn")


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_ESCAPE or event.keycode == KEY_F5:
			_go_to_start_screen()


## Isolated test world: no changes to GameState or the actual session.
func _reset_families() -> void:
	_family_tick = 0
	_family_elapsed = 0.0
	_family_events = 0
	_family_players.clear()
	for i in range(2):
		var player := Player.new("demo_%d_%d" % [_seed, i])
		player.langhus_population = 2
		player.sync_families()
		for family in player.families:
			family.ensure_people(player.id, 0)
		_family_players.append(player)

func _process(delta: float) -> void:
	if not _family_mode or not _family_running:
		return
	_family_elapsed += delta
	if _family_elapsed >= 0.6:
		_family_elapsed = 0.0
		_step_families()

func _step_families() -> void:
	_family_tick += TurnClock.TICKS_PER_YEAR
	var contacts := {}
	contacts[_family_players[0].id] = [_family_players[1].id]
	contacts[_family_players[1].id] = [_family_players[0].id]
	var events := FamilyDemographics.advance(_family_players, _family_tick, contacts)
	_family_events += events.size()
	_create_figures()

func _draw_families() -> void:
	var alive := 0
	var households := 0
	var row := 0
	var displayed := 0
	for player in _family_players:
		for family in player.families:
			households += 1
			var col := 0
			for person in family.people:
				if not person.is_alive():
					continue
				alive += 1
				if row >= 8 or col >= 12:
					continue
				var age: float = person.age_years(_family_tick)
				var node := HumanGenerator.lifecycle_person(person.seed, age, person.sex, person.traits, family.looks_seed)
				node.position = Vector3((col - 5.5) * 0.9, 0, (row - 3.5) * 1.9)
				figures_container.add_child(node)
				var label := Label3D.new()
				label.text = "%s · %d" % [person.id.get_slice("/", 1), int(age)]
				label.font_size = 20
				label.pixel_size = 0.006
				label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
				label.position = node.position + Vector3(0, float(node.get_meta("height", 1.0)) + 0.15, 0)
				figures_container.add_child(label)
				col += 1
				displayed += 1
			row += 1
	_family_status.text = "År %d | %d hushold | %d personer (%d vist) | %d hendelser" % [700 + int(_family_tick / TurnClock.TICKS_PER_YEAR), households, alive, displayed, _family_events]
