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


func _show_loading_screen() -> void:
	loading_screen = loading_overlay_scene.instantiate()
	add_child(loading_screen)


func _update_loading(percent: float, status: String) -> void:
	if _loading_start_time == 0:
		_loading_start_time = Time.get_ticks_msec()
	var elapsed_ms = Time.get_ticks_msec() - _loading_start_time
	var elapsed_sec = elapsed_ms / 1000.0
	print("[Loading %.2fs] %d%% - %s" % [elapsed_sec, int(percent), status])
	if loading_screen:
		var bg = loading_screen.get_node_or_null("LoadingOverlay")
		if bg and bg.has_method("set_progress"):
			bg.set_progress(percent, status)


func _hide_loading_screen() -> void:
	var total_time = (Time.get_ticks_msec() - _loading_start_time) / 1000.0
	print("[Loading %.2fs] Complete!" % total_time)
	_loading_start_time = 0
	if loading_screen:
		var bg = loading_screen.get_node_or_null("LoadingOverlay")
		if bg and bg.has_method("fade_out"):
			bg.fade_out(0.5)
		else:
			loading_screen.queue_free()
		loading_screen = null


func _sync_settlement_refs() -> void:
	langhus_marker = _settlement_markers.langhus_marker
	naust_marker = _settlement_markers.naust_marker
	_pointer.sync_markers(langhus_marker, naust_marker)


func _on_terrain_generated() -> void:
	if _terrain_generating:
		push_warning("World: terrain_generated signal received while already generating - ignoring duplicate")
		return
	_terrain_generating = true
	_update_loading(40, "Bygger landskap...")
	print("World: Terrain generated, creating 3D mesh...")
	var cam_ctrl := get_node_or_null("CameraController") as CameraController
	if cam_ctrl and world_grid:
		cam_ctrl.set_map_size(world_grid.grid_size * world_grid.TILE_SIZE)
	await get_tree().process_frame
	await terrain_renderer.generate_terrain(Callable(self, "_update_loading"))
	_update_loading(92, "Setter opp spill...")
	await get_tree().process_frame
	_settlement_markers.rebuild(self, world_grid, terrain_renderer)
	_sync_settlement_refs()
	_village_people.rebuild(world_grid)
	if not GameSession.has_human_player():
		if cam_ctrl and cam_ctrl.camera:
			cam_ctrl.camera.make_current()
			var olistener = cam_ctrl.camera.get_node_or_null("AudioListener") as AudioListener3D
			if olistener:
				olistener.make_current()
	terrain_renderer.apply_season(GameState.get_phase(), false)
	WorkArea.apply_phase_under(self, GameState.get_phase())
	_prev_phase = GameState.get_phase()
	_update_loading(98, "Ferdig!")
	await get_tree().create_timer(0.3).timeout
	if not GameState.ships.is_empty():
		_ship_presenter.restore_ships()
	else:
		GameState.spawn_starter_boats()
		_ship_presenter.flush()
	if cam_ctrl and langhus_marker and is_instance_valid(langhus_marker):
		cam_ctrl.focus_on(langhus_marker.global_position)
	elif cam_ctrl and not GameState.ships.is_empty():
		cam_ctrl.focus_on(_player_focus_position(0))
	_setup_exploration_view()
	var start_farm := _perspective_farm()
	if cam_ctrl and start_farm:
		cam_ctrl.focus_on(start_farm.global_position)
	_hide_loading_screen()
	if GameSession.has_human_player() and _ground_first_person_camera and langhus_marker and is_instance_valid(langhus_marker):
		_ground_first_person_camera.activate_at_marker(langhus_marker)
	_hud.update_turn_info()
	var langhus_btn = get_node_or_null("UI/LanghusBtn") as Button
	if langhus_btn:
		langhus_btn.visible = GameSession.has_human_player()
	_hud.create_observer_log_ui()
	ObserverLog.log_tile_map(world_grid)
	_hud.create_paused_and_debug_labels()
	_hud.start_auto_tick_timer()
	_ship_presenter.capture_water_material()
	if _ship_presenter.wake.has_water_material():
		print("World: Water material acquired for wake uniforms")
	_terrain_generating = false
	if _event_notices and not _loaded_notices.is_empty():
		_event_notices.restore(_loaded_notices)
		_loaded_notices = []
		_event_notices.follow(self, false)
	print("World: Ready!")


