class_name WorldInputController
extends RefCounted
## Keyboard and tile clicks. World keeps one-line forwards. Talks to the world through _host, so world.gd only forwards.

var _host: Node3D


func _init(host: Node3D) -> void:
	_host = host


func _input(event: InputEvent) -> void:
	if _host.loading_screen and is_instance_valid(_host.loading_screen):
		return
	if not (event is InputEventKey and event.pressed):
		_host._pointer.handle_mouse_click(event)
		return
	_handle_key(event as InputEventKey)

func _handle_key(key_event: InputEventKey) -> void:
	if key_event.keycode == InputActions.KEY_PAUSE:
		if not (_host.event_modal_instance and is_instance_valid(_host.event_modal_instance)):
			_host._hud.toggle_pause()
			_host.get_viewport().set_input_as_handled()
		return
	if key_event.keycode == InputActions.KEY_CLOSE:
		if _host.help_dialog_instance and _host.help_dialog_instance.visible:
			_host.help_dialog_instance.hide()
		elif _host._ship_first_person_camera and _host._ship_first_person_camera.camera.current:
			_host._ship_first_person_camera.exit_camera()
			if _host._camera_controller():
				_host._camera_controller().stop_follow()
		elif _host.naust_instance and _host.naust_instance.visible:
			_host.close_naust()
		elif _host.langhus_instance and _host.langhus_instance.visible:
			_host.close_langhus()
		elif _host.is_ground_first_person_active():
			# Release captured mouse so UI (e.g. Save & Exit) works; same as O (overview).
			_host._toggle_orbital_ground_camera()
		elif _host._camera_controller() and _host._camera_controller().get_follow_target():
			_host._camera_controller().stop_follow()
		_host.get_viewport().set_input_as_handled()
		return
	if key_event.keycode == InputActions.KEY_HELP:
		_host._toggle_help()
		_host.get_viewport().set_input_as_handled()
		return
	if key_event.keycode == InputActions.KEY_LOG:
		_host._hud.toggle_log_panel()
		_host.get_viewport().set_input_as_handled()
		return
	if key_event.keycode == InputActions.KEY_ORBITAL:
		if not (_host._ship_first_person_camera and _host._ship_first_person_camera.camera.current):
			_host._toggle_orbital_ground_camera()
		_host.get_viewport().set_input_as_handled()
		return
	if (_host.langhus_instance and _host.langhus_instance.visible) or (_host.naust_instance and _host.naust_instance.visible) or (_host.event_modal_instance and _host.event_modal_instance.visible):
		return
	var ship_index: int = _host._ship_hotkey_index(key_event.keycode)
	if ship_index >= 0:
		_host._on_ship_hotkey(ship_index)
		_host.get_viewport().set_input_as_handled()
		return
	if _host._ship_first_person_camera and _host._ship_first_person_camera.camera.current:
		return
	match key_event.keycode:
		InputActions.KEY_NEXT_TURN, KEY_KP_ENTER:
			_host.advance_turn_from_hud()
			_host.get_viewport().set_input_as_handled()
		InputActions.KEY_NAUST:
			_host.open_naust()
		InputActions.KEY_SAVE:
			if key_event.ctrl_pressed:
				_host.save_game()
		InputActions.KEY_LANGHUS:
			if not GameSession.has_human_player():
				_host._focus_camera_on_settlement()
			elif _host.langhus_instance:
				_host.close_langhus()
			else:
				_host.open_langhus()
		InputActions.KEY_SIGN:
			_host._toggle_farm_signs()
		InputActions.KEY_GRID:
			if _host.terrain_renderer:
				_host.terrain_renderer.toggle_grid()
		InputActions.KEY_SETTLEMENT:
			_host._focus_camera_on_settlement()
		InputActions.KEY_MINIMAP:
			_toggle_minimap()

func _toggle_minimap() -> void:
	var minimap = _host.get_node_or_null("UI/Minimap")
	if minimap:
		minimap.visible = not minimap.visible

func handle_world_tile_click(tile_pos: Vector2i) -> void:
	if tile_pos == _host.world_grid.get_human_settlement_tile():
		_host.open_langhus()
		return
	print("Clicked tile: (%d, %d)" % [tile_pos.x, tile_pos.y])
