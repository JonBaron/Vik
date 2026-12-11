class_name WorldPointerController
extends RefCounted
## 3D raycast hover, tooltips, and clickable hint on langhus.


var _host: Node3D
var world_grid: WorldGrid

var _fp_cam: ShipFirstPersonCamera = null
var _tooltip_panel: PanelContainer = null
var _tooltip_label: Label = null

var langhus_marker: Node3D = null
var naust_marker: Node3D = null

var current_hover_tile: Vector2i = Vector2i(-1, -1)
var current_hover_clickable: Node = null
var _prev_hover_clickable: Node = null


func setup(
	p_host: Node3D,
	p_grid: WorldGrid,
	p_fp_cam: ShipFirstPersonCamera,
	p_tooltip_panel: PanelContainer,
	p_tooltip_label: Label
) -> void:
	_host = p_host
	world_grid = p_grid
	_fp_cam = p_fp_cam
	_tooltip_panel = p_tooltip_panel
	_tooltip_label = p_tooltip_label


func sync_markers(p_langhus: Node3D, p_naust: Node3D) -> void:
	langhus_marker = p_langhus
	naust_marker = p_naust


func update_clickable_hint_visibility(langhus_opened_once: bool, scene_tree: SceneTree) -> void:
	if langhus_marker and is_instance_valid(langhus_marker):
		var hint = langhus_marker.get_node_or_null(WorldClickableUtils.CLICKABLE_HINT_NAME)
		if hint:
			hint.visible = not langhus_opened_once
			if hint.visible:
				hint.modulate = _pulse_green_color()
	for ship in scene_tree.get_nodes_in_group("world_ships"):
		if not is_instance_valid(ship):
			continue
		var shint = ship.get_node_or_null(WorldClickableUtils.CLICKABLE_HINT_NAME)
		if shint:
			shint.visible = false


func update_hover() -> void:
	_host.fp_show_cursor_for_clickable = false
	var camera = _host.get_viewport().get_camera_3d()
	if not camera or not world_grid:
		return
	var fp_ship := _fp_cam != null and _fp_cam.camera.current
	var fp_ground: bool = _host.has_method("is_ground_first_person_active") and _host.is_ground_first_person_active()
	if fp_ship or fp_ground:
		if _modals_open():
			_clear_hover_tracking_for_first_person()
			return
		_update_hover_first_person(camera)
		return
	if _modals_open():
		_set_cursor_hand(false)
		current_hover_clickable = null
		if _tooltip_panel:
			_tooltip_panel.visible = false
		if _prev_hover_clickable:
			_apply_hover_effect(_prev_hover_clickable, false)
			_prev_hover_clickable = null
		current_hover_tile = Vector2i(-1, -1)
		return
	var mouse_pos = _host.get_viewport().get_mouse_position()
	var from = camera.project_ray_origin(mouse_pos)
	var to = from + camera.project_ray_normal(mouse_pos) * 2000
	var space_state = _host.get_world_3d().direct_space_state
	var query_clickable = PhysicsRayQueryParameters3D.create(from, to)
	query_clickable.collision_mask = WorldClickableUtils.COLLISION_LAYER_CLICKABLE
	var result_clickable = space_state.intersect_ray(query_clickable)
	if result_clickable and result_clickable.collider is StaticBody3D:
		var body = result_clickable.collider as StaticBody3D
		var hovered = body.get_parent()
		if not _host.can_inspect_world_node(hovered):
			_clear_hover_tracking_for_first_person()
			_set_cursor_hand(false)
			return
		var treat_as_clickable := false
		if hovered.is_in_group("world_ships"):
			treat_as_clickable = true
		elif hovered.has_meta("player_index") or (GameSession.has_human_player() and hovered == naust_marker):
			treat_as_clickable = true
		if treat_as_clickable:
			current_hover_clickable = hovered
			current_hover_tile = Vector2i(-1, -1)
			_set_cursor_hand(true)
		else:
			current_hover_clickable = null
			_set_cursor_hand(false)
		if _prev_hover_clickable != hovered:
			_apply_hover_effect(_prev_hover_clickable, false)
		_apply_hover_effect(hovered, treat_as_clickable)
		_prev_hover_clickable = hovered
		if _tooltip_panel and _tooltip_label:
			var tooltip_text := ""
			if hovered.is_in_group("world_ships"):
				tooltip_text = _get_ship_hover_text(hovered)
			elif naust_marker and hovered == naust_marker:
				tooltip_text = " ~ Naust ~\n\nKlikk for å bygge skip"
			else:
				tooltip_text = _get_langhus_hover_text(hovered)
			if not tooltip_text.is_empty():
				_tooltip_label.text = tooltip_text
				_tooltip_panel.reset_size()
				_position_tooltip_deferred.call_deferred(mouse_pos)
				_tooltip_panel.visible = true
			else:
				_tooltip_panel.visible = false
		return
	_set_cursor_hand(false)
	current_hover_clickable = null
	if _tooltip_panel:
		_tooltip_panel.visible = false
	if _prev_hover_clickable:
		_apply_hover_effect(_prev_hover_clickable, false)
		_prev_hover_clickable = null
	var query = PhysicsRayQueryParameters3D.create(from, to)
	query.collision_mask = 1
	var result = space_state.intersect_ray(query)
	if result:
		var hit_pos = result.position
		var tile_x = int(hit_pos.x / world_grid.TILE_SIZE)
		var tile_y = int(hit_pos.z / world_grid.TILE_SIZE)
		if tile_x >= 0 and tile_x < world_grid.grid_size and tile_y >= 0 and tile_y < world_grid.grid_size:
			current_hover_tile = Vector2i(tile_x, tile_y)
		else:
			current_hover_tile = Vector2i(-1, -1)
	else:
		current_hover_tile = Vector2i(-1, -1)