func _on_turn_advanced(_tick_count: int, _season: int) -> void:
	_hud.update_turn_info()
	var phase: int = GameState.get_phase()
	if terrain_renderer and terrain_renderer.terrain_mesh_instance and phase != _prev_phase:
		_prev_phase = phase
		terrain_renderer.apply_season(phase, true)
		WorkArea.apply_phase_under(self, phase)
	_ship_presenter.update_ships_arrival_visibility()
	_village_people.refresh_families()
	_refresh_exploration_view()
	if _event_notices:
		_event_notices.expire(_tick_count)
	if GameSession.has_human_player():
		_auto_open_pending_event()


func advance_turn_from_hud() -> void:
	if _hud.is_paused():
		return
	if loading_screen and is_instance_valid(loading_screen):
		return
	if (langhus_instance and langhus_instance.visible and not langhus_instance.get("read_only")) or (naust_instance and naust_instance.visible):
		return
	var player_id: String = GameState.get_turn_trigger_player_id()
	GameState.perform_action(player_id, "advance_turn", {})


func _process(delta: float) -> void:
	_pointer.update_hover()
	_apply_first_person_mouse_cursor()
	_ship_presenter.process_wake(delta)
	_ship_presenter.process_pending()
	_village_people.update_signs(get_viewport().get_camera_3d())
	if _event_notices:
		_event_notices.follow(self, _hud.is_paused())
	_village_people.process_pending()
	_update_controls_hint()
	_hud.update_debug_timer_label()


## Bottom-of-screen hint follows the active camera, so it only lists keys that work right now.
func _update_controls_hint() -> void:
	var label := get_node_or_null("UI/ControlsHint") as Label
	if label == null:
		return
	var text: String
	if _ship_first_person_camera and _ship_first_person_camera.camera.current:
		text = "Mus / Q E – Se rundt | Z / X – Se opp/ned | R / F – Zoom | 1–9, 0 – Følg annet skip | Esc – Tilbake"
	elif is_ground_first_person_active():
		text = "WASD – Gå/fly | Shift – Opp | Ctrl – Ned og land | O / Esc – Oversikt | 1–9, 0 – Følg skip | Klikk skip – Om bord"
	else:
		var parts: Array[String] = []
		var cam_ctrl := _camera_controller()
		var followed := cam_ctrl.get_follow_target() if cam_ctrl else null
		if followed:
			var idx := get_tree().get_nodes_in_group("world_ships").find(followed)
			parts.append("Følger skip %d: %s (samme tall – om bord, Esc/WASD – slipp)" % [idx + 1, followed.name])
		parts.append("WASD/piler – Panorer | Q/E – Roter | R/F/hjul – Zoom | Z/X – Vipp | 1–9, 0 – Følg skip")
		if GameSession.has_human_player():
			parts.append("G – Bosetting | O – Førsteperson")
		parts.append("Space – Pause | F1 – Hjelp")
		text = " | ".join(parts)
	if label.text != text:
		label.text = text


func is_ground_first_person_active() -> bool:
	return _ground_first_person_camera != null and _ground_first_person_camera.has_method("is_active") and _ground_first_person_camera.is_active()


func _apply_first_person_mouse_cursor() -> void:
	var ship_fp := _ship_first_person_camera != null and _ship_first_person_camera.camera.current
	var ground_fp := is_ground_first_person_active()
	if not ship_fp and not ground_fp:
		return
	if is_world_camera_movement_paused():
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)
		return
	if fp_show_cursor_for_clickable:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _input(event: InputEvent) -> void:
	if loading_screen and is_instance_valid(loading_screen):
		return
	if not (event is InputEventKey and event.pressed):
		_pointer.handle_mouse_click(event)
		return
	_handle_key(event as InputEventKey)


