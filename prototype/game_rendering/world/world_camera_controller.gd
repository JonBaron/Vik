class_name WorldCameraController
extends RefCounted
## Cameras, ship hotkeys and where the view flies. Talks to the world through _host, so world.gd only forwards.

var _host: Node3D


func _init(host: Node3D) -> void:
	_host = host


func enter_ship_first_person(ship: Node3D) -> void:
	if not _host._ship_first_person_camera:
		push_warning("World: _ship_first_person_camera is null")
		return
	if not ship or not is_instance_valid(ship):
		push_warning("World: ship is invalid")
		return
	if _host._ground_first_person_camera and _host._ground_first_person_camera.is_active():
		_host._ground_first_person_camera.deactivate()
	print("World: Entering first-person on ship '%s' at %s" % [ship.name, ship.global_position])
	_host._select_ship_perspective(ship)
	_host._ship_first_person_camera.enter(ship, _exit_ship_first_person)

func _exit_ship_first_person() -> void:
	if GameSession.has_human_player() and _host._ground_first_person_camera and _host.langhus_marker and is_instance_valid(_host.langhus_marker):
		_host._ground_first_person_camera.activate_at_marker(_host.langhus_marker)
	else:
		var cam_ctrl := _host.get_node_or_null("CameraController") as CameraController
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
	var ships := _host.get_tree().get_nodes_in_group("world_ships")
	if index < 0 or index >= ships.size():
		return null
	var ship := ships[index] as Node3D
	return ship if ship and is_instance_valid(ship) else null

## 1–9, 0: fly the overview camera to ship N and follow it; same key again while following boards it.
func _on_ship_hotkey(index: int) -> void:
	var ship := _ship_by_index(index)
	var cam_ctrl: CameraController = _host._camera_controller()
	if ship == null or cam_ctrl == null:
		return
	var unit := WorldShipPresenter.get_unit_for_node(ship)
	if GameSession.has_human_player():
		if not _host._exploration_view.ship_visible(unit):
			return
	elif not _host._exploration_view.can_follow(unit):
		return
	if cam_ctrl.camera.current and cam_ctrl.get_follow_target() == ship:
		print("World: Entering first-person on ship #%d '%s'" % [index + 1, ship.name])
		enter_ship_first_person(ship)
		return
	_switch_to_overview_camera()
	print("World: Following ship #%d '%s'" % [index + 1, ship.name])
	cam_ctrl.follow(ship)
	_host._select_ship_perspective(ship)

## Leave any first-person camera and make the orbital overview camera current.
func _switch_to_overview_camera() -> void:
	if _host._ship_first_person_camera and _host._ship_first_person_camera.camera.current:
		_host._ship_first_person_camera.exit_camera()
	if is_ground_first_person_active():
		_host._ground_first_person_camera.deactivate()
	var cam_ctrl: CameraController = _host._camera_controller()
	if cam_ctrl and cam_ctrl.camera and not cam_ctrl.camera.current:
		cam_ctrl.camera.make_current()
		var listener = cam_ctrl.camera.get_node_or_null("AudioListener") as AudioListener3D
		if listener:
			listener.make_current()

func _toggle_orbital_ground_camera() -> void:
	if not GameSession.has_human_player() or _host._ground_first_person_camera == null:
		return
	var cam_ctrl := _host.get_node_or_null("CameraController") as CameraController
	if cam_ctrl == null or cam_ctrl.camera == null:
		return
	if _host._ground_first_person_camera.is_active():
		_host._ground_first_person_camera.deactivate()
		cam_ctrl.camera.make_current()
		var listener = cam_ctrl.camera.get_node_or_null("AudioListener") as AudioListener3D
		if listener:
			listener.make_current()
	else:
		_host._ground_first_person_camera.activate_below_orbital_focus(cam_ctrl)

func _focus_camera_on_settlement() -> void:
	var index := _viewed_player_index()
	var farm := _farm_marker(index)
	if farm:
		if not farm.visible:
			return
		_fly_camera_to(farm)
		return
	var cam_ctrl: CameraController = _host._camera_controller()
	if cam_ctrl:
		cam_ctrl.fly_to(_player_focus_position(index))

