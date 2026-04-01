class_name ShipWorldMovement
extends RefCounted
## Tween-based ship travel on the world map (turn then move on XZ; Y from ShipMotion).


const SHIP_TURN_DURATION := 2.0
const SHIP_MOVE_DURATION := 5.0
## Full `animate_ship_movement` (sving + seil + forflytning). Auto-tick bruker samme varighet.
const SHIP_MOVE_CYCLE_DURATION_SEC: float = SHIP_TURN_DURATION + SHIP_MOVE_DURATION

var _tween_owner: Node = null
var _ship_movement_tweens: Dictionary = {}


func setup(tween_owner: Node) -> void:
	_tween_owner = tween_owner


func kill_tween_for_ship(ship: Node) -> void:
	if ship in _ship_movement_tweens:
		var t = _ship_movement_tweens[ship]
		if t and is_instance_valid(t):
			t.kill()
		_ship_movement_tweens.erase(ship)


func animate_ship_movement(ship: Node3D, from_pos: Vector3, to_pos: Vector3) -> void:
	if not ship or not is_instance_valid(ship) or _tween_owner == null:
		return
	var direction = (to_pos - from_pos)
	if direction.length() < 0.01:
		return
	kill_tween_for_ship(ship)
	direction = direction.normalized()
	var target_rotation_y = atan2(-direction.z, direction.x)
	ship.position = from_pos
	var current_rotation = ship.rotation.y
	var rotation_diff = fmod(target_rotation_y - current_rotation + PI, TAU) - PI
	var final_rotation_y = current_rotation + rotation_diff
	var tween = _tween_owner.create_tween()
	_ship_movement_tweens[ship] = tween
	tween.tween_property(ship, "rotation:y", final_rotation_y, SHIP_TURN_DURATION)
	tween.tween_callback(_snap_heading.bind(ship, target_rotation_y))
	tween.tween_callback(_apply_sail.bind(ship, target_rotation_y))
	tween.tween_callback(_wake_stub.bind(ship))
	tween.tween_method(_set_ship_position_xz.bind(ship), from_pos, to_pos, SHIP_MOVE_DURATION)
	tween.finished.connect(_on_ship_movement_finished.bind(ship))


## Use after animate_turn_to_heading as the finished callback to clear tween bookkeeping.
func finished_callback_for_ship(ship: Node3D) -> Callable:
	return _on_ship_movement_finished.bind(ship)


func animate_turn_to_heading(ship: Node3D, target_rotation_y: float, on_finished: Callable) -> void:
	if not ship or not is_instance_valid(ship) or _tween_owner == null:
		return
	kill_tween_for_ship(ship)
	var current_rotation := ship.rotation.y
	var rotation_diff := fmod(target_rotation_y - current_rotation + PI, TAU) - PI
	var tween := _tween_owner.create_tween()
	_ship_movement_tweens[ship] = tween
	tween.tween_property(ship, "rotation:y", current_rotation + rotation_diff, SHIP_TURN_DURATION)
	tween.tween_callback(_snap_heading.bind(ship, target_rotation_y))
	tween.finished.connect(on_finished)


func _snap_heading(ship: Node3D, heading_y: float) -> void:
	if is_instance_valid(ship):
		ship.rotation.y = heading_y


func _apply_sail(ship: Node3D, heading_y: float) -> void:
	if is_instance_valid(ship):
		ShipSailingController.update_sailing_state(ship, heading_y)


func _wake_stub(_ship: Node3D) -> void:
	pass


func _on_ship_movement_finished(ship: Node3D) -> void:
	if ship in _ship_movement_tweens:
		_ship_movement_tweens.erase(ship)


func _set_ship_position_xz(lerped_pos: Vector3, ship_node: Node3D) -> void:
	if is_instance_valid(ship_node):
		ship_node.position.x = lerped_pos.x
		ship_node.position.z = lerped_pos.z


func clear_all_tweens_under_world(world_root: Node3D) -> void:
	for child in world_root.get_children():
		if child.is_in_group("world_ships"):
			kill_tween_for_ship(child)
