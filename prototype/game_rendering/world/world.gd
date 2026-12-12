extends Node3D
## World entry: wires 3D scene, GameSession/WorldGrid, and sub-controllers (ships, HUD, pointer, settlements).

const _GROUND_FIRST_PERSON_SCRIPT := preload("res://game_rendering/camera/ground_first_person_camera.gd")

var world_grid: WorldGrid
var terrain_renderer: TerrainRenderer

var _ship_presenter: WorldShipPresenter
var _settlement_markers: WorldSettlementMarkers
var _village_people: WorldVillagePeople
var _hud: WorldHudController
var _pointer: WorldPointerController
var _loading: WorldLoadingController
var _cam: WorldCameraController
var _overlay: WorldOverlayController
var _session: WorldSessionController
var _perspective: WorldPerspectiveController
var _signs: WorldFarmSignController
var _input_ctl: WorldInputController
var _life: WorldLifecycleController
var _exploration_view := ExplorationPerspective.new()
var _exploration_fog: WorldExplorationFog
var _perspective_picker: OptionButton

## Synced after settlement rebuild (used by camera, modals, pointer).
var langhus_marker: Node3D = null
var naust_marker: Node3D = null

var langhus_scene = preload("res://game_rendering/ui/langhus/langhus.tscn")
var naust_scene = preload("res://game_rendering/ui/naust/naust.tscn")
var event_modal_scene = preload("res://game_rendering/ui/event/event.tscn")
var help_dialog_scene = preload("res://game_rendering/ui/common/help_dialog.tscn")
var langhus_instance: Control = null
var _farm_signs: Node3D = null
var _farm_signs_on: bool = false
var naust_instance: Control = null
var event_modal_instance: Control = null
var _event_modal_is_no_food: bool = false
var _event_notices: FarmEventNotices
var _loaded_notices: Array = []
var _pending_game_over_reason: String = ""
var help_dialog_instance: Window = null
var _loading_screen_hidden_for_langhus: bool = false

var loading_overlay_scene = preload("res://start_screen/loading_overlay.tscn")
var loading_screen: CanvasLayer = null

var _spawn_initial_ship: bool = true
var _terrain_generating: bool = false


var _ship_hover_panel: PanelContainer = null
var _ship_hover_label: Label = null
var _ship_first_person_camera: ShipFirstPersonCamera = null
var _ground_first_person_camera: Node3D = null
## Set by WorldPointerController: first-person center-ray hits a clickable (langhus, naust, ship).
var fp_show_cursor_for_clickable: bool = false

var _prev_phase: int = -1

var _loading_start_time: int = 0