func _handle_key(key_event: InputEventKey) -> void:
	if key_event.keycode == InputActions.KEY_PAUSE:
		if not (event_modal_instance and is_instance_valid(event_modal_instance)):
			_hud.toggle_pause()
			get_viewport().set_input_as_handled()
		return
	if key_event.keycode == InputActions.KEY_CLOSE:
		if help_dialog_instance and help_dialog_instance.visible:
			help_dialog_instance.hide()
		elif _ship_first_person_camera and _ship_first_person_camera.camera.current:
			_ship_first_person_camera.exit_camera()
			if _camera_controller():
				_camera_controller().stop_follow()
		elif naust_instance and naust_instance.visible:
			close_naust()
		elif langhus_instance and langhus_instance.visible:
			close_langhus()
		elif is_ground_first_person_active():
			# Release captured mouse so UI (e.g. Save & Exit) works; same as O (overview).
			_toggle_orbital_ground_camera()
		elif _camera_controller() and _camera_controller().get_follow_target():
			_camera_controller().stop_follow()
		get_viewport().set_input_as_handled()
		return
	if key_event.keycode == InputActions.KEY_HELP:
		_toggle_help()
		get_viewport().set_input_as_handled()
		return
	if key_event.keycode == InputActions.KEY_LOG:
		_hud.toggle_log_panel()
		get_viewport().set_input_as_handled()
		return
	if key_event.keycode == InputActions.KEY_ORBITAL:
		if not (_ship_first_person_camera and _ship_first_person_camera.camera.current):
			_toggle_orbital_ground_camera()
		get_viewport().set_input_as_handled()
		return
	if (langhus_instance and langhus_instance.visible) or (naust_instance and naust_instance.visible) or (event_modal_instance and event_modal_instance.visible):
		return
	var ship_index := _ship_hotkey_index(key_event.keycode)
	if ship_index >= 0:
		_on_ship_hotkey(ship_index)
		get_viewport().set_input_as_handled()
		return
	if _ship_first_person_camera and _ship_first_person_camera.camera.current:
		return
	match key_event.keycode:
		InputActions.KEY_NEXT_TURN, KEY_KP_ENTER:
			advance_turn_from_hud()
			get_viewport().set_input_as_handled()
		InputActions.KEY_NAUST:
			open_naust()
		InputActions.KEY_SAVE:
			if key_event.ctrl_pressed:
				save_game()
		InputActions.KEY_LANGHUS:
			if not GameSession.has_human_player():
				_focus_camera_on_settlement()
			elif langhus_instance:
				close_langhus()
			else:
				open_langhus()
		InputActions.KEY_SIGN:
			_toggle_farm_signs()
		InputActions.KEY_GRID:
			if terrain_renderer:
				terrain_renderer.toggle_grid()
		InputActions.KEY_SETTLEMENT:
			_focus_camera_on_settlement()
		InputActions.KEY_MINIMAP:
			_toggle_minimap()


func enter_ship_first_person(ship: Node3D) -> void:
	if not _ship_first_person_camera:
		push_warning("World: _ship_first_person_camera is null")
		return
	if not ship or not is_instance_valid(ship):
		push_warning("World: ship is invalid")
		return
	if _ground_first_person_camera and _ground_first_person_camera.is_active():
		_ground_first_person_camera.deactivate()
	print("World: Entering first-person on ship '%s' at %s" % [ship.name, ship.global_position])
	_select_ship_perspective(ship)
	_ship_first_person_camera.enter(ship, _exit_ship_first_person)


func handle_world_tile_click(tile_pos: Vector2i) -> void:
	if tile_pos == world_grid.get_human_settlement_tile():
		open_langhus()
		return
	print("Clicked tile: (%d, %d)" % [tile_pos.x, tile_pos.y])


func _exit_ship_first_person() -> void:
	if GameSession.has_human_player() and _ground_first_person_camera and langhus_marker and is_instance_valid(langhus_marker):
		_ground_first_person_camera.activate_at_marker(langhus_marker)
	else:
		var cam_ctrl := get_node_or_null("CameraController") as CameraController
		if cam_ctrl and cam_ctrl.camera:
			cam_ctrl.camera.make_current()
			var slistener = cam_ctrl.camera.get_node_or_null("AudioListener") as AudioListener3D
			if slistener:
				slistener.make_current()
	print("World: Exited first-person camera")


static func _ship_hotkey_index(keycode: int) -> int:
	if keycode >= KEY_1 and keycode <= KEY_9:
		return keycode - KEY_1
	if keycode == KEY_0:
		return 9
	return -1


func _ship_by_index(index: int) -> Node3D:
	var ships := get_tree().get_nodes_in_group("world_ships")
	if index < 0 or index >= ships.size():
		return null
	var ship := ships[index] as Node3D
	return ship if ship and is_instance_valid(ship) else null


