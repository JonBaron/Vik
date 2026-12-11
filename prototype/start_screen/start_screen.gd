extends Control
## Start screen / main menu. One "Start" button for the AI auto game; New Game, Load Game and the
## test scenes are dev buttons (no human player until most of the gameplay is in place).
## Behind the menu runs a small farm (TeaserWorld), generated anew on every visit; a sky-blue page with
## "Laster..." shows until it is ready. Starting a game hands a still of it to the loading screen.
## Dev buttons stay invisible until the mouse is over them.
## On startup, checks if billboard_textures exist; if not, generates them automatically.

const QuaterniusBillboard = preload("res://game_rendering/terrain/quaternius_billboard.gd")
const TEASER_SCENE := preload("res://start_screen/teaser_world.tscn")
const LoadingOverlay := preload("res://start_screen/loading_overlay.gd")
const DEV_REVEAL_MARGIN := 12.0
const FADE_SECONDS := 0.8

@onready var background: ColorRect = $Background

@onready var menu_buttons: Control = $MenuButtons
@onready var new_game_btn: Button = $DevButtons/NewGameBtn
@onready var load_game_btn: Button = $DevButtons/LoadGameBtn
@onready var ai_only_btn: Button = $MenuButtons/AiOnlyBtn
@onready var dev_buttons: Control = $DevButtons
@onready var terrain_gen_test_btn: Button = $DevButtons/TerrainGenTestBtn
@onready var ship_test_btn: Button = $DevButtons/ShipTestBtn
@onready var ship_gallery_btn: Button = $DevButtons/ShipGalleryBtn
@onready var figure_test_btn: Button = $DevButtons/FigureTestBtn
@onready var building_test_btn: Button = $DevButtons/BuildingTestBtn
@onready var ship_movement_test_btn: Button = $DevButtons/ShipMovementTestBtn
@onready var nature_pack_test_btn: Button = $DevButtons/NaturePackTestBtn
@onready var billboard_generator_btn: Button = $DevButtons/BillboardGeneratorBtn
@onready var tile_world_map_test_btn: Button = $DevButtons/TileWorldMapTestBtn
@onready var heightmap_image_test_btn: Button = $DevButtons/HeightmapImageTestBtn
@onready var naust_test_btn: Button = $DevButtons/NaustTestBtn
@onready var credits_label: Label = $CreditsLabel
@onready var progress_container: Control = $ProgressContainer
@onready var progress_bar: ProgressBar = $ProgressContainer/ProgressBar
@onready var status_label: Label = $ProgressContainer/StatusLabel

var _load_panel: PanelContainer = null
var _load_panel_list: VBoxContainer = null
var _load_ai_observation_check: CheckBox = null
var _teaser: TeaserWorld = null
var _dev_revealed: bool = false
var _dev_tween: Tween = null


func _ready() -> void:
	_apply_theme()
	new_game_btn.pressed.connect(_on_new_game)
	load_game_btn.pressed.connect(_on_load_game)
	ai_only_btn.pressed.connect(_on_ai_only)
	terrain_gen_test_btn.pressed.connect(_on_terrain_gen_test)
	ship_test_btn.pressed.connect(_on_ship_test)
	ship_gallery_btn.pressed.connect(_on_ship_gallery)
	figure_test_btn.pressed.connect(_on_figure_test)
	building_test_btn.pressed.connect(_on_building_test)
	ship_movement_test_btn.pressed.connect(_on_ship_movement_test)
	nature_pack_test_btn.pressed.connect(_on_nature_pack_test)
	billboard_generator_btn.pressed.connect(_on_billboard_generator)
	tile_world_map_test_btn.pressed.connect(_on_tile_world_map_test)
	heightmap_image_test_btn.pressed.connect(_on_heightmap_image_test)
	naust_test_btn.pressed.connect(_on_naust_test)
	load_game_btn.disabled = not SaveSystem.save_exists()
	dev_buttons.modulate.a = 0.0

	if not QuaterniusBillboard.has_textures():
		await _generate_billboard_textures()
	await _start_teaser()


## Menus stay hidden while the teaser builds or loads: its build borrows the game session.
func _start_teaser() -> void:
	_set_loading_visible(true)
	_teaser = TEASER_SCENE.instantiate() as TeaserWorld
	add_child(_teaser)
	await _teaser.start()
	status_label.text = ""
	_set_loading_visible(false)
	var tween := create_tween()
	tween.tween_property(background, "modulate:a", 0.0, FADE_SECONDS)
	tween.tween_callback(background.hide)


