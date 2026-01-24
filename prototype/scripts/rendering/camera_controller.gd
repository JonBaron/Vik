class_name CameraController
extends Node3D
## Orbital camera controller for viewing the village

@export var target: Node3D
@export var distance: float = 200.0
@export var min_distance: float = 50.0
@export var max_distance: float = 800.0
@export var rotation_speed: float = 0.5
@export var pan_speed: float = 100.0
@export var zoom_speed: float = 20.0
@export var pitch: float = 55.0  # Degrees from horizontal
@export var yaw: float = 45.0   # Rotation around Y axis

var camera: Camera3D
var focus_point: Vector3 = Vector3.ZERO


func _ready() -> void:
	camera = Camera3D.new()
	camera.name = "Camera3D"
	camera.far = 2000.0
	add_child(camera)
	
	# Set initial focus to center of map
	focus_point = Vector3(640, 0, 640)  # Center of 128x128 * 10m grid
	
	_update_camera_position()


func _process(delta: float) -> void:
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
	
	if move != Vector3.ZERO:
		# Rotate move direction by camera yaw
		var rotated = move.rotated(Vector3.UP, deg_to_rad(yaw))
		focus_point += rotated * pan_speed * delta


func _input(event: InputEvent) -> void:
	# Mouse wheel for zoom
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			distance = max(min_distance, distance - zoom_speed)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			distance = min(max_distance, distance + zoom_speed)
	
	# Middle mouse drag for rotation
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_MIDDLE):
		yaw -= event.relative.x * rotation_speed
		pitch = clamp(pitch + event.relative.y * rotation_speed, 20.0, 80.0)


func _update_camera_position() -> void:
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