func _ready() -> void:
	_loading = WorldLoadingController.new(self)
	_cam = WorldCameraController.new(self)
	_overlay = WorldOverlayController.new(self)
	_session = WorldSessionController.new(self)
	_perspective = WorldPerspectiveController.new(self)
	_signs = WorldFarmSignController.new(self)
	_input_ctl = WorldInputController.new(self)
	_life = WorldLifecycleController.new(self)
	_ship_presenter = WorldShipPresenter.new()
	_settlement_markers = WorldSettlementMarkers.new()
	_village_people = WorldVillagePeople.new()
	_hud = WorldHudController.new()
	_pointer = WorldPointerController.new()
	_event_notices = FarmEventNotices.new()
	_event_notices.name = "FarmEventNotices"
	add_child(_event_notices)

	_show_loading_screen()
	await get_tree().process_frame
	_update_loading(10, "Initialiserer...")

	terrain_renderer = $TerrainRenderer as TerrainRenderer
	if not terrain_renderer:
		push_error("World: TerrainRenderer not found!")
		return

	GameSession.clear_tile_world()
	var tile_world_script = load("res://game_engine/tiles/tile_world.gd") as GDScript
	var tw = Node.new()
	tw.name = "TileWorld"
	tw.set_script(tile_world_script)
	GameSession.add_child(tw)
	world_grid = GameSession.get_tile_world() as WorldGrid
	terrain_renderer.world_grid = world_grid
	var minimap = get_node_or_null("UI/Minimap")
	if minimap and "world_grid" in minimap:
		minimap.world_grid = world_grid

	if not world_grid:
		push_error("World: Tile world (GameEngine) not ready!")
		return

	_ship_presenter.setup(self, world_grid, terrain_renderer)
	_village_people.setup(self, terrain_renderer)
	_ship_presenter.village_people = _village_people
	_hud.setup(self, terrain_renderer)

	GameState.turn_advanced.connect(_on_turn_advanced)
	GameState.resources_changed.connect(func(_rid: String, _amt: int): _hud.update_resources_info())
	GameState.ship_spawned.connect(_ship_presenter.on_ship_spawned)
	GameState.ship_spawned.connect(func(_unit: ShipUnit): _refresh_exploration_view.call_deferred())
	GameState.unit_moved.connect(_ship_presenter.on_unit_moved)
	GameState.unit_moved.connect(func(_unit: ShipUnit, _old: Vector2i, _new: Vector2i): _refresh_exploration_view.call_deferred())
	GameState.ship_removed.connect(_ship_presenter.on_ship_removed)
	GameState.ship_docked.connect(_ship_presenter.on_ship_docked)
	GameState.langhus_slots_changed.connect(_village_people.refresh_families)
	GameState.settlement_facilities_changed.connect(_on_settlement_facilities_changed)
	GameState.event_no_food.connect(_on_event_no_food)
	GameState.shipwrecked.connect(_on_shipwrecked)
	GameState.settlement_founded.connect(_on_settlement_founded)
	GameState.game_over.connect(_on_game_over)
	world_grid.terrain_generated.connect(_on_terrain_generated)

	var new_game_btn = get_node_or_null("UI/NewGameBtn") as Button
	if new_game_btn:
		new_game_btn.pressed.connect(new_game)
	var save_game_btn = get_node_or_null("UI/SaveGameBtn") as Button
	if save_game_btn:
		save_game_btn.pressed.connect(_on_save_and_exit)
	var langhus_btn = get_node_or_null("UI/LanghusBtn") as Button
	if langhus_btn:
		langhus_btn.pressed.connect(open_langhus)
	var help_btn = get_node_or_null("UI/HelpBtn") as Button
	if help_btn:
		help_btn.pressed.connect(_on_help_pressed)
	var en_turn_btn = get_node_or_null("UI/EnTurnBtn") as BaseButton
	if en_turn_btn:
		en_turn_btn.mouse_entered.connect(func(): _hud.on_turn_button_hover(true))
		en_turn_btn.mouse_exited.connect(func(): _hud.on_turn_button_hover(false))

	_ship_hover_panel = PanelContainer.new()
	_ship_hover_panel.name = "HoverTooltipPanel"
	_ship_hover_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ship_hover_panel.visible = false
	_ship_hover_panel.z_index = 10
	var tooltip_style := StyleBoxFlat.new()
	tooltip_style.bg_color = Color(0.08, 0.06, 0.04, 0.88)
	tooltip_style.border_color = Color(0.6, 0.5, 0.3, 1.0)
	tooltip_style.set_border_width_all(1)
	tooltip_style.set_corner_radius_all(4)
	tooltip_style.content_margin_left = 10
	tooltip_style.content_margin_right = 10
	tooltip_style.content_margin_top = 8
	tooltip_style.content_margin_bottom = 8
	_ship_hover_panel.add_theme_stylebox_override("panel", tooltip_style)
	_ship_hover_label = Label.new()
	_ship_hover_label.name = "HoverTooltipLabel"
	_ship_hover_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ship_hover_label.add_theme_font_size_override("font_size", 14)
	_ship_hover_label.add_theme_color_override("font_color", Color(0.95, 0.90, 0.78))
	_ship_hover_panel.add_child(_ship_hover_label)
	$UI.add_child(_ship_hover_panel)

	_ship_first_person_camera = ShipFirstPersonCamera.new()
	_ship_first_person_camera.name = "ShipFirstPersonCamera"
	add_child(_ship_first_person_camera)

	_ground_first_person_camera = _GROUND_FIRST_PERSON_SCRIPT.new()
	_ground_first_person_camera.name = "GroundFirstPersonCamera"
	add_child(_ground_first_person_camera)
	_ground_first_person_camera.setup(terrain_renderer, world_grid, Callable(self, "is_world_camera_movement_paused"))

	_pointer.setup(self, world_grid, _ship_first_person_camera, _ship_hover_panel, _ship_hover_label)

	var altitude_wind := AltitudeWindAudio.new()
	altitude_wind.name = "AltitudeWindAudio"
	add_child(altitude_wind)

	if GameSession.pending_action == "load_game":
		_update_loading(20, "Laster lagret spill...")
		print("World: Loading saved game...")
		await get_tree().process_frame
		GameSession.pending_action = ""
		_load_saved_game()
	elif GameSession.pending_action == "ai_only_game":
		GameSession.pending_action = ""
		_update_loading(20, "Genererer verden (AI-kun)...")
		print("World: Starting AI-only game...")
		await get_tree().process_frame
		GameSession.create_ai_only_session(world_grid)
	else:
		GameSession.pending_action = ""
		_update_loading(20, "Genererer verden...")
		print("World: Starting world generation...")
		await get_tree().process_frame
		GameSession.start_new_game(world_grid)


func _show_loading_screen() -> void: _loading._show_loading_screen()
func _update_loading(percent: float, status: String) -> void: _loading._update_loading(percent, status)
func _hide_loading_screen() -> void: _loading._hide_loading_screen()
func _sync_settlement_refs() -> void: _life._sync_settlement_refs()
func _on_terrain_generated() -> void:
	await _life._on_terrain_generated()
