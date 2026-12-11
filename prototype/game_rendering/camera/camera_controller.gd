class_name CameraController
extends Node3D
## Orbital camera for the main world and dev test scenes (consistent WASD / QERF / ZX / wheel / MMB–RMB).
## Ship boarding first-person stays in ship_first_person_camera.gd (ShipFirstPersonCamera), not here.

@export var distance: float = 400.0
@export var min_distance: float = 30.0
@export var max_distance: float = 1500.0
@export var rotation_speed: float = 0.3
@export var pan_speed: float = 150.0
@export var zoom_speed: float = 40.0
@export var pitch: float = 50.0  # Degrees from horizontal
@export var yaw: float = 45.0   # Rotation around Y axis

var camera: Camera3D
var focus_point: Vector3 = Vector3.ZERO
var _map_size: float = 2048.0  # Updated by set_map_size() when world is ready
var _pan_min_x: float = 0.0
var _pan_max_x: float = 2048.0
var _pan_min_z: float = 0.0
var _pan_max_z: float = 2048.0

## Follow / fly-to: the focus glides to a target, rising in an arc on long hops, then tracks it.
const FOLLOW_DISTANCE: float = 220.0
const FOLLOW_PITCH: float = 55.0
const FLY_SPEED: float = 700.0          # m/s along the ground; sets hop duration
const FLY_MIN_TIME: float = 0.8
const FLY_MAX_TIME: float = 3.0
var _follow_target: Node3D = null
var _fly_from: Vector3 = Vector3.ZERO
var _fly_to: Vector3 = Vector3.ZERO
var _fly_time: float = 0.0
var _fly_elapsed: float = -1.0          # < 0: not flying
var _fly_from_distance: float = 0.0
var _fly_to_distance: float = 0.0
var _fly_from_pitch: float = 0.0
var _fly_to_pitch: float = 0.0
var _fly_lift: float = 0.0              # extra distance at the top of the arc

## Mouse wheel: each notch moves a share of the current distance, so it feels the same close up
## and over the whole map; the camera then eases towards the target instead of jumping.
const WHEEL_ZOOM_STEP: float = 0.12     # share of the distance per notch
const ZOOM_SMOOTHING: float = 12.0      # 1/s; ~95 % of the way in 0.25 s
const ZOOM_MAX_RATE: float = 1.4        # max change of ln(distance) per second (~4x/s), caps fast scrolling
var _zoom_target: float = -1.0          # < 0: no wheel zoom in progress


func _ready() -> void:
	# Create camera as child
	camera = Camera3D.new()
	camera.name = "MainCamera"
	camera.far = 2500.0  # See the whole 1km map
	camera.near = 1.0
	camera.fov = 60.0
	add_child(camera)
	camera.make_current()
	
	# AudioListener3D so AudioStreamPlayer3D nodes produce audible 3D sound
	var listener = AudioListener3D.new()
	listener.name = "AudioListener"
	camera.add_child(listener)
	listener.make_current()
	
	_pan_min_x = 0.0
	_pan_max_x = _map_size
	_pan_min_z = 0.0
	_pan_max_z = _map_size
	focus_point = Vector3(_map_size * 0.5, 0, _map_size * 0.5)
	
	_update_camera_position()
	
	print("CameraController: Camera ready at focus point %s" % focus_point)


func _process(delta: float) -> void:
	if not camera or not camera.current:
		return
	_handle_input(delta)
	_update_wheel_zoom(delta)
	_update_follow(delta)
	_update_camera_position()


