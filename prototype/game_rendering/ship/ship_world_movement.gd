class_name ShipWorldMovement
extends RefCounted
## Tween-based ship travel on the world map (turn then move on XZ; Y from ShipMotion).


const SHIP_TURN_DURATION := 2.0
const SHIP_MOVE_DURATION := 5.0
## Full `animate_ship_movement` (sving + seil + forflytning). Auto-tick bruker samme varighet.
const SHIP_MOVE_CYCLE_DURATION_SEC: float = SHIP_TURN_DURATION + SHIP_MOVE_DURATION
## Hauling a ship up the beach or pushing it off: speed in m/s, clamped to these durations.
const BEACH_SPEED: float = 10.0
const BEACH_MIN_DURATION := 2.0
const BEACH_MAX_DURATION := 4.5
## Swinging onto the next leg of a route with corners, while already sailing.
const LEG_TURN_DURATION := 0.8

## A beached ship is about to push off (its stowed parts are coming back).
signal launching(ship: Node3D)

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


## `via`: corners between from_pos and to_pos; the ship sails each leg in turn within one move.
func animate_ship_movement(ship: Node3D, from_pos: Vector3, to_pos: Vector3, via: Array[Vector3] = []) -> void:
	if not ship or not is_instance_valid(ship) or _tween_owner == null:
		return
	var points: Array[Vector3] = [from_pos]
	points.append_array(via)
	points.append(to_pos)
	var direction = (points[1] - from_pos)
	if (to_pos - from_pos).length() < 0.01 or direction.length() < 0.01:
		return
	kill_tween_for_ship(ship)
	direction = direction.normalized()
	var target_rotation_y = atan2(-direction.z, direction.x)
	var current_rotation = ship.rotation.y
	var rotation_diff = angle_difference(current_rotation, target_rotation_y)
	var final_rotation_y = current_rotation + rotation_diff
	var tween = _tween_owner.create_tween()
	_ship_movement_tweens[ship] = tween
	var move_duration := SHIP_MOVE_DURATION
	if ShipBeaching.is_beached(ship):
		# Push off the beach stern first while swinging onto the new course, then sail
		var launch := _beach_duration(ship.position, from_pos)
		move_duration = maxf(SHIP_MOVE_CYCLE_DURATION_SEC - launch, SHIP_MOVE_DURATION * 0.6)
		ship.remove_meta(ShipBeaching.BEACHED_META)
		ship.remove_meta(ShipBeaching.BEACH_POS_META)
		launching.emit(ship)
		ShipBeaching.set_stowed(ship, false)
		ShipSailingController.set_idle(ship)
		tween.set_parallel(true)
		tween.tween_property(ship, "position", from_pos, launch).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(ship, "rotation", Vector3(0.0, final_rotation_y, 0.0), launch)
		tween.set_parallel(false)
		tween.tween_callback(_set_grounded.bind(ship, false))
	else:
		ship.position = from_pos
		tween.tween_property(ship, "rotation:y", final_rotation_y, SHIP_TURN_DURATION)
	tween.tween_callback(_snap_heading.bind(ship, target_rotation_y))
	tween.tween_callback(_apply_sail.bind(ship, target_rotation_y))
	tween.tween_callback(_wake_stub.bind(ship))
	var total := 0.0
	for i in range(1, points.size()):
		total += points[i].distance_to(points[i - 1])
	var heading: float = final_rotation_y
	for i in range(1, points.size()):
		var leg: Vector3 = points[i] - points[i - 1]
		var leg_duration := move_duration * leg.length() / maxf(total, 0.01)
		tween.tween_method(_set_ship_position_xz.bind(ship), points[i - 1], points[i], leg_duration)
		if i > 1 and leg.length() > 0.01:
			var leg_heading := atan2(-leg.z, leg.x)
			heading += angle_difference(heading, leg_heading)
			tween.parallel().tween_property(ship, "rotation:y", heading, minf(LEG_TURN_DURATION, leg_duration))
			tween.parallel().tween_callback(_apply_sail.bind(ship, leg_heading))
	tween.finished.connect(_on_ship_movement_finished.bind(ship))


## Use after animate_turn_to_heading as the finished callback to clear tween bookkeeping.
func finished_callback_for_ship(ship: Node3D) -> Callable:
	return _on_ship_movement_finished.bind(ship)


func animate_turn_to_heading(ship: Node3D, target_rotation_y: float, on_finished: Callable) -> void:
	if not ship or not is_instance_valid(ship) or _tween_owner == null:
		return
	kill_tween_for_ship(ship)
	var current_rotation := ship.rotation.y
	var rotation_diff := angle_difference(current_rotation, target_rotation_y)
	var tween := _tween_owner.create_tween()
	_ship_movement_tweens[ship] = tween
	tween.tween_property(ship, "rotation:y", current_rotation + rotation_diff, SHIP_TURN_DURATION)
	tween.tween_callback(_snap_heading.bind(ship, target_rotation_y))
	tween.finished.connect(on_finished)


## Haul the ship up onto the beach pose from ShipBeaching.find_spot; it rests there until it next moves.
func animate_beach(ship: Node3D, pose: Dictionary, on_finished: Callable = Callable()) -> void:
	if not ship or not is_instance_valid(ship) or _tween_owner == null:
		return
	kill_tween_for_ship(ship)
	_set_grounded(ship, true)
	ShipSailingController.set_idle(ship)
	ship.set_meta(ShipBeaching.BEACHED_META, true)
	ship.set_meta(ShipBeaching.BEACH_POS_META, pose.position)
	var target_pos: Vector3 = pose.position
	var target_rot: Vector3 = pose.rotation
	target_rot.y = ship.rotation.y + angle_difference(ship.rotation.y, target_rot.y)
	var duration := _beach_duration(ship.position, target_pos)
	var tween := _tween_owner.create_tween()
	_ship_movement_tweens[ship] = tween
	tween.set_parallel(true)
	tween.tween_property(ship, "rotation:y", target_rot.y, duration * 0.45).set_trans(Tween.TRANS_SINE)
	tween.tween_property(ship, "position:x", target_pos.x, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(ship, "position:z", target_pos.z, duration).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# Rise onto the ground and settle into its slope over the last part of the haul
	tween.tween_property(ship, "position:y", target_pos.y, duration * 0.4).set_delay(duration * 0.6)
	tween.tween_property(ship, "rotation:x", target_rot.x, duration * 0.4).set_delay(duration * 0.6)
	tween.tween_property(ship, "rotation:z", target_rot.z, duration * 0.4).set_delay(duration * 0.6)
	tween.set_parallel(false)
	tween.tween_callback(ShipBeaching.set_stowed.bind(ship, true))
	tween.finished.connect(_on_ship_movement_finished.bind(ship))
	if on_finished.is_valid():
		tween.finished.connect(on_finished)


## Run `callable` once the ship's current tween (if any) has finished; at once if it is idle.
func run_after_current(ship: Node3D, callable: Callable) -> void:
	var t = _ship_movement_tweens.get(ship)
	if t and is_instance_valid(t) and t.is_running():
		t.finished.connect(callable, CONNECT_DEFERRED | CONNECT_ONE_SHOT)
	else:
		callable.call()


func _beach_duration(a: Vector3, b: Vector3) -> float:
	return clampf(Vector2(a.x - b.x, a.z - b.z).length() / BEACH_SPEED, BEACH_MIN_DURATION, BEACH_MAX_DURATION)


func _set_grounded(ship: Node3D, grounded: bool) -> void:
	if is_instance_valid(ship) and ship.has_method("set_grounded"):
		ship.set_grounded(grounded)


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