func _on_turn_advanced(_tick_count: int, _season: int) -> void: _life._on_turn_advanced(_tick_count, _season)
func advance_turn_from_hud() -> void: _life.advance_turn_from_hud()
func _process(delta: float) -> void: _life._process(delta)
func _update_controls_hint() -> void: _cam._update_controls_hint()
func is_ground_first_person_active() -> bool: return _cam.is_ground_first_person_active()
func _apply_first_person_mouse_cursor() -> void: _cam._apply_first_person_mouse_cursor()
func _input(event: InputEvent) -> void: _input_ctl._input(event)
func _handle_key(key_event: InputEventKey) -> void: _input_ctl._handle_key(key_event)
func enter_ship_first_person(ship: Node3D) -> void: _cam.enter_ship_first_person(ship)
func handle_world_tile_click(tile_pos: Vector2i) -> void: _input_ctl.handle_world_tile_click(tile_pos)
func _exit_ship_first_person() -> void: _cam._exit_ship_first_person()
static func _ship_hotkey_index(keycode: int) -> int:
	return WorldCameraController._ship_hotkey_index(keycode)
func _ship_by_index(index: int) -> Node3D: return _cam._ship_by_index(index)
func _on_ship_hotkey(index: int) -> void: _cam._on_ship_hotkey(index)
func _camera_controller() -> CameraController:
	return get_node_or_null("CameraController") as CameraController


func _switch_to_overview_camera() -> void: _cam._switch_to_overview_camera()
func _toggle_help() -> void: _overlay._toggle_help()
func is_world_camera_movement_paused() -> bool: return _cam.is_world_camera_movement_paused()
func _toggle_orbital_ground_camera() -> void: _cam._toggle_orbital_ground_camera()
func _focus_camera_on_settlement() -> void: _cam._focus_camera_on_settlement()
func _on_settlement_founded(index: int) -> void: _life._on_settlement_founded(index)
func _on_settlement_facilities_changed() -> void: _life._on_settlement_facilities_changed()
func _viewed_player_index() -> int: return _cam._viewed_player_index()
func _player_focus_position(player_index: int) -> Vector3: return _cam._player_focus_position(player_index)
func _farm_marker(player_index: int) -> Node3D: return _cam._farm_marker(player_index)
func _focus_camera_on_farm(player_index: int) -> void: _cam._focus_camera_on_farm(player_index)
func _fly_camera_to(farm: Node3D) -> void: _cam._fly_camera_to(farm)
func _toggle_farm_signs() -> void: _signs._toggle_farm_signs()
func _refresh_farm_signs() -> void: _signs._refresh_farm_signs()
func _farm_sign_text(player_index: int) -> String: return _signs._farm_sign_text(player_index)
func _perspective_farm() -> Node3D: return _signs._perspective_farm()
func _toggle_minimap() -> void: _input_ctl._toggle_minimap()
func _on_help_pressed() -> void: _overlay._on_help_pressed()
func open_langhus(player_index: int = -1) -> void: _overlay.open_langhus(player_index)
func close_langhus() -> void: _overlay.close_langhus()
func open_naust() -> void: _overlay.open_naust()
func close_naust() -> void: _overlay.close_naust()
func _auto_open_pending_event() -> void: _overlay._auto_open_pending_event()
func open_ship_event_modal(ship: Node) -> void: _overlay.open_ship_event_modal(ship)
func close_ship_event_modal() -> void: _overlay.close_ship_event_modal()
func _set_event_pause(paused: bool) -> void: _overlay._set_event_pause(paused)
func _on_ship_event_yes(ship: Node) -> void: _overlay._on_ship_event_yes(ship)
func _on_ship_event_no(ship: Node) -> void: _overlay._on_ship_event_no(ship)
func _on_shipwrecked(unit: ShipUnit, _snapshot: Dictionary) -> void: _life._on_shipwrecked(unit, _snapshot)
func _on_event_no_food(event_dict: Dictionary) -> void: _overlay._on_event_no_food(event_dict)
func _player_index(player_id: String) -> int: return _life._player_index(player_id)
func _on_game_over(reason: String) -> void: _overlay._on_game_over(reason)
func _show_game_over_dialog(reason: String) -> void: _overlay._show_game_over_dialog(reason)
func new_game() -> void:
	await _session.new_game()
func save_game() -> void: _session.save_game()
func _on_save_and_exit() -> void: _session._on_save_and_exit()
func _load_saved_game() -> void:
	await _session._load_saved_game()
func _setup_exploration_view() -> void: _perspective._setup_exploration_view()
func _reset_exploration_view() -> void: _perspective._reset_exploration_view()
func _select_ship_perspective(ship: Node3D) -> void: _perspective._select_ship_perspective(ship)
func _on_perspective_selected(index: int) -> void: _perspective._on_perspective_selected(index)
func _refresh_exploration_view() -> void: _perspective._refresh_exploration_view()
func can_inspect_world_node(node: Node) -> bool: return _perspective.can_inspect_world_node(node)
