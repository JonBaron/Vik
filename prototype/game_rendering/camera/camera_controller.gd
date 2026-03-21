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
		distance = max(min_distance, distance - zoom_speed * 3.0 * delta)
	if Input.is_key_pressed(KEY_F):
		distance = min(max_distance, distance + zoom_speed * 3.0 * delta)
	
	# Z/X: pitch camera up/down
	if Input.is_key_pressed(KEY_Z):
		pitch = clamp(pitch - rotation_speed * 60.0 * delta, 15.0, 85.0)
	if Input.is_key_pressed(KEY_X):
		pitch = clamp(pitch + rotation_speed * 60.0 * delta, 15.0, 85.0)


func _input(event: InputEvent) -> void:
	if not camera or not camera.current:
		return
	# Mouse wheel for zoom
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = max(min_distance, distance - zoom_speed)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = min(max_distance, distance + zoom_speed)
	
	# Middle mouse drag for rotation
	if event is InputEventMouseMotion:
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
			yaw -= event.relative.x * rotation_speed
			pitch = clamp(pitch + event.relative.y * rotation_speed, 15.0, 85.0)
		# Also allow right mouse button for rotation
		elif Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			yaw -= event.relative.x * rotation_speed
			pitch = clamp(pitch + event.relative.y * rotation_speed, 15.0, 85.0)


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
	) * distance
	
	camera.global_position = focus_point + offset
	camera.look_at(focus_point)


func focus_on(world_pos: Vector3) -> void:
	focus_point = world_pos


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