func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_update_dev_reveal((event as InputEventMouseMotion).position)
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		if _load_panel and is_instance_valid(_load_panel):
			_hide_load_panel()
			get_viewport().set_input_as_handled()


func _update_dev_reveal(mouse: Vector2) -> void:
	var inside := dev_buttons.visible and dev_buttons.get_global_rect().grow(DEV_REVEAL_MARGIN).has_point(mouse)
	if inside == _dev_revealed:
		return
	_dev_revealed = inside
	if _dev_tween:
		_dev_tween.kill()
	_dev_tween = create_tween()
	_dev_tween.tween_property(dev_buttons, "modulate:a", 1.0 if inside else 0.0, 0.15)


func _apply_theme() -> void:
	# Menu buttons: style is defined in start_screen.tscn (theme overrides + StyleBox sub-resources)
	# Dev label (optional)
	var dev_label = dev_buttons.get_node_or_null("DevLabel")
	if dev_label:
		dev_label.add_theme_font_size_override("font_size", 18)
		dev_label.add_theme_color_override("font_color", Color(0.7, 0.65, 0.5))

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
	status_label.add_theme_color_override("font_outline_color", Color(0.1, 0.15, 0.25, 0.8))
	status_label.add_theme_constant_override("outline_size", 5)


func _set_loading_visible(loading: bool) -> void:
	menu_buttons.visible = not loading
	dev_buttons.visible = not loading
	credits_label.visible = not loading
	if loading:
		progress_bar.value = 0.0
		progress_bar.visible = false
		status_label.text = "Laster..."


func _generate_billboard_textures() -> void:
	_set_loading_visible(true)
	progress_bar.visible = true
	progress_bar.value = 0.0
	status_label.text = "Genererer billboard-teksturer..."

	var gen_scene: PackedScene = preload("res://dev_tools/billboard_texture_generator.tscn") as PackedScene
	var gen: Control = gen_scene.instantiate() as Control
	add_child(gen)
	var vbox: Node = gen.get_node_or_null("VBox")
	if vbox:
		vbox.visible = false

	var progress_cb := func(percent: float, status: String) -> void:
		progress_bar.value = percent
		status_label.text = status

	var success: bool = await gen.generate_all(progress_cb)
	gen.queue_free()
	progress_bar.visible = false
	_set_loading_visible(false)
	if not success:
		status_label.text = "Kunne ikke generere billboard-teksturer"


func _on_new_game() -> void:
	# Use default grid size from WorldGrid (no hardcoded 24)
	GameSession.pending_new_game_grid_size = WorldGrid.DEFAULT_GRID_SIZE
	GameSession.pending_action = "new_game"
	await _capture_landscape()
	_set_loading_visible(true)
	await get_tree().process_frame
	get_tree().change_scene_to_file("res://game_rendering/world/world.tscn")


func _on_load_game() -> void:
	_show_load_panel()


func _on_ai_only() -> void:
	GameSession.pending_action = "ai_only_game"
	await _capture_landscape()
	_set_loading_visible(true)
	await get_tree().process_frame
	get_tree().change_scene_to_file("res://game_rendering/world/world.tscn")


func _on_terrain_gen_test() -> void:
	get_tree().change_scene_to_file("res://dev_tools/terrain_gen_test.tscn")


func _on_ship_test() -> void:
	get_tree().change_scene_to_file("res://dev_tools/ship_test.tscn")


func _on_ship_gallery() -> void:
	get_tree().change_scene_to_file("res://dev_tools/ship_gallery.tscn")


func _on_figure_test() -> void:
	get_tree().change_scene_to_file("res://dev_tools/figure_test.tscn")


func _on_building_test() -> void:
	get_tree().change_scene_to_file("res://dev_tools/building_test.tscn")


func _on_ship_movement_test() -> void:
	get_tree().change_scene_to_file("res://dev_tools/ship_movement_test.tscn")


func _on_nature_pack_test() -> void:
	get_tree().change_scene_to_file("res://dev_tools/nature_pack_test.tscn")


func _on_billboard_generator() -> void:
	get_tree().change_scene_to_file("res://dev_tools/billboard_texture_generator.tscn")


