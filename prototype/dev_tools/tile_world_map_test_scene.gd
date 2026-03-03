extends Node
## Dev tool: 2D map view of WorldGrid (tile_world) for testing generate_world.
## Grid of cells colored by terrain type; each cell shows type, height. +/− change grid_size.
## Default from WorldGrid; dev tool can test any size in [GRID_SIZE_MIN, GRID_SIZE_MAX].

const GRID_SIZE_STEP: int = 4
const GRID_SIZE_MIN: int = 8
const GRID_SIZE_MAX: int = 48
const CELL_SIZE_PX: int = 28
const LEFT_PANEL_WIDTH: int = 380

# Heightmap defaults from HeightmapGenerator (single source of truth)
var _hm_defaults: Dictionary = {}

# Hjelpetekster for hvert parameter
const _HM_HELP: Dictionary = {
	"main_count_min": "Minimum antall store øyer.",
	"main_count_max": "Maksimum antall store øyer.",
	"main_radius_frac": "Radius for store øyer (andel av kartstørrelse). Lavere = plass til flere øyer.",
	"main_min_dist_mult": "Min. avstand mellom øyer (× radius). Høyere = mer plass mellom dem.",
	"main_elongation": "Langstrakt form: lang akse / kort akse. 1.0 = sirkel, 2.0 = dobbelt så lang.",
	"main_angle_bias": "Retning på lang akse i radianer. -0.52 ≈ NV-SØ (Vestland-stil).",
	"main_angle_var": "Seed-drevet variasjon av vinkelen (±radianer).",
	"med_count_min": "Minimum antall mellomstore øyer.",
	"med_count_max": "Maksimum antall mellomstore øyer.",
	"med_radius_frac_min": "Min radius for mellomstore øyer (andel av kartstørrelse).",
	"med_radius_frac_max": "Maks radius for mellomstore øyer (andel av kartstørrelse).",
	"skaer_count_min": "Minimum antall skjær (bitte små øyer/steiner).",
	"skaer_count_max": "Maksimum antall skjær.",
	"skaer_radius_min": "Minste skjærradius i tiles.",
	"skaer_radius_max": "Største skjærradius i tiles.",
	"skaer_scatter_range": "Spredning utover hovedøyas kant (multiplikator av radius). 0 = rett på kanten.",
	"shore_threshold": "Feltverdi ved vannlinjen. Lavere = større øyer.",
	"height_land_max": "Maks høyde på land i meter.",
	"height_sea_deep": "Havdybde langt fra øyer (meter, negativ).",
	"height_sea_edge": "Høyde ved kartkanten (meter, negativ).",
	"edge_falloff_start": "Hvor langt fra sentrum kantfade starter (andel av maks avstand).",
	"fbm_freq": "FBM-støyfrekvens for kystformvariasjon. Lavere = glattere.",
	"warp_strength": "Domain warp styrke (tiles). Høyere = mer organiske kystlinjer.",
	"coast_noise": "FBM-bidrag til vannlinjen. Høyere = mer ujevn strand.",
	"meadow_slope_thresh": "Maks høydeforskjell (m) med nabo for å bli eng. Lavere = bare helt flatt.",
	"meadow_h_min": "Nedre høydegrense for eng-soner (m).",
	"meadow_h_max": "Øvre høydegrense for eng-soner (m).",
	"meadow_target": "Målhøyde for flating av eng-soner (m).",
	"meadow_flatten": "Blend-styrke mot målhøyde (0–1). Høyere = flatere eng.",
	"ridged_freq": "Frekvens for ridged noise langs kysten (skjær-tekstur).",
	"coast_detail_r": "Radius (tiles) rundt kysten der detalj-støy legges til.",
	"detail_amp": "Amplitude på kystdetalj-støy (meter).",
	"smooth_iters": "Antall glattepass på overgangen land–vann.",
}

var world_grid: WorldGrid
var grid_size_label: Label
var seed_label: Label
var map_control: Control
var scroll_container: ScrollContainer
var _world_seed: int = 0
var _heightmap_spinboxes: Dictionary = {}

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


func _ready() -> void:
	_world_seed = randi()
	_hm_defaults = HeightmapGenerator.get_default_config()
	_create_world_grid()
	_create_ui()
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
	world_grid.set_grid_size(WorldGrid.DEFAULT_GRID_SIZE)
	world_grid.set_tile_size_meters(32.0)


var _canvas: CanvasLayer
var _root_control: Control