## 1–9, 0: fly the overview camera to ship N and follow it; same key again while following boards it.
func _on_ship_hotkey(index: int) -> void:
	var ship := _ship_by_index(index)
	var cam_ctrl := _camera_controller()
	if ship == null or cam_ctrl == null:
		return
	var unit := WorldShipPresenter.get_unit_for_node(ship)
	if GameSession.has_human_player():
		if not _exploration_view.ship_visible(unit):
			return
	elif not _exploration_view.can_follow(unit):
		return
	if cam_ctrl.camera.current and cam_ctrl.get_follow_target() == ship:
		print("World: Entering first-person on ship #%d '%s'" % [index + 1, ship.name])
		enter_ship_first_person(ship)
		return
	_switch_to_overview_camera()
	print("World: Following ship #%d '%s'" % [index + 1, ship.name])
	cam_ctrl.follow(ship)
	_select_ship_perspective(ship)


func _camera_controller() -> CameraController:
	return get_node_or_null("CameraController") as CameraController


## Leave any first-person camera and make the orbital overview camera current.
func _switch_to_overview_camera() -> void:
	if _ship_first_person_camera and _ship_first_person_camera.camera.current:
		_ship_first_person_camera.exit_camera()
	if is_ground_first_person_active():
		_ground_first_person_camera.deactivate()
	var cam_ctrl := _camera_controller()
	if cam_ctrl and cam_ctrl.camera and not cam_ctrl.camera.current:
		cam_ctrl.camera.make_current()
		var listener = cam_ctrl.camera.get_node_or_null("AudioListener") as AudioListener3D
		if listener:
			listener.make_current()


func _toggle_help() -> void:
	if help_dialog_instance and help_dialog_instance.visible:
		help_dialog_instance.hide()
		return
	_on_help_pressed()


func is_world_camera_movement_paused() -> bool:
	if loading_screen and is_instance_valid(loading_screen):
		return true
	if _hud.is_paused():
		return true
	if langhus_instance and langhus_instance.visible:
		return true
	if naust_instance and naust_instance.visible:
		return true
	if event_modal_instance and event_modal_instance.visible:
		return true
	return false


func _toggle_orbital_ground_camera() -> void:
	if not GameSession.has_human_player() or _ground_first_person_camera == null:
		return
	var cam_ctrl := get_node_or_null("CameraController") as CameraController
	if cam_ctrl == null or cam_ctrl.camera == null:
		return
	if _ground_first_person_camera.is_active():
		_ground_first_person_camera.deactivate()
		cam_ctrl.camera.make_current()
		var listener = cam_ctrl.camera.get_node_or_null("AudioListener") as AudioListener3D
		if listener:
			listener.make_current()
	else:
		_ground_first_person_camera.activate_below_orbital_focus(cam_ctrl)


func _focus_camera_on_settlement() -> void:
	var index := _viewed_player_index()
	var farm := _farm_marker(index)
	if farm:
		if not farm.visible:
			return
		_fly_camera_to(farm)
		return
	var cam_ctrl := _camera_controller()
	if cam_ctrl:
		cam_ctrl.fly_to(_player_focus_position(index))


func _on_settlement_founded(index: int) -> void:
	if terrain_renderer == null or world_grid == null:
		return
	_settlement_markers.rebuild(self, world_grid, terrain_renderer)
	_sync_settlement_refs()
	_village_people.rebuild(world_grid)
	_refresh_exploration_view()
	if index != _viewed_player_index():
		return
	var farm := _farm_marker(index)
	if farm and farm.visible:
		var cam_ctrl := _camera_controller()
		if cam_ctrl:
			cam_ctrl.focus_on(farm.global_position)


func _viewed_player_index() -> int:
	var index := _player_index(_exploration_view.player_id) if _exploration_view else -1
	return index if index >= 0 else 0


## Farm when this player has one, otherwise the start ship. The camera uses this before a farm exists.
func _player_focus_position(player_index: int) -> Vector3:
	var farm := _farm_marker(player_index)
	if farm:
		return farm.global_position
	var ships := GameState.get_player_ships(player_index)
	if ships.is_empty() or world_grid == null:
		return Vector3.ZERO
	var tile: Vector2i = ships[0].tile_pos
	var tile_size: float = world_grid.TILE_SIZE
	return Vector3((float(tile.x) + 0.5) * tile_size, 0.0, (float(tile.y) + 0.5) * tile_size)


