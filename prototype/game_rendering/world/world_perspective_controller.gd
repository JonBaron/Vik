class_name WorldPerspectiveController
extends RefCounted
## Whose knowledge the world is showing. Talks to the world through _host, so world.gd only forwards.

var _host: Node3D


func _init(host: Node3D) -> void:
	_host = host


func _setup_exploration_view() -> void:
	if not is_instance_valid(_host._exploration_fog):
		_host._exploration_fog = WorldExplorationFog.new()
		_host.add_child(_host._exploration_fog)
		_host._exploration_fog.setup(_host.world_grid, _host._exploration_view)
	var minimap = _host.get_node_or_null("UI/Minimap")
	if minimap:
		minimap.perspective = _host._exploration_view
	if not is_instance_valid(_host._perspective_picker):
		_host._perspective_picker = OptionButton.new()
		_host._perspective_picker.position = Vector2(10, 254)
		_host._perspective_picker.size = Vector2(240, 32)
		_host._perspective_picker.focus_mode = Control.FOCUS_NONE
		_host.get_node("UI").add_child(_host._perspective_picker)
		_host._perspective_picker.item_selected.connect(_on_perspective_selected)
	_host._perspective_picker.clear()
	_host._perspective_picker.add_item("Observer – hele verden")
	_host._perspective_picker.set_item_metadata(0, "")
	for i in GameSession.players.size():
		var pid := GameState.get_player_id_at_index(i)
		_host._perspective_picker.add_item(GameState.get_player_display_name(pid))
		_host._perspective_picker.set_item_metadata(i + 1, pid)
	_host._perspective_picker.visible = not GameSession.has_human_player()
	_reset_exploration_view()

func _reset_exploration_view() -> void:
	_host._exploration_view.player_id = ExplorationPerspective.start_player_id(GameSession.has_human_player(),
		GameState.get_current_human_player_id(), GameState.get_player_id_at_index(0))
	_refresh_exploration_view()

func _refresh_exploration_view() -> void:
	if not is_instance_valid(_host._exploration_fog):
		return
	_host._exploration_fog.refresh()
	if is_instance_valid(_host._perspective_picker):
		for i in _host._perspective_picker.item_count:
			if str(_host._perspective_picker.get_item_metadata(i)) == _host._exploration_view.player_id:
				_host._perspective_picker.select(i)
				break
	var minimap = _host.get_node_or_null("UI/Minimap")
	if minimap:
		minimap.queue_redraw()
	for ship in _host.get_tree().get_nodes_in_group("world_ships"):
		var unit := WorldShipPresenter.get_unit_for_node(ship)
		ship.visible = _host._exploration_view.ship_visible(unit)
	for child in _host.get_children():
		if child is Node3D and child.has_meta("exploration_settlement_index"):
			var idx: int = child.get_meta("exploration_settlement_index")
			child.visible = _host._exploration_view.tile_state(_host.world_grid.get_settlement_tile(idx)) == 2
	if _host._event_notices:
		_host._event_notices.mark_dirty()
	if _host._hud:
		_host._hud.update_resources_info()
	if _host._farm_signs_on:
		_host._refresh_farm_signs()

func _select_ship_perspective(ship: Node3D) -> void:
	if not GameSession.has_human_player():
		_host._exploration_view.select_ship(WorldShipPresenter.get_unit_for_node(ship))
		_refresh_exploration_view()

func _on_perspective_selected(index: int) -> void:
	if GameSession.has_human_player():
		return
	_host._switch_to_overview_camera()
	if _host._camera_controller():
		_host._camera_controller().stop_follow()
	_host._exploration_view.player_id = str(_host._perspective_picker.get_item_metadata(index))
	_refresh_exploration_view()
	var viewed: int = _host._viewed_player_index()
	var farm: Node3D = _host._farm_marker(viewed)
	if _host._camera_controller():
		if farm:
			_host._camera_controller().fly_to(farm.global_position)
		else:
			_host._camera_controller().fly_to(_host._player_focus_position(viewed))

func can_inspect_world_node(node: Node) -> bool:
	if node is Node3D and not node.is_visible_in_tree():
		return false
	if _host._exploration_view.knowledge() == null:
		return true
	if node.has_meta("player_index"):
		if not GameSession.has_human_player():
			return true
		return GameState.get_player_id_at_index(int(node.get_meta("player_index"))) == _host._exploration_view.player_id
	if node.is_in_group("world_ships"):
		var unit := WorldShipPresenter.get_unit_for_node(node)
		return unit != null and not unit.is_outside and GameState.get_player_id_at_index(unit.home_player_index) == _host._exploration_view.player_id
	return node == _host.naust_marker and GameSession.has_human_player()