func _create_ui() -> void:
	_canvas = CanvasLayer.new()
	_canvas.name = "UI"
	add_child(_canvas)

	_root_control = Control.new()
	_root_control.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root_control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_canvas.add_child(_root_control)

	var main_hbox = HBoxContainer.new()
	main_hbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	main_hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	main_hbox.add_theme_constant_override("separation", 12)
	_root_control.add_child(main_hbox)

	# Venstre panel: parametre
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
	vbox.add_theme_constant_override("separation", 8)
	left_scroll.add_child(vbox)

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
	grid_size_label.text = "Grid: %d×%d" % [WorldGrid.DEFAULT_GRID_SIZE, WorldGrid.DEFAULT_GRID_SIZE]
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

	# Heightmap params – grouped by code section, matching heightmap_generator.gd constants
	vbox.add_child(HSeparator.new())

	# Ranges: [min, max, step] – must always contain the constant's default value
	var hm_ranges: Dictionary = {
		# ── Main islands (MAIN_*) ─────────────────────────────────────────────
		"main_count_min":      [1,     10,    1],
		"main_count_max":      [1,     10,    1],
		"main_radius_frac":    [0.05,  0.50,  0.01],
		"main_min_dist_mult":  [0.5,   6.0,   0.1],
		"main_elongation":     [1.0,   5.0,   0.1],
		"main_angle_bias":     [-3.14, 3.14,  0.05],
		"main_angle_var":      [0.0,   2.0,   0.05],
		# ── Medium islands (MED_*) ────────────────────────────────────────────
		"med_count_min":       [0,     15,    1],
		"med_count_max":       [0,     20,    1],
		"med_radius_frac_min": [0.02,  0.40,  0.01],
		"med_radius_frac_max": [0.02,  0.50,  0.01],
		# ── Skjær (SKAER_*) ───────────────────────────────────────────────────
		"skaer_count_min":     [0,     50,    1],
		"skaer_count_max":     [0,     80,    1],
		"skaer_radius_min":    [0.1,   15.0,  0.1],
		"skaer_radius_max":    [0.1,   20.0,  0.5],
		"skaer_scatter_range": [0.0,   3.0,   0.05],
		# ── Height (SHORE_THRESHOLD, HEIGHT_*) ───────────────────────────────
		"shore_threshold":     [0.05,  5.0,   0.05],
		"height_land_max":     [10.0,  400.0, 5.0],
		"height_sea_deep":     [-300.0, 0.0,  5.0],
		"height_sea_edge":     [-300.0, 0.0,  5.0],
		"edge_falloff_start":  [0.05,  1.0,   0.01],
		# ── Shape noise (FBM_FREQ, WARP_*) ────────────────────────────────────
		"fbm_freq":            [0.001, 0.3,   0.005],
		"warp_strength":       [0.0,   20.0,  0.5],
		"coast_noise":         [0.0,   2.0,   0.05],
		# ── Meadow / eng (MEADOW_*) ───────────────────────────────────────────
		"meadow_slope_thresh": [0.1,   15.0,  0.1],
		"meadow_h_min":        [0.0,   30.0,  0.5],
		"meadow_h_max":        [1.0,   80.0,  1.0],
		"meadow_target":       [0.0,   30.0,  0.5],
		"meadow_flatten":      [0.0,   1.0,   0.05],
		# ── Coast ridged detail (RIDGED_*, COAST_DETAIL_*) ────────────────────
		"ridged_freq":         [0.01,  0.8,   0.01],
		"coast_detail_r":      [0.5,   15.0,  0.5],
		"detail_amp":          [0.0,   40.0,  0.5],
		# ── Smoothing (SMOOTH_ITERS) ──────────────────────────────────────────
		"smooth_iters":        [0,     8,     1],
	}

	# Groups matching the sections in heightmap_generator.gd
	var hm_groups: Array = [
		["Øyer – Hoved  (MAIN_*)",         ["main_count_min", "main_count_max", "main_radius_frac", "main_min_dist_mult", "main_elongation", "main_angle_bias", "main_angle_var"]],
		["Øyer – Mellomstore  (MED_*)",     ["med_count_min", "med_count_max", "med_radius_frac_min", "med_radius_frac_max"]],
		["Skjær  (SKAER_*)",               ["skaer_count_min", "skaer_count_max", "skaer_radius_min", "skaer_radius_max", "skaer_scatter_range"]],
		["Høyde  (SHORE / HEIGHT_*)",       ["shore_threshold", "height_land_max", "height_sea_deep", "height_sea_edge", "edge_falloff_start"]],
		["Støy / kyst  (FBM / WARP_*)",    ["fbm_freq", "warp_strength", "coast_noise"]],
		["Eng  (MEADOW_*)",                 ["meadow_slope_thresh", "meadow_h_min", "meadow_h_max", "meadow_target", "meadow_flatten"]],
		["Kystdetalj  (RIDGED_* / DETAIL)", ["ridged_freq", "coast_detail_r", "detail_amp"]],
		["Glatt  (SMOOTH_*)",              ["smooth_iters"]],
	]

	for group in hm_groups:
		var section_lbl = Label.new()
		section_lbl.text = group[0]
		section_lbl.add_theme_font_size_override("font_size", 13)
		section_lbl.modulate = Color(0.9, 0.82, 0.55)
		section_lbl.add_theme_constant_override("shadow_offset_x", 0)
		vbox.add_child(section_lbl)

		for key: String in group[1]:
			var row = VBoxContainer.new()
			row.add_theme_constant_override("separation", 1)
			var row_top = HBoxContainer.new()
			row_top.add_theme_constant_override("separation", 8)
			var lbl = Label.new()
			lbl.text = key
			lbl.add_theme_font_size_override("font_size", 12)
			lbl.custom_minimum_size = Vector2(162, 0)
			row_top.add_child(lbl)
			var sb = SpinBox.new()
			sb.custom_minimum_size = Vector2(88, 0)
			var r: Array = hm_ranges[key]
			sb.min_value = r[0]
			sb.max_value = r[1]
			sb.step = r[2]
			sb.value = _hm_defaults[key]
			sb.value_changed.connect(_on_heightmap_param_changed)
			_heightmap_spinboxes[key] = sb
			row_top.add_child(sb)
			row.add_child(row_top)
			var help_lbl = Label.new()
			help_lbl.text = _HM_HELP.get(key, "")
			help_lbl.add_theme_font_size_override("font_size", 11)
			help_lbl.modulate = Color(0.65, 0.65, 0.68)
			help_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			help_lbl.custom_minimum_size = Vector2(LEFT_PANEL_WIDTH - 48, 0)
			row.add_child(help_lbl)
			vbox.add_child(row)

		vbox.add_child(HSeparator.new())

	var reset_params_btn = Button.new()
	reset_params_btn.text = "Reset params to code"
	reset_params_btn.pressed.connect(_reset_params_to_code)
	vbox.add_child(reset_params_btn)

	var hint = Label.new()
	hint.text = "ESC tilbake"
	hint.add_theme_font_size_override("font_size", 14)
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
	_root_control.add_child(close_btn)

	# Høyre panel: tile-kart
	scroll_container = ScrollContainer.new()
	scroll_container.name = "MapScroll"
	scroll_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll_container.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	scroll_container.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	main_hbox.add_child(scroll_container)

	map_control = Control.new()
	map_control.name = "TileMapView"
	map_control.draw.connect(_on_map_draw)
	scroll_container.add_child(map_control)
	_update_map_size()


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
	# Chosen settlements (min 5 tiles apart) – same logic as GameSession.start_new_game
	var settlement_candidates: Array = []
	if world_grid.has_method("get_meadow_adjacent_to_coast_candidates") and world_grid.has_method("pick_settlement_positions_from_candidates"):
		var cands: Array = world_grid.get_meadow_adjacent_to_coast_candidates()
		settlement_candidates = world_grid.pick_settlement_positions_from_candidates(cands, 5, 5.0)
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
			# Border so cells are visible
			map_control.draw_rect(rect, Color(0.2, 0.2, 0.2, 0.5), false)
			var height: float = world_grid.heightmap[x][y]
			var height_text: String = "H:%d" % int(height)
			map_control.draw_string(font, Vector2(px + 2, py + line_height), height_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)