func _farm_marker(player_index: int) -> Node3D:
	for child in get_children():
		if child is Node3D and String(child.name).begins_with("LanghusMarker") \
				and int(child.get_meta("player_index", -1)) == player_index:
			return child
	return null


## Move the camera to one visible farm. A hidden farm, or a player still at sea, is left alone.
func _focus_camera_on_farm(player_index: int) -> void:
	var farm := _farm_marker(player_index) if player_index >= 0 else _perspective_farm()
	if farm == null or not farm.visible:
		return
	_fly_camera_to(farm)


func _fly_camera_to(farm: Node3D) -> void:
	if _ground_first_person_camera and _ground_first_person_camera.is_active():
		_ground_first_person_camera.activate_at_marker(farm)
		return
	var cam_ctrl := _camera_controller()
	if cam_ctrl:
		cam_ctrl.fly_to(farm.global_position)


func _toggle_farm_signs() -> void:
	_farm_signs_on = not _farm_signs_on
	_refresh_farm_signs()


## Name and a few figures above farms the current perspective can already see.
func _refresh_farm_signs() -> void:
	if _farm_signs and is_instance_valid(_farm_signs):
		var old := _farm_signs
		_farm_signs = null
		if old.get_parent() == self:
			remove_child(old)
		old.queue_free()
	if not _farm_signs_on or world_grid == null:
		return
	_farm_signs = Node3D.new()
	_farm_signs.name = "FarmSigns"
	add_child(_farm_signs)
	for child in get_children():
		if not (child is Node3D) or not child.has_meta("player_index") or not child.visible:
			continue
		var idx := int(child.get_meta("player_index"))
		var tile: Vector2i = world_grid.get_settlement_tile(idx)
		if _exploration_view.knowledge() != null and _exploration_view.tile_state(tile) != 2:
			continue
		var label := Label3D.new()
		label.name = "FarmSign_%d" % idx
		label.text = _farm_sign_text(idx)
		label.position = (child as Node3D).position + Vector3(0.0, 14.0, 0.0)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.fixed_size = true
		label.font_size = 32
		label.pixel_size = 0.001
		label.outline_size = 10
		label.modulate = Color(0.96, 0.93, 0.84)
		label.outline_modulate = Color(0.1, 0.08, 0.05)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.no_depth_test = true
		label.render_priority = 100
		label.outline_render_priority = 99
		label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_farm_signs.add_child(label)


func _farm_sign_text(player_index: int) -> String:
	var player_id := GameState.get_player_id_at_index(player_index)
	var player := GameState.get_player(player_id)
	if player == null:
		return ""
	return "%s\n%d folk · %d skip\nmat %d · ære %d" % [
		player.display_name,
		player.langhus_population,
		GameState.get_player_ships(player_index).size(),
		SettlementEconomy.food_in(player.resources),
		int(player.resources.get(ResourceConstants.Id.HONOR, 0)),
	]


## Longhouse of the player whose knowledge is shown; the first farm in observer mode.
func _perspective_farm() -> Node3D:
	for child in get_children():
		if child is Node3D and String(child.name).begins_with("LanghusMarker") and child.has_meta("player_index") \
				and GameState.get_player_id_at_index(int(child.get_meta("player_index"))) == _exploration_view.player_id:
			return child
	return langhus_marker if langhus_marker and is_instance_valid(langhus_marker) else null


func _toggle_minimap() -> void:
	var minimap = get_node_or_null("UI/Minimap")
	if minimap:
		minimap.visible = not minimap.visible


func _on_help_pressed() -> void:
	if help_dialog_instance:
		help_dialog_instance.show()
		help_dialog_instance.popup_centered()
		return
	help_dialog_instance = help_dialog_scene.instantiate() as Window
	$UI.add_child(help_dialog_instance)
	if help_dialog_instance.has_signal("key_forwarded"):
		help_dialog_instance.key_forwarded.connect(_handle_key)
	help_dialog_instance.popup_centered()


