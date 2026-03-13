extends Node
## Dev tool: build tile world from a heightmap PNG image.
## 1 pixel = 1 tile (32×32 m). Colors mapped via gradient; min/max meter set height range.

const CELL_SIZE_PX: int = 20
const LEFT_PANEL_WIDTH: int = 320

# Gradient: position (0–1) -> Color. Based on CSS linear-gradient.
# First = lowest height, last = highest. Light blue (water) added for images that use it.
const _HEIGHT_GRADIENT: Array = [
	{"t": 0.0, "c": Color(0.65, 0.85, 0.95)},  # Light blue (lowest - water)
	{"t": 0.0053, "c": Color(0.757, 0.988, 0.698)},
	{"t": 0.1294, "c": Color(0.992, 1.0, 0.690)},
	{"t": 0.2544, "c": Color(0.039, 0.478, 0.110)},
	{"t": 0.3785, "c": Color(1.0, 0.765, 0.157)},
	{"t": 0.5052, "c": Color(0.580, 0.071, 0.071)},
	{"t": 0.6354, "c": Color(0.380, 0.184, 0.184)},
	{"t": 0.7604, "c": Color(0.408, 0.318, 0.184)},
	{"t": 0.875, "c": Color(0.604, 0.604, 0.604)},
	{"t": 1.0, "c": Color(1.0, 1.0, 1.0)},
]
const _GRADIENT_SAMPLES: int = 256
var _gradient_lut: Array = []

# Terrain type ID -> Color for map cells
const _TERRAIN_COLORS: Dictionary = {
	"deep_sea": Color(0.05, 0.12, 0.35),
	"coast": Color(0.25, 0.45, 0.65),
	"hard_wood_forest": Color(0.12, 0.35, 0.18),
	"soft_wood_forest": Color(0.18, 0.42, 0.22),
	"bog": Color(0.38, 0.35, 0.30),
	"meadow": Color(0.45, 0.62, 0.35),
	"farmland": Color(0.72, 0.62, 0.42),
	"rocks": Color(0.45, 0.45, 0.48),
}

var world_grid: WorldGrid
var map_control: Control
var scroll_container: ScrollContainer
var path_edit: LineEdit
var save_name_edit: LineEdit
var min_meter_spin: SpinBox
var max_meter_spin: SpinBox
var sea_level_spin: SpinBox
var file_dialog: FileDialog
var error_dialog: AcceptDialog
var image_preview: TextureRect
var heightmap_preview: TextureRect  ## Gradient bar between min/max
var heightmap_grid_preview: TextureRect  ## 2D extracted heightmap


func _ready() -> void:
	_build_gradient_lut()
	_create_world_grid()
	_create_ui()
	print("HeightmapImageTest: Load PNG, min/max meter, Last inn, Make save game. ESC tilbake.")


func _build_gradient_lut() -> void:
	_gradient_lut.clear()
	for i in _GRADIENT_SAMPLES:
		var t: float = float(i) / float(_GRADIENT_SAMPLES - 1)
		var c: Color = _sample_gradient(t)
		_gradient_lut.append({"t": t, "c": c})


func _sample_gradient(t: float) -> Color:
	for i in range(_HEIGHT_GRADIENT.size() - 1):
		var a = _HEIGHT_GRADIENT[i]
		var b = _HEIGHT_GRADIENT[i + 1]
		if t >= a.t and t <= b.t:
			var local: float = (t - a.t) / (b.t - a.t) if a.t != b.t else 1.0
			return a.c.lerp(b.c, local)
	return _HEIGHT_GRADIENT[-1].c


func _create_gradient_bar_texture(w: int, h: int) -> ImageTexture:
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for x in range(w):
		var t: float = float(x) / float(w - 1) if w > 1 else 1.0
		var c: Color = _sample_gradient(t)
		for y in range(h):
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


## Map pixel color to gradient position (0–1). Returns best-matching t.
func _color_to_gradient_position(c: Color) -> float:
	var best_t: float = 0.0
	var best_dist: float = INF
	var cv := Vector3(c.r, c.g, c.b)
	for entry in _gradient_lut:
		var ev := Vector3(entry.c.r, entry.c.g, entry.c.b)
		var d: float = cv.distance_to(ev)
		if d < best_dist:
			best_dist = d
			best_t = entry.t
	return best_t