func _terrain_color(terrain_id: String) -> Color:
	return _TERRAIN_COLORS[terrain_id] if terrain_id in _TERRAIN_COLORS else Color(0.3, 0.3, 0.3)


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


func _build_heightmap_config() -> Dictionary:
	var cfg: Dictionary = {}
	for key in _heightmap_spinboxes:
		var sb: SpinBox = _heightmap_spinboxes[key]
		if key == "smooth_iterations":
			cfg[key] = int(sb.value)
		else:
			cfg[key] = float(sb.value)
	return cfg


func _regenerate() -> void:
	var cfg = _build_heightmap_config()
	world_grid.generate_world(_world_seed, cfg)
	if map_control:
		map_control.queue_redraw()


func _on_heightmap_param_changed(_val: float) -> void:
	_regenerate()


func _reset_params_to_code() -> void:
	for key in _heightmap_spinboxes:
		var sb: SpinBox = _heightmap_spinboxes[key]
		if sb.value_changed.is_connected(_on_heightmap_param_changed):
			sb.value_changed.disconnect(_on_heightmap_param_changed)
		sb.value = _hm_defaults[key]
		sb.value_changed.connect(_on_heightmap_param_changed)
	_regenerate()


func _go_to_start_screen() -> void:
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().change_scene_to_file("res://start_screen/start_screen.tscn")


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_go_to_start_screen()
