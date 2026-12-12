class_name WorldLifecycleController
extends RefCounted
## Terrain startup, turns, founding and wreck notices. Talks to the world through _host, so world.gd only forwards.

var _host: Node3D
## Coalesce founding presentations: several farms in one turn remesh once.
var _founded_dirty: bool = false
var _founded_focus: int = -1
var _presenting_founded: bool = false


func _init(host: Node3D) -> void:
	_host = host


func _on_terrain_generated() -> void:
	if _host._terrain_generating:
		push_warning("World: terrain_generated signal received while already generating - ignoring duplicate")
		return
	_host._terrain_generating = true
	_host._update_loading(40, "Bygger landskap...")
	print("World: Terrain generated, creating 3D mesh...")
	var cam_ctrl := _host.get_node_or_null("CameraController") as CameraController
	if cam_ctrl and _host.world_grid:
		cam_ctrl.set_map_size(_host.world_grid.grid_size * _host.world_grid.TILE_SIZE)
	await _host.get_tree().process_frame
	await _host.terrain_renderer.generate_terrain(Callable(_host, "_update_loading"))
	_host._update_loading(92, "Setter opp spill...")
	await _host.get_tree().process_frame
	_host._settlement_markers.rebuild(_host, _host.world_grid, _host.terrain_renderer)
	_sync_settlement_refs()
	_host._village_people.rebuild(_host.world_grid)
	if not GameSession.has_human_player():
		if cam_ctrl and cam_ctrl.camera:
			cam_ctrl.camera.make_current()
			var olistener = cam_ctrl.camera.get_node_or_null("AudioListener") as AudioListener3D
			if olistener:
				olistener.make_current()
	_host.terrain_renderer.apply_season(GameState.get_phase(), false)
	WorkArea.apply_phase_under(_host, GameState.get_phase())
	_host._prev_phase = GameState.get_phase()
	_host._update_loading(98, "Ferdig!")
	await _host.get_tree().create_timer(0.3).timeout
	if not GameState.ships.is_empty():
		_host._ship_presenter.restore_ships()
	else:
		GameState.spawn_starter_boats()
		_host._ship_presenter.flush()
	if cam_ctrl and _host.langhus_marker and is_instance_valid(_host.langhus_marker):
		cam_ctrl.focus_on(_host.langhus_marker.global_position)
	elif cam_ctrl and not GameState.ships.is_empty():
		cam_ctrl.focus_on(_host._player_focus_position(0))
	_host._setup_exploration_view()
	var start_farm: Node3D = _host._perspective_farm()
	if cam_ctrl and start_farm:
		cam_ctrl.focus_on(start_farm.global_position)
	_host._hide_loading_screen()
	if GameSession.has_human_player() and _host._ground_first_person_camera and _host.langhus_marker and is_instance_valid(_host.langhus_marker):
		_host._ground_first_person_camera.activate_at_marker(_host.langhus_marker)
	_host._hud.update_turn_info()
	ObserverLog.log_tile_map(_host.world_grid)
	_host._hud.create_paused_and_debug_labels()
	_host._hud.start_auto_tick_timer()
	_host._ship_presenter.capture_water_material()
	if _host._ship_presenter.wake.has_water_material():
		print("World: Water material acquired for wake uniforms")
	_host._terrain_generating = false
	if _host._event_notices and not _host._loaded_notices.is_empty():
		_host._event_notices.restore(_host._loaded_notices)
		_host._loaded_notices = []
		_host._event_notices.follow(_host, false)
	print("World: Ready!")

func _sync_settlement_refs() -> void:
	_host.langhus_marker = _host._settlement_markers.langhus_marker
	_host.naust_marker = _host._settlement_markers.naust_marker
	_host._pointer.sync_markers(_host.langhus_marker, _host.naust_marker)