func _create_world_grid() -> void:
	var tile_world_script = load("res://game_engine/tiles/tile_world.gd") as GDScript
	var wg = Node.new()
	wg.name = "WorldGrid"
	wg.set_script(tile_world_script)
	add_child(wg)
	world_grid = wg as WorldGrid
	world_grid.set_tile_size_meters(32.0)


func _create_ui() -> void:
	var canvas = CanvasLayer.new()
	canvas.name = "UI"
	add_child(canvas)

	var root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(root)

	var main_hbox = HBoxContainer.new()
	main_hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	main_hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	main_hbox.add_theme_constant_override("separation", 12)
	root.add_child(main_hbox)

	# Left panel
	var left_panel = PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(LEFT_PANEL_WIDTH, 0)
	left_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	var left_bg = StyleBoxFlat.new()
	left_bg.bg_color = Color(0.15, 0.15, 0.17, 0.98)
	left_bg.set_content_margin_all(12)
	left_panel.add_theme_stylebox_override("panel", left_bg)
	main_hbox.add_child(left_panel)

	var left_scroll = ScrollContainer.new()
	left_scroll.custom_minimum_size = Vector2(LEFT_PANEL_WIDTH - 24, 0)
	left_panel.add_child(left_scroll)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	left_scroll.add_child(vbox)

	var title = Label.new()
	title.text = "Høydeprofil fra bilde"
	title.add_theme_font_size_override("font_size", 18)
	vbox.add_child(title)

	vbox.add_child(HSeparator.new())

	# File path
	var path_lbl = Label.new()
	path_lbl.text = "Filbane (PNG):"
	path_lbl.add_theme_font_size_override("font_size", 13)
	vbox.add_child(path_lbl)

	path_edit = LineEdit.new()
	path_edit.placeholder_text = "Lim inn eller velg fil..."
	path_edit.add_theme_font_size_override("font_size", 12)
	vbox.add_child(path_edit)

	var open_btn = Button.new()
	open_btn.text = "Åpne bilde"
	open_btn.pressed.connect(_on_open_image)
	vbox.add_child(open_btn)

	# Image preview
	var preview_lbl = Label.new()
	preview_lbl.text = "Forhåndsvisning:"
	preview_lbl.add_theme_font_size_override("font_size", 13)
	vbox.add_child(preview_lbl)
	var preview_panel = PanelContainer.new()
	var preview_bg = StyleBoxFlat.new()
	preview_bg.bg_color = Color(0.08, 0.08, 0.1, 1.0)
	preview_bg.set_corner_radius_all(4)
	preview_bg.set_content_margin_all(4)
	preview_panel.add_theme_stylebox_override("panel", preview_bg)
	image_preview = TextureRect.new()
	image_preview.custom_minimum_size = Vector2(280, 200)
	image_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	preview_panel.add_child(image_preview)
	vbox.add_child(preview_panel)

	# Min/max meter with height profile gradient between
	vbox.add_child(HSeparator.new())
	var range_lbl = Label.new()
	range_lbl.text = "Min meter / Max meter\nHøydeområde for bildet"
	range_lbl.add_theme_font_size_override("font_size", 13)
	range_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(range_lbl)

	var range_hbox = HBoxContainer.new()
	range_hbox.add_theme_constant_override("separation", 8)
	min_meter_spin = SpinBox.new()
	min_meter_spin.min_value = -500.0
	min_meter_spin.max_value = 500.0
	min_meter_spin.step = 5.0
	min_meter_spin.value = -80.0
	min_meter_spin.custom_minimum_size = Vector2(90, 0)
	range_hbox.add_child(min_meter_spin)
	# Height profile gradient bar (min = left, max = right)
	heightmap_preview = TextureRect.new()
	heightmap_preview.custom_minimum_size = Vector2(100, 24)
	heightmap_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	heightmap_preview.stretch_mode = TextureRect.STRETCH_SCALE
	heightmap_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heightmap_preview.texture = _create_gradient_bar_texture(100, 24)
	range_hbox.add_child(heightmap_preview)
	max_meter_spin = SpinBox.new()
	max_meter_spin.min_value = -500.0
	max_meter_spin.max_value = 500.0
	max_meter_spin.step = 5.0
	max_meter_spin.value = 200.0
	max_meter_spin.custom_minimum_size = Vector2(90, 0)
	range_hbox.add_child(max_meter_spin)
	min_meter_spin.value_changed.connect(_on_range_changed)
	max_meter_spin.value_changed.connect(_on_range_changed)
	vbox.add_child(range_hbox)

	# Extracted heightmap preview (2D grid, shown after load)
	var heightmap_lbl = Label.new()
	heightmap_lbl.text = "Høydeprofil (ekstrahert):"
	heightmap_lbl.add_theme_font_size_override("font_size", 13)
	vbox.add_child(heightmap_lbl)
	var heightmap_panel = PanelContainer.new()
	var heightmap_bg = StyleBoxFlat.new()
	heightmap_bg.bg_color = Color(0.08, 0.08, 0.1, 1.0)
	heightmap_bg.set_corner_radius_all(4)
	heightmap_bg.set_content_margin_all(4)
	heightmap_panel.add_theme_stylebox_override("panel", heightmap_bg)
	heightmap_grid_preview = TextureRect.new()
	heightmap_grid_preview.custom_minimum_size = Vector2(280, 200)
	heightmap_grid_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	heightmap_grid_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	heightmap_panel.add_child(heightmap_grid_preview)
	vbox.add_child(heightmap_panel)

	# Sea level offset (m) - shifts water/land boundary in tile map
	vbox.add_child(HSeparator.new())
	var sea_lbl = Label.new()
	sea_lbl.text = "Vannstand (m)\nForskyvning av vann/land-grensesnitt"
	sea_lbl.add_theme_font_size_override("font_size", 13)
	sea_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(sea_lbl)
	sea_level_spin = SpinBox.new()
	sea_level_spin.min_value = -200.0
	sea_level_spin.max_value = 200.0
	sea_level_spin.step = 1.0
	sea_level_spin.value = 0.0
	sea_level_spin.custom_minimum_size = Vector2(90, 0)
	sea_level_spin.tooltip_text = "0 = vann under 0 m. +5 = vann under 5 m (mer vann). -5 = vann under -5 m (mindre vann)."
	vbox.add_child(sea_level_spin)
	sea_level_spin.value_changed.connect(_on_sea_level_changed)

	vbox.add_child(HSeparator.new())

	var save_name_lbl = Label.new()
	save_name_lbl.text = "Lagringsnavn"
	vbox.add_child(save_name_lbl)
	save_name_edit = LineEdit.new()
	save_name_edit.placeholder_text = "f.eks. Gokstad96"
	save_name_edit.custom_minimum_size = Vector2(200, 0)
	vbox.add_child(save_name_edit)

	vbox.add_child(HSeparator.new())

	var load_btn = Button.new()
	load_btn.text = "Last inn"
	load_btn.custom_minimum_size.y = 40
	load_btn.pressed.connect(_on_load_image)
	vbox.add_child(load_btn)

	var save_btn = Button.new()
	save_btn.text = "Make save game"
	save_btn.custom_minimum_size.y = 40
	save_btn.pressed.connect(_on_make_save_game)
	vbox.add_child(save_btn)

	vbox.add_child(HSeparator.new())
	var hint = Label.new()
	hint.text = "1 pixel = 1 tile (32×32 m)\nKlikk på land for å plassere langhus\nESC tilbake"
	hint.add_theme_font_size_override("font_size", 12)
	hint.modulate = Color(0.85, 0.85, 0.85)
	vbox.add_child(hint)

	var close_btn = Button.new()
	close_btn.text = "Lukk"
	close_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	close_btn.offset_left = -90
	close_btn.offset_top = 10
	close_btn.offset_right = -10
	close_btn.offset_bottom = 50
	close_btn.pressed.connect(_go_to_start_screen)
	root.add_child(close_btn)

	# Error dialog
	error_dialog = AcceptDialog.new()
	error_dialog.title = "Lagring feilet"
	root.add_child(error_dialog)

	# File dialog
	file_dialog = FileDialog.new()
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.filters = ["*.png ; PNG"]
	file_dialog.file_selected.connect(_on_file_selected)
	root.add_child(file_dialog)

	# Map view
	scroll_container = ScrollContainer.new()
	scroll_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll_container.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	scroll_container.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	main_hbox.add_child(scroll_container)

	map_control = Control.new()
	map_control.name = "TileMapView"
	map_control.draw.connect(_on_map_draw)
	map_control.gui_input.connect(_on_map_gui_input)
	map_control.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	scroll_container.add_child(map_control)


