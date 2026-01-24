class_name CameraController
extends Node3D
## Orbital camera controller for viewing the village

@export var distance: float = 800.0  # Larger map needs more distance
@export var min_distance: float = 100.0
@export var max_distance: float = 3000.0  # Can see whole 3.2km map
@export var rotation_speed: float = 0.3
@export var pan_speed: float = 500.0  # Faster panning for larger map
@export var zoom_speed: float = 80.0  # Faster zoom
@export var pitch: float = 50.0  # Degrees from horizontal
@export var yaw: float = 45.0   # Rotation around Y axis

var camera: Camera3D
var focus_point: Vector3 = Vector3.ZERO


func _ready() -> void:
	# Create camera as child
	camera = Camera3D.new()
	camera.name = "MainCamera"
	camera.far = 6000.0  # See the whole 3.2km map
	camera.near = 1.0
	camera.fov = 60.0
	add_child(camera)
	camera.make_current()
	
	# Set initial focus to center of map (32 tiles * 100m / 2 = 1600m)
	focus_point = Vector3(1600, 0, 1600)
	
	_update_camera_position()
	
	print("CameraController: Camera ready at focus point %s" % focus_point)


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
		# Rotate move direction by camera yaw
		var rotated = move.rotated(Vector3.UP, deg_to_rad(yaw))
		focus_point += rotated * pan_speed * delta
		
		# Clamp to map bounds (0 to 3200m)
		focus_point.x = clamp(focus_point.x, 0, 3200)
		focus_point.z = clamp(focus_point.z, 0, 3200)


func _input(event: InputEvent) -> void:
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