func _handle_input(delta: float) -> void:
	var move = Vector3.ZERO
	
	# WASD for panning
	if Input.is_action_pressed("camera_up"):
		move.z -= 1
	if Input.is_action_pressed("camera_down"):
		move.z += 1
	if Input.is_action_pressed("camera_left"):
		move.x -= 1
	if Input.is_action_pressed("camera_right"):
		move.x += 1
	
	# Also support arrow keys
	if Input.is_key_pressed(KEY_UP):
		move.z -= 1
	if Input.is_key_pressed(KEY_DOWN):
		move.z += 1
	if Input.is_key_pressed(KEY_LEFT):
		move.x -= 1
	if Input.is_key_pressed(KEY_RIGHT):
		move.x += 1
	
	if move != Vector3.ZERO:
		stop_follow()
		move = move.normalized()
		var rotated = move.rotated(Vector3.UP, deg_to_rad(yaw))
		focus_point += rotated * pan_speed * delta
		
		focus_point.x = clamp(focus_point.x, _pan_min_x, _pan_max_x)
		focus_point.z = clamp(focus_point.z, _pan_min_z, _pan_max_z)
	
	# Q/E: rotate camera yaw
	if Input.is_key_pressed(KEY_Q):
		yaw += rotation_speed * 60.0 * delta
	if Input.is_key_pressed(KEY_E):
		yaw -= rotation_speed * 60.0 * delta
	
	# R/F: zoom in/out
	if Input.is_key_pressed(KEY_R):
		_zoom_target = -1.0
		distance = max(min_distance, distance - zoom_speed * 3.0 * delta)
	if Input.is_key_pressed(KEY_F):
		_zoom_target = -1.0
		distance = min(max_distance, distance + zoom_speed * 3.0 * delta)
	
	# Z/X: pitch camera up/down
	if Input.is_key_pressed(KEY_Z):
		pitch = clamp(pitch - rotation_speed * 60.0 * delta, 15.0, 85.0)
	if Input.is_key_pressed(KEY_X):
		pitch = clamp(pitch + rotation_speed * 60.0 * delta, 15.0, 85.0)


func _input(event: InputEvent) -> void:
	if not camera or not camera.current:
		return
	# Mouse wheel for zoom (each notch also sends a release event, which must not count)
	if event is InputEventMouseButton and event.pressed:
		var button := event as InputEventMouseButton
		var notches: float = button.factor if button.factor > 0.0 else 1.0
		if button.button_index == MOUSE_BUTTON_WHEEL_UP:
			_wheel_zoom(-notches)
		elif button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_wheel_zoom(notches)
	
	# Middle mouse drag for rotation
	if event is InputEventMouseMotion:
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
			yaw -= event.relative.x * rotation_speed
			pitch = clamp(pitch + event.relative.y * rotation_speed, 15.0, 85.0)
		# Also allow right mouse button for rotation
		elif Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			yaw -= event.relative.x * rotation_speed
			pitch = clamp(pitch + event.relative.y * rotation_speed, 15.0, 85.0)


func _wheel_zoom(notches: float) -> void:
	if _fly_elapsed >= 0.0:
		_fly_to_distance = wheel_zoom_target(_fly_to_distance, notches, min_distance, max_distance)
		return
	var from: float = _zoom_target if _zoom_target >= 0.0 else distance
	_zoom_target = wheel_zoom_target(from, notches, min_distance, max_distance)


func _update_wheel_zoom(delta: float) -> void:
	if _zoom_target < 0.0:
		return
	distance = smooth_zoom(distance, _zoom_target, delta)
	if absf(distance - _zoom_target) < 0.01:
		distance = _zoom_target
		_zoom_target = -1.0


## Target distance after `notches` wheel notches (negative = in), clamped to [min_d, max_d].
static func wheel_zoom_target(from: float, notches: float, min_d: float, max_d: float) -> float:
	return clampf(from * pow(1.0 + WHEEL_ZOOM_STEP, notches), min_d, max_d)


## Frame-rate independent ease from `current` towards `target` in log space (equal feel near and
## far), with the speed capped so many quick notches glide instead of jumping.
static func smooth_zoom(current: float, target: float, delta: float) -> float:
	if current <= 0.0 or target <= 0.0:
		return target
	var step: float = (log(target) - log(current)) * (1.0 - exp(-ZOOM_SMOOTHING * delta))
	step = clampf(step, -ZOOM_MAX_RATE * delta, ZOOM_MAX_RATE * delta)
	return current * exp(step)


