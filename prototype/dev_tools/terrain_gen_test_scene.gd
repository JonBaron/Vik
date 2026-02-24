extends Node3D
## Dev tool: test landscape generation only (terrain + water, no meshes/trees).
## + / - buttons change tile size (meters per tile); terrain is regenerated.

const TILE_SIZE_STEP: float = 8.0
const TILE_SIZE_MIN: float = 16.0
const TILE_SIZE_MAX: float = 64.0
const DEFAULT_GRID_SIZE: int = 32
const GRID_SIZE_STEP: int = 4
const GRID_SIZE_MIN: int = 8
const GRID_SIZE_MAX: int = 48

var world_grid: WorldGrid
var terrain_renderer: TerrainRenderer
var tile_size_label: Label
var grid_size_label: Label
var seed_label: Label
var water_cb: CheckBox
var _world_seed: int = 0

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	_world_seed = randi()
	_setup_environment()
	_create_world_and_terrain()
	_create_ui()
	_regenerate()
	_update_tile_size_label()
	_update_grid_size_label()
	_update_seed_label()
	print("TerrainGenTest: WASD move, scroll zoom, right-drag orbit, ESC back. Use UI for tile size, grid, seed, season.")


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
	var tile_world_script = load("res://game_engine/tiles/tile_world.gd") as GDScript
	var wg = Node.new()
	wg.name = "WorldGrid"
	wg.set_script(tile_world_script)
	add_child(wg)
	world_grid = wg as WorldGrid
	world_grid.set_grid_size(DEFAULT_GRID_SIZE)
	world_grid.set_tile_size_meters(32.0)

	var terrain_script = load("res://game_rendering/terrain/terrain_renderer.gd") as GDScript
	var tr = Node3D.new()
	tr.name = "TerrainRenderer"
	tr.set_script(terrain_script)
	tr.world_grid_path = NodePath("../WorldGrid")
	tr.skip_foliage = true
	tr.show_water = false  # Default off for terrain-only view
	tr.world_grid = world_grid
	add_child(tr)
	terrain_renderer = tr as TerrainRenderer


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

	# Row 1: Tile size
	var row1 = HBoxContainer.new()
	row1.add_theme_constant_override("separation", 12)
	vbox.add_child(row1)
	var minus_btn = Button.new()
	minus_btn.text = "−"
	minus_btn.custom_minimum_size = Vector2(44, 36)
	minus_btn.pressed.connect(_on_tile_size_minus)
	row1.add_child(minus_btn)
	tile_size_label = Label.new()
	tile_size_label.text = "Tile size: 32 m"
	tile_size_label.add_theme_font_size_override("font_size", 18)
	tile_size_label.size = Vector2(140, 0)
	row1.add_child(tile_size_label)
	var plus_btn = Button.new()
	plus_btn.text = "+"
	plus_btn.custom_minimum_size = Vector2(44, 36)
	plus_btn.pressed.connect(_on_tile_size_plus)
	row1.add_child(plus_btn)

	# Row 2: Grid size
	var row2 = HBoxContainer.new()
	row2.add_theme_constant_override("separation", 12)
	vbox.add_child(row2)
	var grid_minus = Button.new()
	grid_minus.text = "−"
	grid_minus.custom_minimum_size = Vector2(44, 36)
	grid_minus.pressed.connect(_on_grid_size_minus)
	row2.add_child(grid_minus)
	grid_size_label = Label.new()
	grid_size_label.text = "Grid: 32×32"
	grid_size_label.add_theme_font_size_override("font_size", 18)
	grid_size_label.size = Vector2(120, 0)
	row2.add_child(grid_size_label)
	var grid_plus = Button.new()
	grid_plus.text = "+"
	grid_plus.custom_minimum_size = Vector2(44, 36)
	grid_plus.pressed.connect(_on_grid_size_plus)
	row2.add_child(grid_plus)

	# Row 3: Seed + Ny seed
	var row3 = HBoxContainer.new()
	row3.add_theme_constant_override("separation", 12)
	vbox.add_child(row3)
	seed_label = Label.new()
	seed_label.text = "Seed: 0"
	seed_label.add_theme_font_size_override("font_size", 18)
	seed_label.size = Vector2(180, 0)
	row3.add_child(seed_label)
	var new_seed_btn = Button.new()
	new_seed_btn.text = "Ny seed"
	new_seed_btn.custom_minimum_size = Vector2(100, 36)
	new_seed_btn.pressed.connect(_on_new_seed)
	row3.add_child(new_seed_btn)

	# Row 4: Season
	var row4 = HBoxContainer.new()
	row4.add_theme_constant_override("separation", 8)
	vbox.add_child(row4)
	var season_lbl = Label.new()
	season_lbl.text = "Sesong:"
	season_lbl.add_theme_font_size_override("font_size", 16)
	row4.add_child(season_lbl)
	for i in range(4):
		var btn = Button.new()
		var names: Array[String] = ["Vinter", "Vår", "Sommer", "Høst"]
		btn.text = names[i]
		btn.custom_minimum_size = Vector2(70, 32)
		btn.pressed.connect(_on_season.bind(i))
		row4.add_child(btn)

	# Row 5: Vann (default off)
	var water_row = HBoxContainer.new()
	water_row.add_theme_constant_override("separation", 8)
	vbox.add_child(water_row)
	water_cb = CheckBox.new()
	water_cb.text = "Vann"
	water_cb.button_pressed = false
	water_cb.toggled.connect(_on_water_toggled)
	water_row.add_child(water_cb)

	# Row 6: Med trær
	var foliage_row = HBoxContainer.new()
	foliage_row.add_theme_constant_override("separation", 8)
	vbox.add_child(foliage_row)
	var foliage_cb = CheckBox.new()
	foliage_cb.text = "Med trær (regenerer ved +/- / Ny seed)"
	foliage_cb.button_pressed = false
	foliage_cb.toggled.connect(_on_foliage_toggled)
	foliage_row.add_child(foliage_cb)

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