func _on_map_gui_input(event: InputEvent) -> void:
	if not world_grid or world_grid.terrain.is_empty():
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			var gs := world_grid.grid_size
			# North up: grid y=0 at top (matches preview and extracted height profile)
			var tile_x := int(mb.position.x / CELL_SIZE_PX)
			var tile_y := int(mb.position.y / CELL_SIZE_PX)
			if tile_x < 0 or tile_x >= gs or tile_y < 0 or tile_y >= gs:
				return
			var pos := Vector2i(tile_x, tile_y)
			if world_grid.terrain[pos.x][pos.y] in [Tiles.DeepSea.Id, Tiles.Coast.Id]:
				return
			# Toggle: if clicking on existing settlement (center or 3x3), remove it
			var to_remove: Vector2i = Vector2i(-1, -1)
			for s in world_grid.settlement_tiles:
				if abs(pos.x - s.x) <= 1 and abs(pos.y - s.y) <= 1:
					to_remove = s
					break
			if to_remove.x >= 0:
				world_grid.remove_settlement_at(to_remove)
			else:
				world_grid.add_settlement_at(pos)
			map_control.queue_redraw()
			_update_heightmap_preview()


func _on_open_image() -> void:
	file_dialog.popup_centered(Vector2i(600, 400))


func _update_image_preview(path: String) -> void:
	if not image_preview or path.is_empty() or not FileAccess.file_exists(path):
		return
	var img = Image.new()
	if img.load(path) != OK:
		return
	_update_image_preview_from_image(img)