func open_langhus(player_index: int = -1) -> void:
	if not GameSession.has_human_player():
		_focus_camera_on_farm(player_index)
		return
	var player_id := GameState.get_player_id_at_index(player_index) if player_index >= 0 else (GameState.get_current_human_player_id() if GameSession.has_human_player() else "")
	var p := GameState.get_player(player_id)
	if p == null:
		return
	if langhus_instance:
		return
	langhus_instance = langhus_scene.instantiate()
	langhus_instance.set("inspected_player_id", player_id)
	langhus_instance.set("read_only", not p.is_human or not GameSession.has_human_player())
	langhus_instance.closed.connect(close_langhus)
	$UI.add_child(langhus_instance)
	if loading_screen and is_instance_valid(loading_screen) and loading_screen.visible:
		loading_screen.visible = false
		_loading_screen_hidden_for_langhus = true
	print("Langhus opened")


func close_langhus() -> void:
	if langhus_instance:
		langhus_instance.queue_free()
		langhus_instance = null
		if _loading_screen_hidden_for_langhus and loading_screen and is_instance_valid(loading_screen):
			loading_screen.visible = true
			_loading_screen_hidden_for_langhus = false
		var en_turn_btn = get_node_or_null("UI/EnTurnBtn") as BaseButton
		if en_turn_btn:
			en_turn_btn.grab_focus()
		print("Langhus closed")


func open_naust() -> void:
	if not GameSession.has_human_player():
		return
	if naust_instance:
		return
	naust_instance = naust_scene.instantiate()
	naust_instance.closed.connect(close_naust)
	$UI.add_child(naust_instance)
	if loading_screen and is_instance_valid(loading_screen) and loading_screen.visible:
		loading_screen.visible = false
		_loading_screen_hidden_for_langhus = true
	print("Naust opened")


func close_naust() -> void:
	if naust_instance:
		naust_instance.queue_free()
		naust_instance = null
		if _loading_screen_hidden_for_langhus and loading_screen and is_instance_valid(loading_screen):
			loading_screen.visible = true
			_loading_screen_hidden_for_langhus = false
		var en_turn_btn = get_node_or_null("UI/EnTurnBtn") as BaseButton
		if en_turn_btn:
			en_turn_btn.grab_focus()
		print("Naust closed")


func _auto_open_pending_event() -> void:
	if event_modal_instance and is_instance_valid(event_modal_instance):
		return
	var goal_tiles := _ship_presenter.get_goal_water_tiles()
	for unit in GameState.ships:
		if not unit.has_pending_event() or unit.returning:
			continue
		if unit.tile_pos not in goal_tiles:
			continue
		if unit.event.get("target_player_id", "") != GameState.get_current_human_player_id():
			continue
		var node := _ship_presenter.get_node_for_unit(unit)
		if node:
			open_ship_event_modal(node)
			return


func open_ship_event_modal(ship: Node) -> void:
	if not GameSession.has_human_player():
		return
	if event_modal_instance and is_instance_valid(event_modal_instance):
		return
	var unit := WorldShipPresenter.get_unit_for_node(ship)
	if not unit or not unit.has_event():
		return
	var ev: Dictionary = unit.event
	ship.set_meta("event_modal_opened_once", true)
	_event_modal_is_no_food = false
	_set_event_pause(true)
	event_modal_instance = event_modal_scene.instantiate()
	event_modal_instance.closed.connect(close_ship_event_modal)
	event_modal_instance.yes_pressed.connect(_on_ship_event_yes.bind(ship))
	event_modal_instance.no_pressed.connect(_on_ship_event_no.bind(ship))
	$UI.add_child(event_modal_instance)
	event_modal_instance.set_title(ev.get("title", ""))
	event_modal_instance.set_body(ev.get("body", ""))
	event_modal_instance.set_event_type(ev.get("type", "Trade"))


func close_ship_event_modal() -> void:
	var was_no_food: bool = _event_modal_is_no_food
	if event_modal_instance:
		event_modal_instance.queue_free()
		event_modal_instance = null
		_event_modal_is_no_food = false
		var en_turn_btn = get_node_or_null("UI/EnTurnBtn") as BaseButton
		if en_turn_btn:
			en_turn_btn.grab_focus()
	if was_no_food and _pending_game_over_reason != "":
		_show_game_over_dialog(_pending_game_over_reason)
		_pending_game_over_reason = ""
		return
	if GameSession.has_human_player():
		_auto_open_pending_event()
	if not (event_modal_instance and is_instance_valid(event_modal_instance)):
		_set_event_pause(false)


func _set_event_pause(paused: bool) -> void:
	_hud.set_paused_for_event(paused)


