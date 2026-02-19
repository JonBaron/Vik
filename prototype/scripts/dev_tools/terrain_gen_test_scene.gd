extends Node3D
## Dev tool: test landscape generation only (terrain + water, no meshes/trees).
## + / - buttons change tile size (meters per tile); terrain is regenerated.

const TILE_SIZE_STEP: float = 8.0
const TILE_SIZE_MIN: float = 16.0
const TILE_SIZE_MAX: float = 64.0
const DEFAULT_GRID_SIZE: int = 32

var world_grid: WorldGrid
var terrain_renderer: TerrainRenderer
var tile_size_label: Label
var _world_seed: int = 0

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	_world_seed = randi()
	_setup_environment()
	_create_world_and_terrain()
	_create_ui()
	_regenerate()
	_update_tile_size_label()
	print("TerrainGenTest: WASD move, scroll zoom, right-drag orbit, ESC back. +/- tile size.")


func _setup_environment() -> void:
	var env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky = Sky.new()
	var sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.35, 0.5, 0.75)
	sky_mat.sky_horizon_color = Color(0.55, 0.68, 0.82)
	sky_mat.ground_bottom_color = Color(0.88, 0.82, 0.72)
	sky_mat.ground_horizon_color = Color(0.55, 0.68, 0.82)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.65, 0.7)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.glow_enabled = true
	$WorldEnvironment.environment = env

	var light = $DirectionalLight3D
	light.light_color = Color(1.0, 0.98, 0.9)
	light.light_energy = 1.2
	light.shadow_enabled = true


func _create_world_and_terrain() -> void:
	var tile_world_script = load("res://scripts/game_engine/tiles/tile_world.gd") as GDScript
	world_grid = Node.new()
	world_grid.name = "WorldGrid"
	world_grid.set_script(tile_world_script)
	add_child(world_grid)
	world_grid.set_grid_size(DEFAULT_GRID_SIZE)
	world_grid.set_tile_size_meters(32.0)

	var terrain_script = load("res://scripts/game_rendering/terrain_renderer.gd") as GDScript
	terrain_renderer = Node3D.new()
	terrain_renderer.name = "TerrainRenderer"
	terrain_renderer.set_script(terrain_script)
	terrain_renderer.world_grid_path = NodePath("../WorldGrid")
	terrain_renderer.skip_foliage = true
	terrain_renderer.world_grid = world_grid
	add_child(terrain_renderer)


func _create_ui() -> void:
	var canvas = CanvasLayer.new()
	canvas.name = "UI"
	add_child(canvas)

	var vbox = VBoxContainer.new()
	vbox.position = Vector2(20, 20)
	vbox.add_theme_constant_override("separation", 8)
	canvas.add_child(vbox)

	var title = Label.new()
	title.text = "Landskapsgenerering (uten trær/meshes)"
	title.add_theme_font_size_override("font_size", 18)
	vbox.add_child(title)

	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	vbox.add_child(row)

	var minus_btn = Button.new()
	minus_btn.text = "−"
	minus_btn.custom_minimum_size = Vector2(44, 36)
	minus_btn.pressed.connect(_on_minus)
	row.add_child(minus_btn)

	tile_size_label = Label.new()
	tile_size_label.text = "Tile size: 32 m"
	tile_size_label.add_theme_font_size_override("font_size", 18)
	tile_size_label.size = Vector2(140, 0)
	row.add_child(tile_size_label)

	var plus_btn = Button.new()
	plus_btn.text = "+"
	plus_btn.custom_minimum_size = Vector2(44, 36)
	plus_btn.pressed.connect(_on_plus)
	row.add_child(plus_btn)

	var hint = Label.new()
	hint.text = "WASD flytt | Scroll zoom | Høyreklikk+dra roter | ESC tilbake"
	hint.add_theme_font_size_override("font_size", 14)
	hint.modulate = Color(0.85, 0.85, 0.85)
	vbox.add_child(hint)

	var close_btn = Button.new()
	close_btn.text = "Lukk"
	close_btn.position = Vector2(20, 0)
	close_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	close_btn.offset_left = -90
	close_btn.offset_top = 10
	close_btn.offset_right = -10
	close_btn.offset_bottom = 50
	close_btn.pressed.connect(_go_to_start_screen)
	canvas.add_child(close_btn)


func _on_minus() -> void:
	var t = world_grid.TILE_SIZE - TILE_SIZE_STEP
	world_grid.set_tile_size_meters(t)
	_update_tile_size_label()
	_regenerate()


func _on_plus() -> void:
	var t = world_grid.TILE_SIZE + TILE_SIZE_STEP
	world_grid.set_tile_size_meters(t)
	_update_tile_size_label()
	_regenerate()


func _update_tile_size_label() -> void:
	if tile_size_label and world_grid:
		tile_size_label.text = "Tile size: %d m" % int(world_grid.TILE_SIZE)


func _regenerate() -> void:
	terrain_renderer.clear_terrain()
	world_grid.generate_world(_world_seed)
	await get_tree().process_frame
	await terrain_renderer.generate_terrain()


func _go_to_start_screen() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().change_scene_to_file("res://scenes/start_screen/start_screen.tscn")


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_ESCAPE or event.keycode == KEY_F5:
			_go_to_start_screen()
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED if event.pressed else Input.MOUSE_MODE_VISIBLE)
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera.position.y = max(50.0, camera.position.y - 20.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera.position.y += 20.0
	if event is InputEventMouseMotion and Input.get_mouse_button_mask() & MOUSE_BUTTON_MASK_RIGHT:
		camera.rotate_y(-event.relative.x * 0.005)
		var up = camera.transform.basis.y
		camera.rotate_object_local(Vector3.RIGHT, -event.relative.y * 0.005)


func _process(delta: float) -> void:
	var move = Vector3.ZERO
	if Input.is_key_pressed(KEY_W):
		move -= camera.global_transform.basis.z
	if Input.is_key_pressed(KEY_S):
		move += camera.global_transform.basis.z
	if Input.is_key_pressed(KEY_A):
		move -= camera.global_transform.basis.x
	if Input.is_key_pressed(KEY_D):
		move += camera.global_transform.basis.x
	move.y = 0.0
	if move != Vector3.ZERO:
		camera.global_position += move.normalized() * 80.0 * delta