func _update_image_preview_from_image(img: Image) -> void:
	if image_preview:
		image_preview.texture = ImageTexture.create_from_image(img)


func _on_range_changed(_val: float) -> void:
	_update_heightmap_preview()
	if map_control:
		map_control.queue_redraw()


func _on_sea_level_changed(_val: float) -> void:
	if world_grid and not world_grid.terrain.is_empty():
		world_grid.regenerate_terrain_from_heightmap({
			"sea_level_offset": sea_level_spin.value,
		})
	_on_range_changed(_val)


func _update_heightmap_preview() -> void:
	if not heightmap_grid_preview or not world_grid or world_grid.heightmap.is_empty():
		return
	var gs := world_grid.grid_size
	var min_m: float = min_meter_spin.value
	var max_m: float = max_meter_spin.value
	if min_m >= max_m:
		max_m = min_m + 1.0
	var img := Image.create(gs, gs, false, Image.FORMAT_RGBA8)
	for x in range(gs):
		for y in range(gs):
			var h: float = world_grid.heightmap[x][y]
			var t: float = (h - min_m) / (max_m - min_m) if max_m != min_m else 0.0
			t = clampf(t, 0.0, 1.0)
			var c: Color = _sample_gradient(t)
			img.set_pixel(x, y, c)
	heightmap_grid_preview.texture = ImageTexture.create_from_image(img)


func _on_file_selected(path: String) -> void:
	path_edit.text = path
	_update_image_preview(path)