func _on_ship_event_yes(ship: Node) -> void:
	var unit := WorldShipPresenter.get_unit_for_node(ship)
	if unit:
		var player_id: String = GameState.get_current_human_player_id()
		GameState.perform_action(player_id, "resolve_event", {"unit": unit, "choice": "yes"})
	close_ship_event_modal()
	_ship_presenter.ship_event_choose_exit(ship)


func _on_ship_event_no(ship: Node) -> void:
	var unit := WorldShipPresenter.get_unit_for_node(ship)
	if unit:
		var player_id: String = GameState.get_current_human_player_id()
		GameState.perform_action(player_id, "resolve_event", {"unit": unit, "choice": "no"})
	close_ship_event_modal()
	_ship_presenter.ship_event_choose_exit(ship)


func _on_shipwrecked(unit: ShipUnit, _snapshot: Dictionary) -> void:
	if _event_notices and unit != null:
		_event_notices.post(unit.home_player_index, "Forlis")


func _on_event_no_food(event_dict: Dictionary) -> void:
	var pid := str(event_dict.get("player_id", ""))
	var index := _player_index(pid)
	if _event_notices and index >= 0:
		_event_notices.post(index, "Sult")
	## The human still gets the modal for their own hunger. AI-only keeps the log and the label.
	if not GameSession.has_human_player():
		return
	if pid != "" and pid != GameState.get_current_human_player_id():
		return
	if event_modal_instance and is_instance_valid(event_modal_instance):
		return
	_event_modal_is_no_food = true
	_set_event_pause(true)
	event_modal_instance = event_modal_scene.instantiate()
	event_modal_instance.closed.connect(close_ship_event_modal)
	event_modal_instance.yes_pressed.connect(close_ship_event_modal)
	event_modal_instance.no_pressed.connect(close_ship_event_modal)
	$UI.add_child(event_modal_instance)
	event_modal_instance.set_title(event_dict.get("title", "Mangler mat"))
	event_modal_instance.set_body(event_dict.get("body", ""))
	event_modal_instance.set_event_type(event_dict.get("type", "GameOverNoFood"))


func _player_index(player_id: String) -> int:
	for i in GameSession.players.size():
		var player = GameSession.players[i]
		if player and player.id == player_id:
			return i
	return -1


func _on_game_over(reason: String) -> void:
	_pending_game_over_reason = reason
	if not (event_modal_instance and is_instance_valid(event_modal_instance)):
		_show_game_over_dialog(reason)
		_pending_game_over_reason = ""


func _show_game_over_dialog(reason: String) -> void:
	var dialog := AcceptDialog.new()
	dialog.dialog_text = reason
	dialog.title = "Game over"
	dialog.confirmed.connect(func(): get_tree().change_scene_to_file("res://start_screen/start_screen.tscn"))
	dialog.close_requested.connect(func(): get_tree().change_scene_to_file("res://start_screen/start_screen.tscn"))
	var ui: CanvasLayer = get_node_or_null("UI") as CanvasLayer
	if ui:
		ui.add_child(dialog)
	else:
		add_child(dialog)
	dialog.popup_centered()


func new_game() -> void:
	print("World: Starting new game...")
	_spawn_initial_ship = true
	GameState.tick_count = 0
	ShipNameGenerator.reset()
	_show_loading_screen()
	await get_tree().process_frame
	_update_loading(10, "Starter nytt spill...")
	terrain_renderer.clear_terrain()
	_ship_presenter.clear_ships()
	_update_loading(30, "Genererer verden...")
	await get_tree().process_frame
	GameSession.start_new_game(world_grid)


func save_game() -> void:
	print("World: Saving game...")
	var notices: Array = _event_notices.to_array() if _event_notices else []
	if SaveSystem.save_game(world_grid, "", 0.0, notices):
		print("World: Game saved successfully!")
	else:
		push_error("World: Failed to save game!")


func _on_save_and_exit() -> void:
	save_game()
	get_tree().change_scene_to_file("res://start_screen/start_screen.tscn")


func _load_saved_game() -> void:
	_spawn_initial_ship = false
	var save_path: String = GameSession.pending_save_file
	GameSession.pending_save_file = ""
	var save_data = SaveSystem.load_game(save_path)
	if save_data.is_empty():
		push_warning("World: No save data, generating new world")
		GameSession.start_new_game(world_grid)
		return
	_loaded_notices = save_data.get("farm_notices", [])
	_update_loading(30, "Gjenoppretter verden...")
	await get_tree().process_frame
	SaveSystem.apply_world_data(world_grid, save_data)
	GameSession.pending_load_ai_observation = false
	_update_loading(50, "Gjenoppretter spilltilstand...")
	await get_tree().process_frame
	SaveSystem.apply_game_state(save_data)