func _on_turn_advanced(_tick_count: int, _season: int) -> void:
	_host._hud.update_turn_info()
	var phase: int = GameState.get_phase()
	if _host.terrain_renderer and _host.terrain_renderer.terrain_mesh_instance and phase != _host._prev_phase:
		_host._prev_phase = phase
		_host.terrain_renderer.apply_season(phase, true)
		WorkArea.apply_phase_under(_host, phase)
	_host._ship_presenter.update_ships_arrival_visibility()
	_host._ship_presenter.sync_all_cargo()
	_host._village_people.refresh_families()
	_host._refresh_exploration_view()
	if _host._event_notices:
		_host._event_notices.expire(_tick_count)
	if GameSession.has_human_player():
		_host._auto_open_pending_event()

func advance_turn_from_hud() -> void:
	if _host._hud.is_paused():
		return
	if _host.loading_screen and is_instance_valid(_host.loading_screen):
		return
	if (_host.langhus_instance and _host.langhus_instance.visible) or (_host.naust_instance and _host.naust_instance.visible):
		return
	var player_id: String = GameState.get_turn_trigger_player_id()
	GameState.perform_action(player_id, "advance_turn", {})

func _process(delta: float) -> void:
	_host._pointer.update_hover()
	_host._apply_first_person_mouse_cursor()
	_host._ship_presenter.process_wake(delta)
	_host._ship_presenter.process_pending()
	_host._village_people.update_signs(_host.get_viewport().get_camera_3d())
	if _host._event_notices:
		_host._event_notices.follow(_host, _host._hud.is_paused())
	_host._village_people.process_pending()
	_host._update_controls_hint()
	_host._hud.update_debug_timer_label()

func _on_settlement_founded(index: int) -> void:
	if _host.terrain_renderer == null or _host.world_grid == null:
		return
	_founded_dirty = true
	_founded_focus = index
	if not _presenting_founded:
		_present_founded_settlements()


## A paid workplace or longhouse level changed: rebuild meshes and village signs (#124/#125).
func _on_settlement_facilities_changed() -> void:
	if _host.terrain_renderer == null or _host.world_grid == null:
		return
	if _presenting_founded:
		return
	_host._settlement_markers.rebuild(_host, _host.world_grid, _host.terrain_renderer)
	_sync_settlement_refs()
	_host._village_people.rebuild(_host.world_grid)
	WorkArea.apply_phase_under(_host, GameState.get_phase())


## Remesh the natural slope, clear yard foliage, then place buildings on the finished surface (#210).
func _present_founded_settlements() -> void:
	_presenting_founded = true
	while _founded_dirty:
		_founded_dirty = false
		var focus: int = _founded_focus
		await _host.terrain_renderer.remesh_from_heightmap()
		for i in GameSession.players.size():
			var tile: Vector2i = _host.world_grid.get_settlement_tile(i)
			if tile.x >= 0 and tile.y >= 0:
				_host.terrain_renderer.clear_settlement_foliage(tile)
		_host.terrain_renderer.apply_season(GameState.get_phase(), false)
		WorkArea.apply_phase_under(_host, GameState.get_phase())
		_host._settlement_markers.rebuild(_host, _host.world_grid, _host.terrain_renderer)
		_sync_settlement_refs()
		_host._village_people.rebuild(_host.world_grid)
		_host._refresh_exploration_view()
		if focus == _host._viewed_player_index():
			var farm: Node3D = _host._farm_marker(focus)
			if farm and farm.visible:
				var cam_ctrl: CameraController = _host._camera_controller()
				if cam_ctrl:
					cam_ctrl.focus_on(farm.global_position)
	_presenting_founded = false

func _on_ship_arrived(unit: ShipUnit, player_index: int) -> void:
	if _host._event_notices == null or unit == null:
		return
	var title := str(unit.event.get("title", ""))
	if title.is_empty():
		title = "Fremmed skip"
	_host._event_notices.post(player_index, title)

func _on_shipwrecked(unit: ShipUnit, _snapshot: Dictionary) -> void:
	if _host._event_notices and unit != null:
		_host._event_notices.post(unit.home_player_index, "Forlis")

func _player_index(player_id: String) -> int:
	for i in GameSession.players.size():
		var player = GameSession.players[i]
		if player and player.id == player_id:
			return i
	return -1