func _on_tile_size_minus() -> void:
	var t = world_grid.TILE_SIZE - TILE_SIZE_STEP
	world_grid.set_tile_size_meters(t)
	_update_tile_size_label()
	_regenerate()


func _on_tile_size_plus() -> void:
	var t = world_grid.TILE_SIZE + TILE_SIZE_STEP
	world_grid.set_tile_size_meters(t)
	_update_tile_size_label()
	_regenerate()


func _on_grid_size_minus() -> void:
	var s = clampi(world_grid.grid_size - GRID_SIZE_STEP, GRID_SIZE_MIN, GRID_SIZE_MAX)
	world_grid.set_grid_size(s)
	_update_grid_size_label()
	_regenerate()


func _on_grid_size_plus() -> void:
	var s = clampi(world_grid.grid_size + GRID_SIZE_STEP, GRID_SIZE_MIN, GRID_SIZE_MAX)
	world_grid.set_grid_size(s)
	_update_grid_size_label()
	_regenerate()


func _on_new_seed() -> void:
	_world_seed = randi()
	_update_seed_label()
	_regenerate()


func _on_season(season_index: int) -> void:
	if terrain_renderer and terrain_renderer.terrain_mesh_instance:
		terrain_renderer.apply_season(season_index, true)


func _on_water_toggled(pressed: bool) -> void:
	terrain_renderer.set_water_visible(pressed)


func _on_foliage_toggled(pressed: bool) -> void:
	terrain_renderer.skip_foliage = not pressed


func _update_tile_size_label() -> void:
	if tile_size_label and world_grid:
		tile_size_label.text = "Tile size: %d m" % int(world_grid.TILE_SIZE)


func _update_grid_size_label() -> void:
	if grid_size_label and world_grid:
		grid_size_label.text = "Grid: %d×%d" % [world_grid.grid_size, world_grid.grid_size]


func _update_seed_label() -> void:
	if seed_label:
		seed_label.text = "Seed: %d" % _world_seed


func _regenerate() -> void:
	terrain_renderer.clear_terrain()
	world_grid.generate_world(_world_seed)
	await get_tree().process_frame
	await terrain_renderer.generate_terrain()
	# Reapply water visibility after mesh is recreated
	if water_cb:
		terrain_renderer.set_water_visible(water_cb.button_pressed)


func _go_to_start_screen() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().change_scene_to_file("res://start_screen/start_screen.tscn")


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
