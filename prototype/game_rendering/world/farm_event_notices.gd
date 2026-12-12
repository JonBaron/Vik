class_name FarmEventNotices
extends Node3D
## Short labels over a farm for something that already happened (hunger, wreck).
## They follow the knowledge perspective and the camera, and they stay put while the game is paused.
## The observer log is unchanged. Nothing here advances a turn or opens a modal.

const SHOW_TICKS := 2
const MAX_DISTANCE := 480.0

var _items: Array[Dictionary] = []
var _dirty := true
var _cam_at := Vector3(INF, INF, INF)


func post(player_index: int, text: String) -> void:
	if player_index < 0 or text.is_empty():
		return
	_items.append({
		"player_index": player_index,
		"text": text,
		"until_tick": GameState.tick_count + SHOW_TICKS,
	})
	_dirty = true


## Drop notices whose time is over. Called when a turn actually advances.
func expire(tick: int) -> void:
	var kept: Array[Dictionary] = []
	for item in _items:
		if int(item.get("until_tick", 0)) > tick:
			kept.append(item)
	if kept.size() != _items.size():
		_items = kept
		_dirty = true


func to_array() -> Array:
	return _items.duplicate(true)


func restore(data: Array) -> void:
	_items.clear()
	for item in data:
		if item is Dictionary and int(item.get("player_index", -1)) >= 0 and str(item.get("text", "")) != "":
			_items.append({
				"player_index": int(item.player_index),
				"text": str(item.text),
				"until_tick": int(item.get("until_tick", 0)),
			})
	_dirty = true


func mark_dirty() -> void:
	_dirty = true


## Rebuild labels. While paused, the set on screen stays as it was.
func follow(host: Node3D, paused: bool) -> void:
	if paused:
		return
	var cam := host.get_viewport().get_camera_3d()
	var at := cam.global_position if cam else Vector3.ZERO
	if not _dirty and at.distance_to(_cam_at) < 20.0:
		return
	_cam_at = at
	_dirty = false
	_rebuild(host, cam)


func _rebuild(host: Node3D, cam: Camera3D) -> void:
	for child in get_children():
		remove_child(child)
		child.free()
	var stacked := {}
	for item in _items:
		if int(item.get("until_tick", 0)) <= GameState.tick_count:
			continue
		var index := int(item.player_index)
		var marker := _marker(host, index)
		if not _visible_farm(host, marker, index, cam):
			continue
		var stack := int(stacked.get(index, 0))
		stacked[index] = stack + 1
		var label := Label3D.new()
		label.name = "FarmEvent_%d_%d" % [index, stack]
		label.text = str(item.text)
		label.position = marker.position + Vector3(0.0, 18.0 + stack * 2.5, 0.0)
		label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		label.fixed_size = true
		label.font_size = 32
		label.pixel_size = 0.001
		label.outline_size = 10
		label.modulate = Color(1.0, 0.86, 0.55)
		label.outline_modulate = Color(0.15, 0.05, 0.02)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.no_depth_test = true
		label.render_priority = 100
		label.outline_render_priority = 99
		label.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(label)


func _visible_farm(host: Node3D, marker: Node3D, index: int, cam: Camera3D) -> bool:
	if marker == null or not marker.visible:
		return false
	var view = host.get("_exploration_view")
	var grid = host.get("world_grid")
	if view != null and view.knowledge() != null and grid != null:
		if view.tile_state(grid.get_settlement_tile(index)) != 2:
			return false
	if cam == null:
		return true
	return cam.global_position.distance_to(marker.global_position) <= MAX_DISTANCE


func _marker(host: Node3D, player_index: int) -> Node3D:
	for child in host.get_children():
		if child is Node3D and child.has_meta("player_index") and int(child.get_meta("player_index")) == player_index:
			return child
	return null
