extends Node
## Dev tool: 2D map view of WorldGrid (tile_world) for testing generate_world.
## Grid of cells colored by terrain type; each cell shows type, height. +/− change grid_size.

const DEFAULT_GRID_SIZE: int = 32
const GRID_SIZE_STEP: int = 4
const GRID_SIZE_MIN: int = 8
const GRID_SIZE_MAX: int = 48
const CELL_SIZE_PX: int = 56

var world_grid: WorldGrid
var grid_size_label: Label
var seed_label: Label
var map_control: Control
var scroll_container: ScrollContainer
var _world_seed: int = 0

# Terrain type ID -> Color for map cells
const _TERRAIN_COLORS: Dictionary = {
	"deep_sea": Color(0.05, 0.12, 0.35),
	"coast": Color(0.25, 0.45, 0.65),
	"hard_wood_forest": Color(0.12, 0.35, 0.18),
	"soft_wood_forest": Color(0.18, 0.42, 0.22),
	"bog": Color(0.38, 0.35, 0.30),
	"meadow": Color(0.45, 0.62, 0.35),
	"farmland": Color(0.72, 0.62, 0.42),
	"mountain": Color(0.45, 0.45, 0.48),
	"clearing": Color(0.55, 0.68, 0.45),
}


func _ready() -> void:
	_world_seed = randi()
	_create_world_grid()
	_create_ui()
	_create_map_view()
	_regenerate()
	_update_grid_size_label()
	_update_seed_label()
	print("TileWorldMapTest: 2D tile map. Use +/- grid, Ny seed, ESC back.")


func _create_world_grid() -> void:
	var tile_world_script = load("res://game_engine/tiles/tile_world.gd") as GDScript
	var wg = Node.new()
	wg.name = "WorldGrid"
	wg.set_script(tile_world_script)
	add_child(wg)
	world_grid = wg as WorldGrid
	world_grid.set_grid_size(DEFAULT_GRID_SIZE)
	world_grid.set_tile_size_meters(32.0)


var _canvas: CanvasLayer

func _create_ui() -> void:
	_canvas = CanvasLayer.new()
	_canvas.name = "UI"
	add_child(_canvas)

	var vbox = VBoxContainer.new()
	vbox.position = Vector2(20, 20)
	vbox.add_theme_constant_override("separation", 8)
	_canvas.add_child(vbox)

	var title = Label.new()
	title.text = "Tile world (2D kart – generate_world test)"
	title.add_theme_font_size_override("font_size", 18)
	vbox.add_child(title)

	# Row 1: Grid size − | label | +
	var row1 = HBoxContainer.new()
	row1.add_theme_constant_override("separation", 12)
	vbox.add_child(row1)
	var grid_minus = Button.new()
	grid_minus.text = "−"
	grid_minus.custom_minimum_size = Vector2(44, 36)
	grid_minus.pressed.connect(_on_grid_size_minus)
	row1.add_child(grid_minus)
	grid_size_label = Label.new()
	grid_size_label.text = "Grid: 32×32"
	grid_size_label.add_theme_font_size_override("font_size", 18)
	grid_size_label.size = Vector2(120, 0)
	row1.add_child(grid_size_label)
	var grid_plus = Button.new()
	grid_plus.text = "+"
	grid_plus.custom_minimum_size = Vector2(44, 36)
	grid_plus.pressed.connect(_on_grid_size_plus)
	row1.add_child(grid_plus)

	# Row 2: Seed | Ny seed
	var row2 = HBoxContainer.new()
	row2.add_theme_constant_override("separation", 12)
	vbox.add_child(row2)
	seed_label = Label.new()
	seed_label.text = "Seed: 0"
	seed_label.add_theme_font_size_override("font_size", 18)
	seed_label.size = Vector2(180, 0)
	row2.add_child(seed_label)
	var new_seed_btn = Button.new()
	new_seed_btn.text = "Ny seed"
	new_seed_btn.custom_minimum_size = Vector2(100, 36)
	new_seed_btn.pressed.connect(_on_new_seed)
	row2.add_child(new_seed_btn)

	var hint = Label.new()
	hint.text = "ESC tilbake"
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
	_canvas.add_child(close_btn)