func _clear_hover_tracking_for_first_person() -> void:
	current_hover_clickable = null
	if _tooltip_panel:
		_tooltip_panel.visible = false
	if _prev_hover_clickable:
		_apply_hover_effect(_prev_hover_clickable, false)
		_prev_hover_clickable = null
	current_hover_tile = Vector2i(-1, -1)


## Ray from viewport center: what the player is looking at in ship/ground first person.
func _update_hover_first_person(camera: Camera3D) -> void:
	var vp := _host.get_viewport()
	var center := vp.get_visible_rect().size * 0.5
	var from := camera.project_ray_origin(center)
	var to := from + camera.project_ray_normal(center) * 2000.0
	var space_state := _host.get_world_3d().direct_space_state
	var query_clickable := PhysicsRayQueryParameters3D.create(from, to)
	query_clickable.collision_mask = WorldClickableUtils.COLLISION_LAYER_CLICKABLE
	var result_clickable := space_state.intersect_ray(query_clickable)
	if result_clickable and result_clickable.collider is StaticBody3D:
		var body := result_clickable.collider as StaticBody3D
		var hovered := body.get_parent()
		if not _host.can_inspect_world_node(hovered):
			_clear_hover_tracking_for_first_person()
			return
		var treat_as_clickable := hovered.is_in_group("world_ships") or hovered.has_meta("player_index") or (GameSession.has_human_player() and hovered == naust_marker)
		if treat_as_clickable:
			_host.fp_show_cursor_for_clickable = true
			current_hover_clickable = hovered
			current_hover_tile = Vector2i(-1, -1)
			if _prev_hover_clickable != hovered:
				_apply_hover_effect(_prev_hover_clickable, false)
			_apply_hover_effect(hovered, treat_as_clickable)
			_prev_hover_clickable = hovered
			if _tooltip_panel and _tooltip_label:
				var tooltip_text := ""
				if hovered.is_in_group("world_ships"):
					tooltip_text = _get_ship_hover_text(hovered)
				elif naust_marker and hovered == naust_marker:
					tooltip_text = " ~ Naust ~\n\nKlikk for å bygge skip"
				else:
					tooltip_text = _get_langhus_hover_text(hovered)
				if not tooltip_text.is_empty():
					_tooltip_label.text = tooltip_text
					_tooltip_panel.reset_size()
					_position_tooltip_deferred.call_deferred(center + Vector2(16, 20))
					_tooltip_panel.visible = true
				else:
					_tooltip_panel.visible = false
			return
	current_hover_clickable = null
	if _tooltip_panel:
		_tooltip_panel.visible = false
	if _prev_hover_clickable:
		_apply_hover_effect(_prev_hover_clickable, false)
		_prev_hover_clickable = null
	var query := PhysicsRayQueryParameters3D.create(from, to)
	query.collision_mask = 1
	var result := space_state.intersect_ray(query)
	if result:
		var hit_pos = result.position
		var tile_x = int(hit_pos.x / world_grid.TILE_SIZE)
		var tile_y = int(hit_pos.z / world_grid.TILE_SIZE)
		if tile_x >= 0 and tile_x < world_grid.grid_size and tile_y >= 0 and tile_y < world_grid.grid_size:
			current_hover_tile = Vector2i(tile_x, tile_y)
		else:
			current_hover_tile = Vector2i(-1, -1)
	else:
		current_hover_tile = Vector2i(-1, -1)