## Farm when this player has one, otherwise the start ship. The camera uses this before a farm exists.
func _player_focus_position(player_index: int) -> Vector3:
	var farm := _farm_marker(player_index)
	if farm:
		return farm.global_position
	var ships := GameState.get_player_ships(player_index)
	if ships.is_empty() or _host.world_grid == null:
		return Vector3.ZERO
	var tile: Vector2i = ships[0].tile_pos
	var tile_size: float = _host.world_grid.TILE_SIZE
	return Vector3((float(tile.x) + 0.5) * tile_size, 0.0, (float(tile.y) + 0.5) * tile_size)

func is_world_camera_movement_paused() -> bool:
	if _host.loading_screen and is_instance_valid(_host.loading_screen):
		return true
	if _host._hud.is_paused():
		return true
	if _host.langhus_instance and _host.langhus_instance.visible:
		return true
	if _host.naust_instance and _host.naust_instance.visible:
		return true
	if _host.event_modal_instance and _host.event_modal_instance.visible:
		return true
	return false

func is_ground_first_person_active() -> bool:
	return _host._ground_first_person_camera != null and _host._ground_first_person_camera.has_method("is_active") and _host._ground_first_person_camera.is_active()

func _apply_first_person_mouse_cursor() -> void:
	var ship_fp: bool = _host._ship_first_person_camera != null and _host._ship_first_person_camera.camera.current
	var ground_fp := is_ground_first_person_active()
	if not ship_fp and not ground_fp:
		return
	if is_world_camera_movement_paused():
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)
		return
	if _host.fp_show_cursor_for_clickable:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
	else:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)

## Move the camera to one visible farm. A hidden farm, or a player still at sea, is left alone.
func _focus_camera_on_farm(player_index: int) -> void:
	var farm: Node3D = _farm_marker(player_index) if player_index >= 0 else _host._perspective_farm()
	if farm == null or not farm.visible:
		return
	_fly_camera_to(farm)

func _fly_camera_to(farm: Node3D) -> void:
	if _host._ground_first_person_camera and _host._ground_first_person_camera.is_active():
		_host._ground_first_person_camera.activate_at_marker(farm)
		return
	var cam_ctrl: CameraController = _host._camera_controller()
	if cam_ctrl:
		cam_ctrl.fly_to(farm.global_position)

func _farm_marker(player_index: int) -> Node3D:
	for child in _host.get_children():
		if child is Node3D and String(child.name).begins_with("LanghusMarker") \
				and int(child.get_meta("player_index", -1)) == player_index:
			return child
	return null

func _viewed_player_index() -> int:
	var index: int = _host._player_index(_host._exploration_view.player_id) if _host._exploration_view else -1
	return index if index >= 0 else 0

## Bottom-of-screen hint follows the active camera, so it only lists keys that work right now.
func _update_controls_hint() -> void:
	var label := _host.get_node_or_null("UI/ControlsHint") as Label
	if label == null:
		return
	var text: String
	if _host._ship_first_person_camera and _host._ship_first_person_camera.camera.current:
		text = "Mus / Q E – Se rundt | Z / X – Se opp/ned | R / F – Zoom | 1–9, 0 – Følg annet skip | Esc – Tilbake"
	elif is_ground_first_person_active():
		text = "WASD – Gå/fly | Shift – Opp | Ctrl – Ned og land | O / Esc – Oversikt | 1–9, 0 – Følg skip | Klikk skip – Om bord"
	else:
		var parts: Array[String] = []
		var cam_ctrl: CameraController = _host._camera_controller()
		var followed: Node3D = cam_ctrl.get_follow_target() if cam_ctrl else null
		if followed:
			var idx := _host.get_tree().get_nodes_in_group("world_ships").find(followed)
			parts.append("Følger skip %d: %s (samme tall – om bord, Esc/WASD – slipp)" % [idx + 1, followed.name])
		parts.append("WASD/piler – Panorer | Q/E – Roter | R/F/hjul – Zoom | Z/X – Vipp | 1–9, 0 – Følg skip")
		if GameSession.has_human_player():
			parts.append("G – Bosetting | O – Førsteperson")
		parts.append("Space – Pause | F1 – Hjelp")
		text = " | ".join(parts)
	if label.text != text:
		label.text = text
