extends Node
## Dev tool: build tile world from a heightmap PNG image.
## 1 pixel = 1 tile (32×32 m). Luminance → height; sea_level sets water line.

const CELL_SIZE_PX: int = 28
const LEFT_PANEL_WIDTH: int = 320
const HEIGHT_LAND_MAX: float = 150.0
const HEIGHT_SEA_DEEP: float = -80.0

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
var sea_level_spin: SpinBox
var file_dialog: FileDialog
var image_preview: TextureRect
var heightmap_preview: TextureRect


func _ready() -> void:
	_create_world_grid()
	_create_ui()
	print("HeightmapImageTest: Load PNG, set sea level, Last inn, Make save game. ESC tilbake.")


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

	# Heightmap interpretation preview (terrain as interpreted from image)
	var heightmap_lbl = Label.new()
	heightmap_lbl.text = "Tolkning som terreng:"
	heightmap_lbl.add_theme_font_size_override("font_size", 13)
	vbox.add_child(heightmap_lbl)
	var heightmap_panel = PanelContainer.new()
	var heightmap_bg = StyleBoxFlat.new()
	heightmap_bg.bg_color = Color(0.08, 0.08, 0.1, 1.0)
	heightmap_bg.set_corner_radius_all(4)
	heightmap_bg.set_content_margin_all(4)
	heightmap_panel.add_theme_stylebox_override("panel", heightmap_bg)
	heightmap_preview = TextureRect.new()
	heightmap_preview.custom_minimum_size = Vector2(280, 200)
	heightmap_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	heightmap_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	heightmap_panel.add_child(heightmap_preview)
	vbox.add_child(heightmap_panel)

	# Sea level
	vbox.add_child(HSeparator.new())
	var sea_lbl = Label.new()
	sea_lbl.text = "Havnivå (0–1)\nLavere = mer land"
	sea_lbl.add_theme_font_size_override("font_size", 13)
	sea_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(sea_lbl)

	sea_level_spin = SpinBox.new()
	sea_level_spin.min_value = 0.0
	sea_level_spin.max_value = 1.0
	sea_level_spin.step = 0.05
	sea_level_spin.value = 0.30
	vbox.add_child(sea_level_spin)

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
	hint.text = "1 pixel = 1 tile (32×32 m)\nESC tilbake"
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
	scroll_container.add_child(map_control)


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


func _update_heightmap_preview() -> void:
	if not heightmap_preview or not world_grid or world_grid.terrain.is_empty():
		return
	var gs := world_grid.grid_size
	var img := Image.create(gs, gs, false, Image.FORMAT_RGBA8)
	for x in range(gs):
		for y in range(gs):
			var tid: String = world_grid.terrain[x][y]
			var c: Color = _TERRAIN_COLORS.get(tid, Color(0.3, 0.3, 0.3))
			img.set_pixel(x, y, c)
	heightmap_preview.texture = ImageTexture.create_from_image(img)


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

	var sea_level: float = sea_level_spin.value
	var heightmap_data: Array = []

	for x in range(w):
		var row: Array = []
		for y in range(h):
			var c: Color = img.get_pixel(x, y)
			var lum: float = 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
			var height: float
			if lum < sea_level:
				height = lerpf(HEIGHT_SEA_DEEP, 0.0, lum / sea_level) if sea_level > 0 else HEIGHT_SEA_DEEP
			else:
				var t: float = (lum - sea_level) / (1.0 - sea_level) if sea_level < 1.0 else 1.0
				height = lerpf(0.0, HEIGHT_LAND_MAX, t)
			row.append(height)
		heightmap_data.append(row)

	var size := mini(w, h)
	size = clampi(size, 8, 48)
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
	world_grid.build_from_heightmap(heightmap_data)
	_update_map_size()
	if map_control:
		map_control.queue_redraw()
	_update_image_preview_from_image(img)
	_update_heightmap_preview()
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
			var height: float = world_grid.heightmap[x][y]
			var height_text: String = "H:%d" % int(height)
			map_control.draw_string(font, Vector2(px + 2, py + line_height), height_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)


func _on_make_save_game() -> void:
	if not world_grid or world_grid.terrain.is_empty():
		push_warning("HeightmapImageTest: Last inn et bilde først")
		return

	GameSession.setup_for_custom_world(world_grid, 0)
	if SaveSystem.save_game(world_grid):
		print("HeightmapImageTest: Save opprettet")
	else:
		push_error("HeightmapImageTest: Kunne ikke lagre")


func _go_to_start_screen() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().change_scene_to_file("res://start_screen/start_screen.tscn")


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_go_to_start_screen()
