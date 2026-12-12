class_name WorldFarmSignController
extends RefCounted
## Name signs above farms the perspective can see. Talks to the world through _host, so world.gd only forwards.

var _host: Node3D


func _init(host: Node3D) -> void:
	_host = host


func _toggle_farm_signs() -> void:
	_host._farm_signs_on = not _host._farm_signs_on
	_refresh_farm_signs()

## Name and a few figures above farms the current perspective can already see.
func _refresh_farm_signs() -> void:
	if _host._farm_signs and is_instance_valid(_host._farm_signs):
		var old: Node3D = _host._farm_signs
		_host._farm_signs = null
		if old.get_parent() == _host:
			_host.remove_child(old)
		old.queue_free()
	if not _host._farm_signs_on or _host.world_grid == null:
		return
	_host._farm_signs = Node3D.new()
	_host._farm_signs.name = "FarmSigns"
	_host.add_child(_host._farm_signs)
	for child in _host.get_children():
		if not (child is Node3D) or not child.has_meta("player_index") or not child.visible:
			continue
		var idx := int(child.get_meta("player_index"))
		var tile: Vector2i = _host.world_grid.get_settlement_tile(idx)
		if _host._exploration_view.knowledge() != null and _host._exploration_view.tile_state(tile) != 2:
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
		_host._farm_signs.add_child(label)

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
	for child in _host.get_children():
		if child is Node3D and String(child.name).begins_with("LanghusMarker") and child.has_meta("player_index") \
				and GameState.get_player_id_at_index(int(child.get_meta("player_index"))) == _host._exploration_view.player_id:
			return child
	return _host.langhus_marker if _host.langhus_marker and is_instance_valid(_host.langhus_marker) else null