func _setup_exploration_view() -> void:
	if not is_instance_valid(_exploration_fog):
		_exploration_fog = WorldExplorationFog.new()
		add_child(_exploration_fog)
		_exploration_fog.setup(world_grid, _exploration_view)
	var minimap = get_node_or_null("UI/Minimap")
	if minimap:
		minimap.perspective = _exploration_view
	if not is_instance_valid(_perspective_picker):
		_perspective_picker = OptionButton.new()
		_perspective_picker.position = Vector2(10, 254)
		_perspective_picker.size = Vector2(240, 32)
		_perspective_picker.focus_mode = Control.FOCUS_NONE
		$UI.add_child(_perspective_picker)
		_perspective_picker.item_selected.connect(_on_perspective_selected)
	_perspective_picker.clear()
	_perspective_picker.add_item("Observer – hele verden")
	_perspective_picker.set_item_metadata(0, "")
	for i in GameSession.players.size():
		var pid := GameState.get_player_id_at_index(i)
		_perspective_picker.add_item(GameState.get_player_display_name(pid))
		_perspective_picker.set_item_metadata(i + 1, pid)
	_perspective_picker.visible = not GameSession.has_human_player()
	_reset_exploration_view()

func _reset_exploration_view() -> void:
	_exploration_view.player_id = ExplorationPerspective.start_player_id(GameSession.has_human_player(),
		GameState.get_current_human_player_id(), GameState.get_player_id_at_index(0))
	_refresh_exploration_view()

func _select_ship_perspective(ship: Node3D) -> void:
	if not GameSession.has_human_player():
		_exploration_view.select_ship(WorldShipPresenter.get_unit_for_node(ship))
		_refresh_exploration_view()

func _on_perspective_selected(index: int) -> void:
	if GameSession.has_human_player():
		return
	_switch_to_overview_camera()
	if _camera_controller():
		_camera_controller().stop_follow()
	_exploration_view.player_id = str(_perspective_picker.get_item_metadata(index))
	_refresh_exploration_view()
	var viewed := _viewed_player_index()
	var farm := _farm_marker(viewed)
	if _camera_controller():
		if farm:
			_camera_controller().fly_to(farm.global_position)
		else:
			_camera_controller().fly_to(_player_focus_position(viewed))

func _refresh_exploration_view() -> void:
	if not is_instance_valid(_exploration_fog):
		return
	_exploration_fog.refresh()
	if is_instance_valid(_perspective_picker):
		for i in _perspective_picker.item_count:
			if str(_perspective_picker.get_item_metadata(i)) == _exploration_view.player_id:
				_perspective_picker.select(i)
				break
	var minimap = get_node_or_null("UI/Minimap")
	if minimap:
		minimap.queue_redraw()
	for ship in get_tree().get_nodes_in_group("world_ships"):
		var unit := WorldShipPresenter.get_unit_for_node(ship)
		ship.visible = _exploration_view.ship_visible(unit)
	for child in get_children():
		if child is Node3D and child.has_meta("exploration_settlement_index"):
			var idx: int = child.get_meta("exploration_settlement_index")
			child.visible = _exploration_view.tile_state(world_grid.get_settlement_tile(idx)) == 2
	if _event_notices:
		_event_notices.mark_dirty()
	if _hud:
		_hud.update_resources_info()
	if _farm_signs_on:
		_refresh_farm_signs()

func can_inspect_world_node(node: Node) -> bool:
	if node is Node3D and not node.is_visible_in_tree():
		return false
	if _exploration_view.knowledge() == null:
		return true
	if node.has_meta("player_index"):
		if not GameSession.has_human_player():
			return true
		return GameState.get_player_id_at_index(int(node.get_meta("player_index"))) == _exploration_view.player_id
	if node.is_in_group("world_ships"):
		var unit := WorldShipPresenter.get_unit_for_node(node)
		return unit != null and not unit.is_outside and GameState.get_player_id_at_index(unit.home_player_index) == _exploration_view.player_id
	return node == naust_marker and GameSession.has_human_player()