func handle_mouse_click(event: InputEvent) -> bool:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return false
	if _modals_open():
		return false
	if current_hover_clickable and is_instance_valid(current_hover_clickable) and _host.can_inspect_world_node(current_hover_clickable):
		if naust_marker and current_hover_clickable == naust_marker:
			if _host.has_method("open_naust"):
				_host.open_naust()
		elif current_hover_clickable.has_meta("player_index"):
			if _host.has_method("open_langhus"):
				_host.open_langhus(int(current_hover_clickable.get_meta("player_index")))
		elif current_hover_clickable.is_in_group("world_ships"):
			print("World: Clicking ship '%s' → entering first-person" % current_hover_clickable.name)
			if _host.has_method("enter_ship_first_person"):
				_host.enter_ship_first_person(current_hover_clickable as Node3D)
		_host.get_viewport().set_input_as_handled()
		return true
	if current_hover_tile != Vector2i(-1, -1):
		if _host.has_method("handle_world_tile_click"):
			_host.handle_world_tile_click(current_hover_tile)
	return false


func _modals_open() -> bool:
	var li = _host.get("langhus_instance")
	var ni = _host.get("naust_instance")
	var ei = _host.get("event_modal_instance")
	return (li and li.visible) or (ni and ni.visible) or (ei and ei.visible)


func _set_cursor_hand(hand: bool) -> void:
	if hand:
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
	else:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _position_tooltip_deferred(mouse_pos: Vector2) -> void:
	if not _tooltip_panel or not is_instance_valid(_tooltip_panel):
		return
	var vp_size = _host.get_viewport().get_visible_rect().size
	var tip_pos = mouse_pos + Vector2(16, 20)
	var tip_size = _tooltip_panel.size
	tip_pos.x = minf(tip_pos.x, vp_size.x - tip_size.x - 8)
	tip_pos.y = minf(tip_pos.y, vp_size.y - tip_size.y - 8)
	_tooltip_panel.position = tip_pos


## Untyped on purpose: the previously hovered ship or marker may have been freed
## (wreck, docking, marker rebuild), and a typed Node parameter errors on freed objects.
func _apply_hover_effect(node, enter: bool) -> void:
	if not is_instance_valid(node):
		return
	if node is Node3D:
		var n3d = node as Node3D
		if enter:
			n3d.scale = Vector3.ONE * WorldClickableUtils.HOVER_SCALE
		else:
			n3d.scale = Vector3.ONE


func _pulse_green_color() -> Color:
	var t = Time.get_ticks_msec() / 1000.0
	var s = (sin(t * 2.0) + 1.0) * 0.5
	var r = lerpf(0.25, 0.5, s)
	var g = lerpf(0.82, 1.0, s)
	var b = lerpf(0.28, 0.45, s)
	return Color(r, g, b)


