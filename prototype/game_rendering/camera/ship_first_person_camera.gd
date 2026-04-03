class_name ShipFirstPersonCamera
extends Node3D
## First-person camera on board a ship at the stern.
## Follows the ship's XZ position directly (you're on board), but smooths
## vertical motion and tilt to feel like a heavy vessel on water.

@export var mouse_sensitivity: float = 0.002
@export var keyboard_rotate_speed: float = 2.0  # Radians/sec for Q/E rotation
@export var keyboard_zoom_speed: float = 30.0   # FOV degrees/sec for R/F zoom
@export var min_fov: float = 20.0
@export var max_fov: float = 90.0
@export var stern_offset_ratio: float = 0.25  # How far back from center (0.5 = at stern)
@export var eye_height_ratio: float = 0.58   # Height above deck (beam * ratio)
@export var y_smooth_speed: float = 8.0       # Vertical follow speed (shock absorber)
@export var tilt_smooth_speed: float = 4.0    # How fast camera adopts ship's pitch/roll
@export var tilt_fraction: float = 0.3        # How much of ship's tilt the camera inherits

var camera: Camera3D
var _target_ship: Node3D = null
var _yaw: float = 0.0    # Horizontal look (radians)
var _pitch: float = 0.0  # Vertical look (radians), clamped
var _exited: Callable     # Callback when user presses Escape
var _smoothed_y: float = 0.0
var _smoothed_ship_pitch: float = 0.0
var _smoothed_ship_roll: float = 0.0
var _base_fov: float = 60.0

func _ready() -> void:
	camera = Camera3D.new()
	camera.name = "ShipFirstPersonCamera"
	camera.far = 2500.0
	camera.near = 0.1
	camera.fov = 60.0
	add_child(camera)
	# AudioListener3D for 3D audio when in first-person mode
	var listener = AudioListener3D.new()
	listener.name = "AudioListener"
	camera.add_child(listener)
	# Start disabled; make_current() when entering a ship
	camera.current = false
	set_process(false)
	set_process_input(false)


func enter(ship: Node3D, on_exit: Callable) -> void:
	if not ship or not is_instance_valid(ship):
		return
	_target_ship = ship
	_exited = on_exit
	# Reset look direction to match ship's forward (looking toward bow)
	_yaw = ship.rotation.y
	_pitch = 0.0
	
	# Snap to initial position so it doesn't fly from origin
	var length: float = _target_ship.get_meta("length", 10.0)
	var beam: float = _target_ship.get_meta("beam", 2.5)
	var stern_local = Vector3(-length * stern_offset_ratio, beam * eye_height_ratio, 0)
	var snap_pos = _target_ship.global_transform * stern_local
	global_position = snap_pos
	_smoothed_y = snap_pos.y
	_smoothed_ship_pitch = _target_ship.rotation.x
	_smoothed_ship_roll = _target_ship.rotation.z
	
	camera.fov = _base_fov
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	camera.current = true
	var listener = camera.get_node_or_null("AudioListener") as AudioListener3D
	if listener:
		listener.make_current()
	set_process(true)
	set_process_input(true)


func exit_camera() -> void:
	if _target_ship == null:
		return  # Already exited
	_target_ship = null
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	camera.current = false
	set_process(false)
	set_process_input(false)
	if _exited.is_valid():
		_exited.call()


func _process(delta: float) -> void:
	if not _target_ship or not is_instance_valid(_target_ship):
		exit_camera()
		return
	_handle_keyboard_look(delta)
	_update_position(delta)


@export var keyboard_pitch_speed: float = 1.5  # Radians/sec for Z/X pitch

func _handle_keyboard_look(delta: float) -> void:
	# Q/E: rotate camera left/right
	if Input.is_key_pressed(KEY_Q):
		_yaw += keyboard_rotate_speed * delta
	if Input.is_key_pressed(KEY_E):
		_yaw -= keyboard_rotate_speed * delta
	# Z/X: look up/down
	if Input.is_key_pressed(KEY_Z):
		_pitch = clampf(_pitch + keyboard_pitch_speed * delta, -TAU / 4 * 0.9, TAU / 4 * 0.9)
	if Input.is_key_pressed(KEY_X):
		_pitch = clampf(_pitch - keyboard_pitch_speed * delta, -TAU / 4 * 0.9, TAU / 4 * 0.9)
	# R/F: zoom in/out (FOV)
	if Input.is_key_pressed(KEY_R):
		camera.fov = clampf(camera.fov - keyboard_zoom_speed * delta, min_fov, max_fov)
	if Input.is_key_pressed(KEY_F):
		camera.fov = clampf(camera.fov + keyboard_zoom_speed * delta, min_fov, max_fov)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		exit_camera()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		_yaw -= event.relative.x * mouse_sensitivity
		_pitch -= event.relative.y * mouse_sensitivity
		_pitch = clampf(_pitch, -TAU / 4 * 0.9, TAU / 4 * 0.9)  # ~±80°


func _update_position(delta: float) -> void:
	if not _target_ship or not is_instance_valid(_target_ship):
		return
	var length: float = _target_ship.get_meta("length", 10.0)
	var beam: float = _target_ship.get_meta("beam", 2.5)
	var stern_local = Vector3(-length * stern_offset_ratio, beam * eye_height_ratio, 0)
	var stern_world = _target_ship.global_transform * stern_local

	# XZ: follow the ship directly – you're standing on deck
	global_position.x = stern_world.x
	global_position.z = stern_world.z

	# Y: smooth vertical follow – acts as the ship's mass + your knees absorbing
	_smoothed_y = lerpf(_smoothed_y, stern_world.y, 1.0 - exp(-y_smooth_speed * delta))
	global_position.y = _smoothed_y

	# Inherit a fraction of the ship's pitch/roll, smoothed further
	var t := 1.0 - exp(-tilt_smooth_speed * delta)
	_smoothed_ship_pitch = lerpf(_smoothed_ship_pitch, _target_ship.rotation.x * tilt_fraction, t)
	_smoothed_ship_roll = lerpf(_smoothed_ship_roll, _target_ship.rotation.z * tilt_fraction, t)

	# Combine mouse look with ship tilt
	rotation = Vector3(
		_pitch + _smoothed_ship_pitch,
		_yaw,
		_smoothed_ship_roll
	)
