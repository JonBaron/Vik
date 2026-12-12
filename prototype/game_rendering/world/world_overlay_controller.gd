class_name WorldOverlayController
extends RefCounted
## Langhus, naust, events, help and game over. Talks to the world through _host, so world.gd only forwards.

var _host: Node3D


func _init(host: Node3D) -> void:
	_host = host


func open_langhus(player_index: int = -1) -> void:
	if not GameSession.has_human_player():
		_host._focus_camera_on_farm(player_index)
		return
	var player_id := GameState.get_player_id_at_index(player_index) if player_index >= 0 else (GameState.get_current_human_player_id() if GameSession.has_human_player() else "")
	var p := GameState.get_player(player_id)
	if p == null:
		return
	if _host.langhus_instance:
		return
	_host.langhus_instance = _host.langhus_scene.instantiate()
	_host.langhus_instance.set("inspected_player_id", player_id)
	_host.langhus_instance.set("read_only", not p.is_human or not GameSession.has_human_player())
	_host.langhus_instance.closed.connect(close_langhus)
	_host.get_node("UI").add_child(_host.langhus_instance)
	if _host.loading_screen and is_instance_valid(_host.loading_screen) and _host.loading_screen.visible:
		_host.loading_screen.visible = false
		_host._loading_screen_hidden_for_langhus = true
	print("Langhus opened")

func close_langhus() -> void:
	if _host.langhus_instance:
		_host.langhus_instance.queue_free()
		_host.langhus_instance = null
		if _host._loading_screen_hidden_for_langhus and _host.loading_screen and is_instance_valid(_host.loading_screen):
			_host.loading_screen.visible = true
			_host._loading_screen_hidden_for_langhus = false
		var en_turn_btn = _host.get_node_or_null("UI/EnTurnBtn") as BaseButton
		if en_turn_btn:
			en_turn_btn.grab_focus()
		print("Langhus closed")

func open_naust() -> void:
	if not GameSession.has_human_player():
		return
	if _host.naust_instance:
		return
	_host.naust_instance = _host.naust_scene.instantiate()
	_host.naust_instance.closed.connect(close_naust)
	_host.get_node("UI").add_child(_host.naust_instance)
	if _host.loading_screen and is_instance_valid(_host.loading_screen) and _host.loading_screen.visible:
		_host.loading_screen.visible = false
		_host._loading_screen_hidden_for_langhus = true
	print("Naust opened")

func close_naust() -> void:
	if _host.naust_instance:
		_host.naust_instance.queue_free()
		_host.naust_instance = null
		if _host._loading_screen_hidden_for_langhus and _host.loading_screen and is_instance_valid(_host.loading_screen):
			_host.loading_screen.visible = true
			_host._loading_screen_hidden_for_langhus = false
		var en_turn_btn = _host.get_node_or_null("UI/EnTurnBtn") as BaseButton
		if en_turn_btn:
			en_turn_btn.grab_focus()
		print("Naust closed")

func open_ship_event_modal(ship: Node) -> void:
	if not GameSession.has_human_player():
		return
	if _host.event_modal_instance and is_instance_valid(_host.event_modal_instance):
		return
	var unit := WorldShipPresenter.get_unit_for_node(ship)
	if not unit or not unit.has_event():
		return
	var ev: Dictionary = unit.event
	ship.set_meta("event_modal_opened_once", true)
	_host._event_modal_is_no_food = false
	_set_event_pause(true)
	_host.event_modal_instance = _host.event_modal_scene.instantiate()
	_host.event_modal_instance.closed.connect(close_ship_event_modal)
	_host.event_modal_instance.yes_pressed.connect(_on_ship_event_yes.bind(ship))
	_host.event_modal_instance.no_pressed.connect(_on_ship_event_no.bind(ship))
	_host.get_node("UI").add_child(_host.event_modal_instance)
	_host.event_modal_instance.set_title(ev.get("title", ""))
	_host.event_modal_instance.set_body(ev.get("body", ""))
	_host.event_modal_instance.set_event_type(ev.get("type", "Trade"))

func close_ship_event_modal() -> void:
	var was_no_food: bool = _host._event_modal_is_no_food
	if _host.event_modal_instance:
		_host.event_modal_instance.queue_free()
		_host.event_modal_instance = null
		_host._event_modal_is_no_food = false
		var en_turn_btn = _host.get_node_or_null("UI/EnTurnBtn") as BaseButton
		if en_turn_btn:
			en_turn_btn.grab_focus()
	if was_no_food and _host._pending_game_over_reason != "":
		_show_game_over_dialog(_host._pending_game_over_reason)
		_host._pending_game_over_reason = ""
		return
	if GameSession.has_human_player():
		_auto_open_pending_event()
	if not (_host.event_modal_instance and is_instance_valid(_host.event_modal_instance)):
		_set_event_pause(false)