func _update_camera_position() -> void:
	if not camera:
		return
	
	# Calculate camera position based on focus point, distance, pitch and yaw
	var pitch_rad = deg_to_rad(pitch)
	var yaw_rad = deg_to_rad(yaw)
	
	var offset = Vector3(
		sin(yaw_rad) * cos(pitch_rad),
		sin(pitch_rad),
		cos(yaw_rad) * cos(pitch_rad)
	) * (distance + _fly_lift)
	
	camera.global_position = focus_point + offset
	camera.look_at(focus_point)


func focus_on(world_pos: Vector3) -> void:
	stop_follow()
	focus_point = world_pos


## Fly to a point and stay there (no tracking).
func fly_to(world_pos: Vector3) -> void:
	_follow_target = null
	_start_flight(world_pos, distance, pitch)


## Fly to a node and keep tracking it from above until stopped (pan keys, stop_follow()).
func follow(target: Node3D) -> void:
	if target == null or not is_instance_valid(target):
		return
	_follow_target = target
	_start_flight(target.global_position, FOLLOW_DISTANCE, FOLLOW_PITCH)


func stop_follow() -> void:
	_follow_target = null
	if _fly_elapsed >= 0.0:
		_fly_elapsed = -1.0
		distance += _fly_lift
		_fly_lift = 0.0


func get_follow_target() -> Node3D:
	if _follow_target and is_instance_valid(_follow_target):
		return _follow_target
	return null


func _start_flight(to: Vector3, to_distance: float, to_pitch: float) -> void:
	_zoom_target = -1.0
	_fly_from = focus_point
	_fly_to = to
	_fly_from_distance = distance
	_fly_to_distance = to_distance
	_fly_from_pitch = pitch
	_fly_to_pitch = to_pitch
	var hop := Vector2(to.x - focus_point.x, to.z - focus_point.z).length()
	_fly_time = clampf(hop / FLY_SPEED, FLY_MIN_TIME, FLY_MAX_TIME)
	_fly_elapsed = 0.0
	_fly_lift = 0.0


func _update_follow(delta: float) -> void:
	var target := get_follow_target()
	if _follow_target != null and target == null:
		stop_follow()
	if _fly_elapsed >= 0.0:
		if target:
			_fly_to = target.global_position
		_fly_elapsed += delta
		var t := clampf(_fly_elapsed / _fly_time, 0.0, 1.0)
		var e := t * t * (3.0 - 2.0 * t)
		focus_point = _fly_from.lerp(_fly_to, e)
		distance = lerpf(_fly_from_distance, _fly_to_distance, e)
		pitch = lerpf(_fly_from_pitch, _fly_to_pitch, e)
		var hop := Vector2(_fly_to.x - _fly_from.x, _fly_to.z - _fly_from.z).length()
		_fly_lift = sin(t * PI) * minf(hop * 0.45, max_distance)
		if t >= 1.0:
			_fly_elapsed = -1.0
			_fly_lift = 0.0
	elif target:
		focus_point = focus_point.lerp(target.global_position, clampf(delta * 6.0, 0.0, 1.0))

func set_map_size(size: float) -> void:
	_map_size = size
	_pan_min_x = 0.0
	_pan_max_x = size
	_pan_min_z = 0.0
	_pan_max_z = size
	focus_point = Vector3(_map_size * 0.5, 0, _map_size * 0.5)
	_update_camera_position()


## Clamp pan to arbitrary XZ bounds (e.g. origin-centered dev scenes). Does not move focus.
func set_pan_bounds(min_x: float, max_x: float, min_z: float, max_z: float) -> void:
	_pan_min_x = min_x
	_pan_max_x = max_x
	_pan_min_z = min_z
	_pan_max_z = max_z
	focus_point.x = clampf(focus_point.x, _pan_min_x, _pan_max_x)
	focus_point.z = clampf(focus_point.z, _pan_min_z, _pan_max_z)
	_update_camera_position()