func _get_ship_hover_text(ship: Node) -> String:
	var name_line: String = ship.name
	if not ship.has_meta("length"):
		return name_line
	var length: float = ship.get_meta("length")
	var beam: float = ship.get_meta("beam")
	var lasterom: int = ship.get_meta("lasterom")
	var oar_pairs: int = ship.get_meta("oar_pairs")
	var total_crew: int = ship.get_meta("total_crew")
	var mast_height_m: float = length * 0.48
	var type_name: String = ship.get_meta("ship_type") if ship.has_meta("ship_type") else ShipGenerator.get_ship_type_name(length)
	var lines: Array[String] = [
		" ~ %s ~ " % name_line,
		"",
		"Type:      %s" % type_name,
		"Lengde:    %.1f m   Bredde: %.1f m" % [length, beam],
		"Lasterom:  %d      Årepar: %d" % [lasterom, oar_pairs],
		"Mannskap:  %d      Mast:   %.1f m" % [total_crew, mast_height_m],
	]
	var unit := WorldShipPresenter.get_unit_for_node(ship)
	if unit:
		var cargo: Dictionary = unit.cargo
		var home_idx: int = unit.home_player_index
		var home_name: String = GameState.get_ai_player_name(home_idx) if home_idx >= 0 else "?"
		lines.append("")
		lines.append("Høvding:   '%s'" % home_name)
		if not unit.is_outside:
			lines.append("Mannskap:  %d / %d" % [unit.crew_ids.size(), FamilyCrew.required_count(unit.rom)])
		lines.append("Alder:     %d år" % int(unit.age_years(GameState.tick_count)))
		if not cargo.is_empty():
			var cargo_parts: Array[String] = []
			for rid in cargo:
				cargo_parts.append("%d %s" % [cargo[rid], rid])
			lines.append("Last:      %s" % ", ".join(cargo_parts))
		else:
			lines.append("Last:      (tom)")
		if unit.returning:
			lines.append("Status:    → returnerer hjem")
		elif unit.has_event():
			lines.append("Status:    ⚓ venter på hendelse")
	return "\n".join(lines)


func _get_langhus_hover_text(node: Node) -> String:
	var player_idx: int = node.get_meta("player_index", -1)
	if player_idx < 0 and node.name.begins_with("LanghusMarkerAI_"):
		var suffix: String = node.name.trim_prefix("LanghusMarkerAI_")
		if suffix.is_valid_int():
			player_idx = int(suffix)
	if player_idx < 0 and node is Node3D and world_grid:
		var node_xz := Vector2((node as Node3D).global_position.x, (node as Node3D).global_position.z)
		var best_dist := 999.0
		for i in GameSession.players.size():
			var spos: Vector2i = world_grid.get_settlement_tile(i)
			if spos.x < 0:
				continue
			var tile_size: float = world_grid.TILE_SIZE
			var sxz := Vector2((spos.x + 0.5) * tile_size, (spos.y + 0.5) * tile_size)
			var d := node_xz.distance_to(sxz)
			if d < best_dist:
				best_dist = d
				player_idx = i
	var player_name: String
	var player_id: String = ""
	if player_idx >= 0 and player_idx < GameSession.players.size():
		var p = GameSession.players[player_idx]
		player_id = p.id if p else ""
		player_name = p.display_name if p else player_id
	else:
		player_name = "Ukjent"
	var lines: Array[String] = [
		" ~ Langhus ~",
		"",
		"Høvding:   '%s'" % player_name,
	]
	if not player_id.is_empty():
		var pop: int = GameState.get_player_langhus_population(player_id)
		lines.append("Befolkning: %d" % pop)
		var player_data = GameState.get_player(player_id)
		var slots: Dictionary = player_data.active_langhus_slots if player_data else {}
		var slot_names: Array[String] = []
		for sid in slots:
			if slots[sid]:
				slot_names.append(sid.trim_prefix("Slot"))
		lines.append("Aktive slots: %s" % (", ".join(slot_names) if not slot_names.is_empty() else "ingen"))
		var res: Dictionary = player_data.resources if player_data else {}
		var res_parts: Array[String] = []
		for rid in res:
			if res[rid] > 0:
				res_parts.append("%d %s" % [res[rid], rid])
		if not res_parts.is_empty():
			lines.append("")
			lines.append("Lager:")
			for part in res_parts:
				lines.append("  %s" % part)
	return "\n".join(lines)
