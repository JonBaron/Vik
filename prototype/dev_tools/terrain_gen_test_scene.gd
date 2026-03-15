extends Node3D
## Dev tool: test TerrainRenderer. Choose fixed tile patterns or random generated world.
## Fixed: full-width horizontal stripes (repeating all terrain types). Generated: HeightmapGenerator like main game.

const TILE_SIZE_STEP: float = 8.0
const TILE_SIZE_MIN: float = 16.0
const TILE_SIZE_MAX: float = 64.0
const GRID_SIZE_DEFAULT: int = 92   # Half of WorldGrid.DEFAULT_GRID_SIZE for fast initial load
const GRID_SIZE_STEP: int = 4
const GRID_SIZE_MIN: int = 16
const GRID_SIZE_MAX: int = 128
const WATER_ALPHA_STEP: float = 0.1
const WATER_ALPHA_MIN: float = 0.1
const WATER_ALPHA_MAX: float = 1.0

const LANDSCAPE_FIXED: int = 0
const LANDSCAPE_GENERATED: int = 1
const LANDSCAPE_FOREST_ONLY: int = 2

var world_grid: WorldGrid
var terrain_renderer: TerrainRenderer
var tile_size_label: Label
var grid_size_label: Label
var water_cb: CheckBox
var grid_cb: CheckBox
var water_alpha_label: Label
var _water_alpha: float = 0.9
var _landscape_option: OptionButton
var _seed_label: Label
var _ny_seed_btn: Button
var _last_generated_seed: int = 0
var _camera_pos_label: Label
var _debug_label: Label
var _debug_update_timer: float = 0.0

@onready var camera: Camera3D = $Camera3D


func _ready() -> void:
	_setup_environment()
	_create_world_and_terrain()
	_create_ui()
	_regenerate()
	_update_tile_size_label()
	_update_grid_size_label()
	_update_water_alpha_label()
	_update_camera_pos_label()
	print("TerrainGenTest: Fixed test patterns. WASD move, scroll zoom, right-drag orbit, ESC back.")


