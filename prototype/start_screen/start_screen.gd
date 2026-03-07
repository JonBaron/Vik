extends Control
## Start screen / main menu. New Game, Load Game, and dev test buttons.
## Loading progress is integrated; same background image has the loading area.

@onready var background: TextureRect = $Background

@onready var menu_buttons: Control = $MenuButtons
@onready var new_game_btn: Button = $MenuButtons/NewGameBtn
@onready var load_game_btn: Button = $MenuButtons/LoadGameBtn
@onready var ai_only_btn: Button = $MenuButtons/AiOnlyBtn
@onready var terrain_gen_test_btn: Button = $MenuButtons/TerrainGenTestBtn
@onready var ship_test_btn: Button = $MenuButtons/ShipTestBtn
@onready var figure_test_btn: Button = $MenuButtons/FigureTestBtn
@onready var ship_movement_test_btn: Button = $MenuButtons/ShipMovementTestBtn
@onready var nature_pack_test_btn: Button = $MenuButtons/NaturePackTestBtn
@onready var tile_world_map_test_btn: Button = $MenuButtons/TileWorldMapTestBtn
@onready var naust_test_btn: Button = $MenuButtons/NaustTestBtn
@onready var credits_label: Label = $CreditsLabel
@onready var progress_container: Control = $ProgressContainer
@onready var progress_bar: ProgressBar = $ProgressContainer/ProgressBar
@onready var status_label: Label = $ProgressContainer/StatusLabel


func _ready() -> void:
	_apply_theme()
	new_game_btn.pressed.connect(_on_new_game)
	load_game_btn.pressed.connect(_on_load_game)
	ai_only_btn.pressed.connect(_on_ai_only)
	terrain_gen_test_btn.pressed.connect(_on_terrain_gen_test)
	ship_test_btn.pressed.connect(_on_ship_test)
	figure_test_btn.pressed.connect(_on_figure_test)
	ship_movement_test_btn.pressed.connect(_on_ship_movement_test)
	nature_pack_test_btn.pressed.connect(_on_nature_pack_test)
	tile_world_map_test_btn.pressed.connect(_on_tile_world_map_test)
	naust_test_btn.pressed.connect(_on_naust_test)
	load_game_btn.disabled = not SaveSystem.save_exists()


func _apply_theme() -> void:
	# Menu buttons: style is defined in start_screen.tscn (theme overrides + StyleBox sub-resources)
	# Dev label (optional)
	var dev_label = $MenuButtons.get_node_or_null("DevLabel")
	if dev_label:
		dev_label.add_theme_font_size_override("font_size", 18)
		dev_label.add_theme_color_override("font_color", Color(0.7, 0.65, 0.5))
	# Credits (JonTech, version)
	credits_label.add_theme_font_size_override("font_size", 18)
	credits_label.add_theme_color_override("font_color", Color(0.65, 0.60, 0.50))
	# Progress
	progress_bar.show_percentage = false
	var bg_style = StyleBoxFlat.new()
	bg_style.bg_color = Color(0.12, 0.10, 0.08)
	bg_style.set_corner_radius_all(4)
	bg_style.set_content_margin_all(2)
	progress_bar.add_theme_stylebox_override("background", bg_style)
	var fill_style = StyleBoxFlat.new()
	fill_style.bg_color = Color(1.0, 0.45, 0.15)
	fill_style.set_corner_radius_all(4)
	progress_bar.add_theme_stylebox_override("fill", fill_style)
	status_label.add_theme_font_size_override("font_size", 18)
	status_label.add_theme_color_override("font_color", Color(0.9, 0.85, 0.75))


func _set_loading_visible(loading: bool) -> void:
	menu_buttons.visible = not loading
	if loading:
		progress_bar.value = 0.0
		progress_bar.visible = false
		status_label.text = "Laster..."


func _on_new_game() -> void:
	# Use default grid size from WorldGrid (no hardcoded 24)
	GameSession.pending_new_game_grid_size = WorldGrid.DEFAULT_GRID_SIZE
	GameState.pending_action = "new_game"
	_set_loading_visible(true)
	await get_tree().process_frame
	get_tree().change_scene_to_file("res://game_rendering/world/world.tscn")


func _on_load_game() -> void:
	GameState.pending_action = "load_game"
	_set_loading_visible(true)
	await get_tree().process_frame
	get_tree().change_scene_to_file("res://game_rendering/world/world.tscn")


func _on_ai_only() -> void:
	GameState.pending_action = "ai_only_game"
	_set_loading_visible(true)
	await get_tree().process_frame
	get_tree().change_scene_to_file("res://game_rendering/world/world.tscn")


func _on_terrain_gen_test() -> void:
	get_tree().change_scene_to_file("res://dev_tools/terrain_gen_test.tscn")


func _on_ship_test() -> void:
	get_tree().change_scene_to_file("res://dev_tools/ship_test.tscn")


func _on_figure_test() -> void:
	get_tree().change_scene_to_file("res://dev_tools/figure_test.tscn")


func _on_ship_movement_test() -> void:
	get_tree().change_scene_to_file("res://dev_tools/ship_movement_test.tscn")


func _on_nature_pack_test() -> void:
	get_tree().change_scene_to_file("res://dev_tools/nature_pack_test.tscn")


func _on_tile_world_map_test() -> void:
	get_tree().change_scene_to_file("res://dev_tools/tile_world_map_test.tscn")


func _on_naust_test() -> void:
	get_tree().change_scene_to_file("res://dev_tools/naust_test.tscn")
