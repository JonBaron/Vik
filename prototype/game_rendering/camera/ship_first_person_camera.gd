class_name ShipFirstPersonCamera
extends Node3D
## First-person camera on board a ship at the stern.
## Follows the ship, mouse look to look around. Escape to exit.

@export var mouse_sensitivity: float = 0.002
@export var stern_offset_ratio: float = 0.25  # How far back from center (0.5 = at stern)
@export var eye_height_ratio: float = 0.5   # Height above deck (beam * ratio)
@export var camera_smooth_speed: float = 8.0 # How fast the camera follows the ship's bouncing

var camera: Camera3D
var _target_ship: Node3D = null
var _yaw: float = 0.0   # Horizontal look (radians)
var _pitch: float = 0.0  # Vertical look (radians), clamped
var _exited: Callable    # Callback when user presses Escape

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
	global_position = _target_ship.global_transform * stern_local
	
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	camera.current = true
	set_process(true)
	set_process_input(true)


func exit_camera() -> void:
	if _target_ship == null:
		return  # Already exited
	_target_ship = null
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	camera.current = false
	set_process(false)
	set_process_input(false)
	if _exited.is_valid():
		_exited.call()


func _process(delta: float) -> void:
	if not _target_ship or not is_instance_valid(_target_ship):
		exit_camera()
		return
	_update_position(delta)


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
	# Ship mesh: Bow = +X. Stern at -length/2 in local X.
	var stern_local = Vector3(-length * stern_offset_ratio, beam * eye_height_ratio, 0)
	var stern_world = _target_ship.global_transform * stern_local
	
	# Smoothly interpolate position to act as a shock absorber
	global_position = global_position.lerp(stern_world, 1.0 - exp(-camera_smooth_speed * delta))
	
	# Apply mouse look: yaw around Y, pitch around local X
	rotation = Vector3(_pitch, _yaw, 0)