func _on_tile_world_map_test() -> void:
	get_tree().change_scene_to_file("res://dev_tools/tile_world_map_test.tscn")


func _on_heightmap_image_test() -> void:
	get_tree().change_scene_to_file("res://dev_tools/heightmap_image_test.tscn")


func _on_naust_test() -> void:
	get_tree().change_scene_to_file("res://dev_tools/naust_test.tscn")


func _show_load_panel() -> void:
	if _load_panel and is_instance_valid(_load_panel):
		_load_panel.queue_free()
	menu_buttons.visible = false
	dev_buttons.visible = false
	_load_panel = _create_load_panel()
	add_child(_load_panel)
	_populate_save_list()


func _hide_load_panel() -> void:
	if _load_panel and is_instance_valid(_load_panel):
		_load_panel.queue_free()
		_load_panel = null
		_load_panel_list = null
	menu_buttons.visible = true
	dev_buttons.visible = true


func _create_load_panel() -> PanelContainer:
	var panel := PanelContainer.new()
	panel.name = "LoadGamePanel"
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.custom_minimum_size = Vector2(900, 700)

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.06, 0.04, 0.92)
	style.border_color = Color(0.7, 0.55, 0.35, 1.0)
	style.set_border_width_all(2)
	style.set_corner_radius_all(10)
	style.set_content_margin_all(20)
	panel.add_theme_stylebox_override("panel", style)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)

	# Title
	var title := Label.new()
	title.text = "Last spill"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", Color(0.95, 0.85, 0.65))
	vbox.add_child(title)

	# AI observation checkbox
	_load_ai_observation_check = CheckBox.new()
	_load_ai_observation_check.text = "AI observasjon (kun se på, ingen spiller)"
	_load_ai_observation_check.add_theme_font_size_override("font_size", 16)
	_load_ai_observation_check.add_theme_color_override("font_color", Color(0.9, 0.85, 0.7))
	_load_ai_observation_check.add_theme_color_override("font_hover_color", Color(1.0, 0.95, 0.8))
	vbox.add_child(_load_ai_observation_check)

	# Separator
	var sep := HSeparator.new()
	sep.add_theme_color_override("separator", Color(0.5, 0.4, 0.25, 0.6))
	vbox.add_child(sep)

	# Scrollable list
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.custom_minimum_size.y = 438

	_load_panel_list = VBoxContainer.new()
	_load_panel_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_load_panel_list.add_theme_constant_override("separation", 6)
	scroll.add_child(_load_panel_list)
	vbox.add_child(scroll)

	# Back button
	var back_btn := Button.new()
	back_btn.text = "Tilbake"
	back_btn.custom_minimum_size.y = 40
	back_btn.add_theme_font_size_override("font_size", 20)
	back_btn.add_theme_color_override("font_color", Color(0.85, 0.75, 0.55))
	back_btn.add_theme_color_override("font_hover_color", Color(1.0, 0.95, 0.8))
	var back_style := StyleBoxFlat.new()
	back_style.bg_color = Color(0.25, 0.18, 0.1, 0.5)
	back_style.border_color = Color(0.7, 0.55, 0.35)
	back_style.set_border_width_all(2)
	back_style.set_corner_radius_all(6)
	back_style.set_content_margin_all(8)
	back_btn.add_theme_stylebox_override("normal", back_style)
	var back_hover := back_style.duplicate() as StyleBoxFlat
	back_hover.bg_color = Color(0.35, 0.25, 0.15, 0.6)
	back_btn.add_theme_stylebox_override("hover", back_hover)
	back_btn.pressed.connect(_hide_load_panel)
	vbox.add_child(back_btn)

	panel.add_child(vbox)
	return panel


func _populate_save_list() -> void:
	if not _load_panel_list:
		return
	for child in _load_panel_list.get_children():
		child.queue_free()

	var saves := SaveSystem.list_saves()
	if saves.is_empty():
		var empty_label := Label.new()
		empty_label.text = "Ingen lagrede spill funnet."
		empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_label.add_theme_font_size_override("font_size", 18)
		empty_label.add_theme_color_override("font_color", Color(0.7, 0.6, 0.45))
		_load_panel_list.add_child(empty_label)
		return

	for save_info in saves:
		_load_panel_list.add_child(_create_save_entry(save_info))