func _setup_environment() -> void:
	var env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky = Sky.new()
	var sky_shader = load("res://game_rendering/shaders/sky_multistep.gdshader") as Shader
	var sky_mat = ShaderMaterial.new()
	sky_mat.shader = sky_shader
	# Multi-step colors (optional override; shader has defaults)
	sky_mat.set_shader_parameter("color_top", Color(0.35, 0.5, 0.75))
	sky_mat.set_shader_parameter("color_mid_sky", Color(0.45, 0.58, 0.78))
	sky_mat.set_shader_parameter("color_horizon", Color(0.55, 0.68, 0.82))
	sky_mat.set_shader_parameter("color_lower", Color(0.12, 0.18, 0.35))
	sky_mat.set_shader_parameter("color_bottom", Color(0.02, 0.04, 0.12))
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.65, 0.7)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.glow_enabled = true
	env.ssr_enabled = true
	env.ssr_max_steps = 64
	env.ssr_fade_in = 0.15
	env.ssr_fade_out = 2.0
	env.ssr_depth_tolerance = 0.2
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
	world_grid.set_grid_size(GRID_SIZE_DEFAULT)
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
	title.text = "Terrain renderer test"
	title.add_theme_font_size_override("font_size", 18)
	vbox.add_child(title)

	# Row 0: Landskap – fixed or generated
	var landscape_row = HBoxContainer.new()
	landscape_row.add_theme_constant_override("separation", 12)
	vbox.add_child(landscape_row)
	var landscape_lbl = Label.new()
	landscape_lbl.text = "Landskap:"
	landscape_lbl.add_theme_font_size_override("font_size", 16)
	landscape_row.add_child(landscape_lbl)
	_landscape_option = OptionButton.new()
	_landscape_option.add_item("Faste mønstre", LANDSCAPE_FIXED)
	_landscape_option.add_item("Generert kart", LANDSCAPE_GENERATED)
	_landscape_option.add_item("Kun skog", LANDSCAPE_FOREST_ONLY)
	_landscape_option.selected = LANDSCAPE_FIXED
	_landscape_option.item_selected.connect(_on_landscape_mode_changed)
	landscape_row.add_child(_landscape_option)
	_seed_label = Label.new()
	_seed_label.add_theme_font_size_override("font_size", 14)
	_seed_label.visible = false
	landscape_row.add_child(_seed_label)
	_ny_seed_btn = Button.new()
	_ny_seed_btn.text = "Ny seed"
	_ny_seed_btn.visible = false
	_ny_seed_btn.pressed.connect(_on_ny_seed)
	landscape_row.add_child(_ny_seed_btn)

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
	grid_size_label.text = "Grid: %d×%d" % [GRID_SIZE_DEFAULT, GRID_SIZE_DEFAULT]
	grid_size_label.add_theme_font_size_override("font_size", 18)
	grid_size_label.size = Vector2(120, 0)
	row2.add_child(grid_size_label)
	var grid_plus = Button.new()
	grid_plus.text = "+"
	grid_plus.custom_minimum_size = Vector2(44, 36)
	grid_plus.pressed.connect(_on_grid_size_plus)
	row2.add_child(grid_plus)

	# Row 3: Season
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

	# Row 5b: Grid (terrain + water)
	var grid_row = HBoxContainer.new()
	grid_row.add_theme_constant_override("separation", 8)
	vbox.add_child(grid_row)
	grid_cb = CheckBox.new()
	grid_cb.text = "Grid (terreng og vann)"
	grid_cb.button_pressed = false
	grid_cb.toggled.connect(_on_grid_toggled)
	grid_row.add_child(grid_cb)

	# Row 5c: Hav gjennomsiktighet (+ / -)
	var water_alpha_row = HBoxContainer.new()
	water_alpha_row.add_theme_constant_override("separation", 12)
	vbox.add_child(water_alpha_row)
	var wa_minus = Button.new()
	wa_minus.text = "−"
	wa_minus.custom_minimum_size = Vector2(44, 36)
	wa_minus.pressed.connect(_on_water_alpha_minus)
	water_alpha_row.add_child(wa_minus)
	water_alpha_label = Label.new()
	water_alpha_label.text = "Hav gjennomsiktighet: 78%"
	water_alpha_label.add_theme_font_size_override("font_size", 18)
	water_alpha_label.size = Vector2(220, 0)
	water_alpha_row.add_child(water_alpha_label)
	var wa_plus = Button.new()
	wa_plus.text = "+"
	wa_plus.custom_minimum_size = Vector2(44, 36)
	wa_plus.pressed.connect(_on_water_alpha_plus)
	water_alpha_row.add_child(wa_plus)

	# Row 6: Med trær
	var foliage_row = HBoxContainer.new()
	foliage_row.add_theme_constant_override("separation", 8)
	vbox.add_child(foliage_row)
	var foliage_cb = CheckBox.new()
	foliage_cb.text = "Med trær (regenerer ved +/-)"
	foliage_cb.button_pressed = false
	foliage_cb.toggled.connect(_on_foliage_toggled)
	foliage_row.add_child(foliage_cb)

	var hint = Label.new()
	hint.text = "WASD flytt | Scroll zoom | Høyreklikk+dra roter | ESC tilbake"
	hint.add_theme_font_size_override("font_size", 16)
	hint.modulate = Color(0.85, 0.85, 0.85)
	vbox.add_child(hint)

	_camera_pos_label = Label.new()
	_camera_pos_label.add_theme_font_size_override("font_size", 12)
	_camera_pos_label.modulate = Color(0.7, 0.7, 0.7)
	vbox.add_child(_camera_pos_label)

	_debug_label = Label.new()
	_debug_label.add_theme_font_size_override("font_size", 11)
	_debug_label.modulate = Color(0.6, 0.8, 0.6)
	vbox.add_child(_debug_label)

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