func _create_map_view() -> void:
	scroll_container = ScrollContainer.new()
	scroll_container.name = "MapScroll"
	scroll_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll_container.offset_left = 20.0
	scroll_container.offset_top = 200.0
	scroll_container.offset_right = -20.0
	scroll_container.offset_bottom = -20.0
	_canvas.add_child(scroll_container)
	_canvas.move_child(scroll_container, 0)

	map_control = Control.new()
	map_control.name = "TileMapView"
	map_control.draw.connect(_on_map_draw)
	scroll_container.add_child(map_control)
	_update_map_size()
	scroll_container.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	scroll_container.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
}


func _update_map_size() -> void:
	if not world_grid or not map_control:
		return
	var s = world_grid.grid_size * CELL_SIZE_PX
	map_control.custom_minimum_size = Vector2(s, s)
	map_control.size = Vector2(s, s)


func _on_map_draw() -> void:
	if not world_grid or world_grid.terrain.is_empty():
		return
	var font = ThemeDB.fallback_font
	var font_size = 12
	var line_height = 14
	var gs = world_grid.grid_size
	for x in range(gs):
		for y in range(gs):
			var px = x * CELL_SIZE_PX
			var py = y * CELL_SIZE_PX
			var rect = Rect2(px, py, CELL_SIZE_PX, CELL_SIZE_PX)
			var terrain_id: String = world_grid.terrain[x][y]
			var cell_color: Color = _TERRAIN_COLORS.get(terrain_id, Color(0.3, 0.3, 0.3))
			map_control.draw_rect(rect, cell_color)
			# Border so cells are visible
			map_control.draw_rect(rect, Color(0.2, 0.2, 0.2, 0.5), false)
			var height: float = world_grid.heightmap[x][y]
			var tile_type = Tiles.get_by_id(terrain_id)
			var name_short: String = tile_type.Name if tile_type else terrain_id
			# Clip long names
			if name_short.length() > 6:
				name_short = name_short.substr(0, 5) + "…"
			map_control.draw_string(font, Vector2(px + 2, py + line_height), name_short, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
			map_control.draw_string(font, Vector2(px + 2, py + line_height * 2), "%.0f" % height, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
			map_control.draw_string(font, Vector2(px + 2, py + line_height * 3), "(%d,%d)" % [x, y], HORIZONTAL_ALIGNMENT_LEFT, -1, font_size - 2)


func _terrain_color(terrain_id: String) -> Color:
	return _TERRAIN_COLORS.get(terrain_id, Color(0.3, 0.3, 0.3))


func _on_grid_size_minus() -> void:
	var s = clampi(world_grid.grid_size - GRID_SIZE_STEP, GRID_SIZE_MIN, GRID_SIZE_MAX)
	world_grid.set_grid_size(s)
	_update_grid_size_label()
	_update_map_size()
	_regenerate()


func _on_grid_size_plus() -> void:
	var s = clampi(world_grid.grid_size + GRID_SIZE_STEP, GRID_SIZE_MIN, GRID_SIZE_MAX)
	world_grid.set_grid_size(s)
	_update_grid_size_label()
	_update_map_size()
	_regenerate()


func _on_new_seed() -> void:
	_world_seed = randi()
	_update_seed_label()
	_regenerate()


func _update_grid_size_label() -> void:
	if grid_size_label and world_grid:
		grid_size_label.text = "Grid: %d×%d" % [world_grid.grid_size, world_grid.grid_size]


func _update_seed_label() -> void:
	if seed_label:
		seed_label.text = "Seed: %d" % _world_seed


func _regenerate() -> void:
	world_grid.generate_world(_world_seed)
	if map_control:
		map_control.queue_redraw()


func _go_to_start_screen() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().change_scene_to_file("res://start_screen/start_screen.tscn")


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_go_to_start_screen()