func _create_save_entry(info: Dictionary) -> PanelContainer:
	var entry := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.15, 0.12, 0.08, 0.7)
	style.border_color = Color(0.5, 0.4, 0.25, 0.5)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(12)
	entry.add_theme_stylebox_override("panel", style)

	var hbox := HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)

	# Info column (clickable area)
	var info_btn := Button.new()
	info_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	info_btn.flat = true
	info_btn.add_theme_font_size_override("font_size", 16)
	info_btn.add_theme_color_override("font_color", Color(0.9, 0.85, 0.7))
	info_btn.add_theme_color_override("font_hover_color", Color(1.0, 0.95, 0.8))
	info_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var filename: String = info.get("filename", "?")
	var ts: String = info.get("timestamp", "?")
	var display_date := _format_timestamp(ts)
	var season_str: String = info.get("season_display", "?")
	var year: int = info.get("year", 0)
	var grid: int = info.get("grid_size", 0)
	info_btn.text = "%s   —   %s   —   %s, år %d   (%dx%d kart)" % [filename, display_date, season_str.capitalize(), year, grid, grid]
	info_btn.pressed.connect(_on_save_selected.bind(info.path))
	hbox.add_child(info_btn)

	# Delete button
	var del_btn := Button.new()
	del_btn.text = "Slett"
	del_btn.custom_minimum_size = Vector2(70, 0)
	del_btn.add_theme_font_size_override("font_size", 14)
	del_btn.add_theme_color_override("font_color", Color(0.8, 0.4, 0.3))
	del_btn.add_theme_color_override("font_hover_color", Color(1.0, 0.5, 0.4))
	var del_style := StyleBoxFlat.new()
	del_style.bg_color = Color(0.3, 0.1, 0.08, 0.5)
	del_style.border_color = Color(0.6, 0.3, 0.2, 0.5)
	del_style.set_border_width_all(1)
	del_style.set_corner_radius_all(4)
	del_style.set_content_margin_all(4)
	del_btn.add_theme_stylebox_override("normal", del_style)
	var del_hover := del_style.duplicate() as StyleBoxFlat
	del_hover.bg_color = Color(0.4, 0.15, 0.1, 0.7)
	del_btn.add_theme_stylebox_override("hover", del_hover)
	del_btn.pressed.connect(_on_save_delete.bind(info.path))
	hbox.add_child(del_btn)

	entry.add_child(hbox)
	return entry


func _format_timestamp(ts: String) -> String:
	# Input: "2026-03-12T20:46:49" → "12. mar 2026  kl 20:46"
	var parts := ts.split("T")
	if parts.size() < 2:
		return ts
	var date_parts := parts[0].split("-")
	var time_parts := parts[1].split(":")
	if date_parts.size() < 3 or time_parts.size() < 2:
		return ts
	var months := ["jan", "feb", "mar", "apr", "mai", "jun", "jul", "aug", "sep", "okt", "nov", "des"]
	var month_idx := int(date_parts[1]) - 1
	var month_name: String = months[clampi(month_idx, 0, 11)]
	return "%s. %s %s  kl %s:%s" % [date_parts[2].lstrip("0"), month_name, date_parts[0], time_parts[0], time_parts[1]]


func _on_save_selected(save_path: String) -> void:
	GameSession.pending_action = "load_game"
	GameSession.pending_save_file = save_path
	GameSession.pending_load_ai_observation = _load_ai_observation_check.button_pressed if _load_ai_observation_check else false
	_hide_load_panel()
	await _capture_landscape()
	_set_loading_visible(true)
	await get_tree().process_frame
	get_tree().change_scene_to_file("res://game_rendering/world/world.tscn")


## Still of the landscape without the menu, used as the world's loading screen background.
func _capture_landscape() -> void:
	if _teaser == null or _teaser.content == null or DisplayServer.get_name() == "headless":
		return
	for c: CanvasItem in [menu_buttons, dev_buttons, credits_label, progress_container, $Logo]:
		c.visible = false
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	if image and not image.is_empty():
		LoadingOverlay.next_background = ImageTexture.create_from_image(image)
	progress_container.visible = true


func _on_save_delete(save_path: String) -> void:
	SaveSystem.delete_save(save_path)
	_populate_save_list()
	load_game_btn.disabled = not SaveSystem.save_exists()