func _on_season(season_index: int) -> void:
	if terrain_renderer and terrain_renderer.terrain_mesh_instance:
		terrain_renderer.apply_season(season_index, true)


func _on_water_toggled(pressed: bool) -> void:
	terrain_renderer.set_water_visible(pressed)
	_apply_water_alpha()


func _on_water_alpha_minus() -> void:
	_water_alpha = clampf(_water_alpha - WATER_ALPHA_STEP, WATER_ALPHA_MIN, WATER_ALPHA_MAX)
	_update_water_alpha_label()
	_apply_water_alpha()


func _on_water_alpha_plus() -> void:
	_water_alpha = clampf(_water_alpha + WATER_ALPHA_STEP, WATER_ALPHA_MIN, WATER_ALPHA_MAX)
	_update_water_alpha_label()
	_apply_water_alpha()


func _apply_water_alpha() -> void:
	if not terrain_renderer:
		return
	var ocean = terrain_renderer.water_renderer.ocean_expanse_mesh_instance
	if ocean and ocean.material_override is ShaderMaterial:
		(ocean.material_override as ShaderMaterial).set_shader_parameter("water_alpha", _water_alpha)


func _update_water_alpha_label() -> void:
	if water_alpha_label:
		water_alpha_label.text = "Hav gjennomsiktighet: %d%%" % int(round(_water_alpha * 100.0))


func _on_grid_toggled(pressed: bool) -> void:
	terrain_renderer.set_grid_visible(pressed)


func _on_foliage_toggled(pressed: bool) -> void:
	terrain_renderer.skip_foliage = not pressed


func _update_tile_size_label() -> void:
	if tile_size_label and world_grid:
		tile_size_label.text = "Tile size: %d m" % int(world_grid.TILE_SIZE)


func _update_grid_size_label() -> void:
	if grid_size_label and world_grid:
		grid_size_label.text = "Grid: %d×%d" % [world_grid.grid_size, world_grid.grid_size]


## Default height per terrain type for test patterns (water below 0, land above).
## Kept modest so connecting geometry between tiles isn't too steep (less gray grid lines).
const _HEIGHT_DEEP_SEA: float = -30.0
const _HEIGHT_COAST: float = -2.0
const _HEIGHT_MEADOW: float = 2.0
const _HEIGHT_FOREST: float = 8.0
const _HEIGHT_BOG: float = 1.5
const _HEIGHT_FARMLAND: float = 3.0
const _HEIGHT_ROCKS: float = 40.0


func _set_tile(pos: Vector2i, terrain_id: String, height: float) -> void:
	world_grid.set_terrain_at(pos, terrain_id)
	world_grid.set_height_at(pos, height)


func _build_fixed_test_terrain() -> void:
	world_grid.set_grid_size(world_grid.grid_size)
	var g := world_grid.grid_size
	var half := g / 2
	# Full-width horizontal stripes across the ENTIRE map so billboard LOD can be tested.
	# Each terrain type gets 2 rows; pattern repeats if grid is tall enough.
	var stripe_types: Array[String] = [
		Tiles.DeepSea.Id, Tiles.Coast.Id, Tiles.Meadow.Id, Tiles.SoftWoodForest.Id,
		Tiles.HardWoodForest.Id, Tiles.Bog.Id, Tiles.Farmland.Id, Tiles.Rocks.Id
	]
	var stripe_heights: Array[float] = [
		_HEIGHT_DEEP_SEA, _HEIGHT_COAST, _HEIGHT_MEADOW, _HEIGHT_FOREST,
		_HEIGHT_FOREST, _HEIGHT_BOG, _HEIGHT_FARMLAND, _HEIGHT_ROCKS
	]
	for x in range(g):
		for y in range(g):
			var idx := (y / 2) % stripe_types.size()
			_set_tile(Vector2i(x, y), stripe_types[idx], stripe_heights[idx])