func _on_load_image() -> void:
	var path: String = path_edit.text.strip_edges()
	if path.is_empty():
		push_warning("HeightmapImageTest: Ingen filbane angitt")
		return
	if not FileAccess.file_exists(path):
		push_warning("HeightmapImageTest: Fil finnes ikke: %s" % path)
		return

	var img = Image.new()
	var err = img.load(path)
	if err != OK:
		push_error("HeightmapImageTest: Kunne ikke laste bilde: %s" % path)
		return

	var w := img.get_width()
	var h := img.get_height()
	if w < 8 or h < 8:
		push_warning("HeightmapImageTest: Bilde for lite (min 8×8)")
		return

	var min_m: float = min_meter_spin.value
	var max_m: float = max_meter_spin.value
	if min_m >= max_m:
		max_m = min_m + 100.0
	var heightmap_data: Array = []

	for x in range(w):
		var row: Array = []
		for y in range(h):
			var c: Color = img.get_pixel(x, y)
			var t: float = _color_to_gradient_position(c)
			var height: float = lerpf(min_m, max_m, t)
			row.append(height)
		heightmap_data.append(row)

	var size := mini(w, h)
	size = clampi(size, 8, 96)
	# Crop to top-left size×size if image is larger
	if w > size or h > size:
		var cropped: Array = []
		for x in range(size):
			var row: Array = []
			for y in range(size):
				row.append(heightmap_data[x][y])
			cropped.append(row)
		heightmap_data = cropped

	world_grid.set_grid_size(size)
	var config := {
		"sea_level_offset": sea_level_spin.value,
		"skip_settlements": true
	}
	world_grid.build_from_heightmap(heightmap_data, config)
	_update_map_size()
	if map_control:
		map_control.queue_redraw()
	_update_image_preview_from_image(img)
	_update_heightmap_preview()
	if save_name_edit:
		save_name_edit.text = path.get_file().get_basename()
	print("HeightmapImageTest: Lastet %dx%d fra %s" % [size, size, path])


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
	var font_size = 10
	var line_height = 12
	var gs = world_grid.grid_size
	var settlement_candidates: Array = world_grid.settlement_tiles
	# North up: grid y=0 at top (matches preview and extracted height profile)
	for x in range(gs):
		for y in range(gs):
			var px = x * CELL_SIZE_PX
			var py = y * CELL_SIZE_PX
			var rect = Rect2(px, py, CELL_SIZE_PX, CELL_SIZE_PX)
			var pos = Vector2i(x, y)
			var is_settlement := false
			for c in settlement_candidates:
				if c == pos:
					is_settlement = true
					break
			var cell_color: Color = Color(1.0, 1.0, 1.0) if is_settlement else (_TERRAIN_COLORS[world_grid.terrain[x][y]] if world_grid.terrain[x][y] in _TERRAIN_COLORS else Color(0.3, 0.3, 0.3))
			map_control.draw_rect(rect, cell_color)
			map_control.draw_rect(rect, Color(0.2, 0.2, 0.2, 0.5), false)
			var raw_height: float = world_grid.heightmap[x][y]
			var display_height: int = int(raw_height - world_grid.get_sea_level_offset())
			var height_text: String = str(display_height)
			map_control.draw_string(font, Vector2(px + 2, py + line_height), height_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)


func _on_make_save_game() -> void:
	if not world_grid or world_grid.terrain.is_empty():
		_show_save_error("Last inn et bilde først.")
		return
	if world_grid.settlement_tiles.is_empty():
		_show_save_error("Plasser minst ett langhus (klikk på land) før lagring.")
		return

	var save_name: String = save_name_edit.text.strip_edges()
	if save_name.is_empty():
		save_name = path_edit.text.get_file().get_basename() if not path_edit.text.is_empty() else "heightmap"

	GameSession.setup_for_custom_world(world_grid, 0)
	var height_offset: float = sea_level_spin.value
	if SaveSystem.save_game(world_grid, save_name, height_offset):
		print("HeightmapImageTest: Save opprettet: %s" % save_name)
	else:
		_show_save_error("Kunne ikke lagre spillfilen.")
		return


func _show_save_error(message: String) -> void:
	error_dialog.dialog_text = message
	error_dialog.popup_centered()


func _go_to_start_screen() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().change_scene_to_file("res://start_screen/start_screen.tscn")


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_go_to_start_screen()