func _on_ship_event_yes(ship: Node) -> void:
	var unit := WorldShipPresenter.get_unit_for_node(ship)
	if unit:
		var player_id: String = GameState.get_current_human_player_id()
		GameState.perform_action(player_id, "resolve_event", {"unit": unit, "choice": "yes"})
	close_ship_event_modal()
	_host._ship_presenter.ship_event_choose_exit(ship)

func _on_ship_event_no(ship: Node) -> void:
	var unit := WorldShipPresenter.get_unit_for_node(ship)
	if unit:
		var player_id: String = GameState.get_current_human_player_id()
		GameState.perform_action(player_id, "resolve_event", {"unit": unit, "choice": "no"})
	close_ship_event_modal()
	_host._ship_presenter.ship_event_choose_exit(ship)

func _auto_open_pending_event() -> void:
	if _host.event_modal_instance and is_instance_valid(_host.event_modal_instance):
		return
	var goal_tiles: Array = _host._ship_presenter.get_goal_water_tiles()
	for unit in GameState.ships:
		if not unit.has_pending_event() or unit.returning:
			continue
		if unit.tile_pos not in goal_tiles:
			continue
		if unit.event.get("target_player_id", "") != GameState.get_current_human_player_id():
			continue
		var node: Node3D = _host._ship_presenter.get_node_for_unit(unit)
		if node:
			open_ship_event_modal(node)
			return

func _set_event_pause(paused: bool) -> void:
	_host._hud.set_paused_for_event(paused)

func _on_event_no_food(event_dict: Dictionary) -> void:
	var pid := str(event_dict.get("player_id", ""))
	var index: int = _host._player_index(pid)
	if _host._event_notices and index >= 0:
		_host._event_notices.post(index, "Sult")
	## The human still gets the modal for their own hunger. AI-only keeps the log and the label.
	if not GameSession.has_human_player():
		return
	if pid != "" and pid != GameState.get_current_human_player_id():
		return
	if _host.event_modal_instance and is_instance_valid(_host.event_modal_instance):
		return
	_host._event_modal_is_no_food = true
	_set_event_pause(true)
	_host.event_modal_instance = _host.event_modal_scene.instantiate()
	_host.event_modal_instance.closed.connect(close_ship_event_modal)
	_host.event_modal_instance.yes_pressed.connect(close_ship_event_modal)
	_host.event_modal_instance.no_pressed.connect(close_ship_event_modal)
	_host.get_node("UI").add_child(_host.event_modal_instance)
	_host.event_modal_instance.set_title(event_dict.get("title", "Mangler mat"))
	_host.event_modal_instance.set_body(event_dict.get("body", ""))
	_host.event_modal_instance.set_event_type(event_dict.get("type", "GameOverNoFood"))

func _toggle_help() -> void:
	if _host.help_dialog_instance and _host.help_dialog_instance.visible:
		_host.help_dialog_instance.hide()
		return
	_on_help_pressed()

func _on_help_pressed() -> void:
	if _host.help_dialog_instance:
		_host.help_dialog_instance.show()
		_host.help_dialog_instance.popup_centered()
		return
	_host.help_dialog_instance = _host.help_dialog_scene.instantiate() as Window
	_host.get_node("UI").add_child(_host.help_dialog_instance)
	if _host.help_dialog_instance.has_signal("key_forwarded"):
		_host.help_dialog_instance.key_forwarded.connect(_host._handle_key)
	_host.help_dialog_instance.popup_centered()

func _on_game_over(reason: String) -> void:
	_host._pending_game_over_reason = reason
	if not (_host.event_modal_instance and is_instance_valid(_host.event_modal_instance)):
		_show_game_over_dialog(reason)
		_host._pending_game_over_reason = ""

func _show_game_over_dialog(reason: String) -> void:
	var dialog := AcceptDialog.new()
	dialog.dialog_text = reason
	dialog.title = "Game over"
	dialog.confirmed.connect(func(): _host.get_tree().change_scene_to_file("res://start_screen/start_screen.tscn"))
	dialog.close_requested.connect(func(): _host.get_tree().change_scene_to_file("res://start_screen/start_screen.tscn"))
	var ui: CanvasLayer = _host.get_node_or_null("UI") as CanvasLayer
	if ui:
		ui.add_child(dialog)
	else:
		_host.add_child(dialog)
	dialog.popup_centered()