func _build_forest_only_terrain() -> void:
	world_grid.set_grid_size(world_grid.grid_size)
	var g := world_grid.grid_size
	for x in range(g):
		for y in range(g):
			_set_tile(Vector2i(x, y), Tiles.SoftWoodForest.Id, _HEIGHT_FOREST)


func _regenerate() -> void:
	# Camera far plane: when high above center, distance to corners can exceed diagonal.
	# Max dist = sqrt((map/2)^2 + height^2 + (map/2)^2); at height=10km that's ~10.2km for 96x96.
	var map_side: float = world_grid.grid_size * world_grid.TILE_SIZE
	var map_diagonal: float = map_side * sqrt(2.0)
	camera.far = max(4000.0, map_diagonal * 2.5)
	terrain_renderer.clear_terrain()
	var mode: int = _landscape_option.selected
	if mode == LANDSCAPE_GENERATED:
		_last_generated_seed = randi()
		world_grid.generate_world(_last_generated_seed, {})
		if _seed_label:
			_seed_label.text = "Seed: %d" % _last_generated_seed
			_seed_label.visible = true
		if _ny_seed_btn:
			_ny_seed_btn.visible = true
	else:
		if mode == LANDSCAPE_FOREST_ONLY:
			_build_forest_only_terrain()
		else:
			_build_fixed_test_terrain()
		if _seed_label:
			_seed_label.visible = false
		if _ny_seed_btn:
			_ny_seed_btn.visible = false
	await get_tree().process_frame
	await terrain_renderer.generate_terrain()
	# Reapply water visibility, grid, and water alpha after mesh is recreated
	if water_cb:
		terrain_renderer.set_water_visible(water_cb.button_pressed)
	if grid_cb:
		terrain_renderer.set_grid_visible(grid_cb.button_pressed)
	_apply_water_alpha()


func _on_landscape_mode_changed(_index: int) -> void:
	_regenerate()


func _on_ny_seed() -> void:
	if _landscape_option.selected == LANDSCAPE_GENERATED:
		_regenerate()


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
	_update_camera_pos_label()
	_debug_update_timer += delta
	if _debug_update_timer >= 0.5:
		_debug_update_timer = 0.0
		_update_debug_label()


func _update_camera_pos_label() -> void:
	if _camera_pos_label and camera:
		var p = camera.global_position
		var map_size: float = world_grid.grid_size * world_grid.TILE_SIZE
		_camera_pos_label.text = "Kamera: (%.0f, %.0f, %.0f)  Kart: %.0f×%.0f m  far=%.0f" % [p.x, p.y, p.z, map_size, map_size, camera.far]


func _update_debug_label() -> void:
	if not _debug_label or not terrain_renderer or not terrain_renderer.terrain_details:
		return
	var td = terrain_renderer.terrain_details
	if not td.has_method("get_debug_info"):
		_debug_label.text = "Debug: get_debug_info() ikke tilgjengelig"
		return
	var info: Dictionary = td.get_debug_info()
	var lines: PackedStringArray = []
	lines.append("--- Foliage Debug ---")
	lines.append("Chunk-modus: %s  Chunks lastet: %d" % [str(info.chunk_mode), info.chunks_loaded])
	lines.append("Billboard MMI-noder: %d  Instanser: %d" % [info.billboard_mmi_count, info.billboard_instance_count])
	lines.append("Billboard materialer: %d" % info.billboard_materials)
	lines.append("Billboard container: synlig=%s pos=(%.0f, %.0f, %.0f)" % [
		str(info.billboard_container_visible),
		info.billboard_container_pos.x, info.billboard_container_pos.y, info.billboard_container_pos.z])
	var foliage_children: int = terrain_renderer.foliage_container.get_child_count() if terrain_renderer.foliage_container else 0
	lines.append("Foliage container barn: %d" % foliage_children)
	_debug_label.text = "\n".join(lines)
