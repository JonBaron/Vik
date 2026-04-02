class_name GroundFirstPersonCamera
extends Node3D
## On-foot first person: walk on terrain; hold Shift to rise, Ctrl to go down and land.

@export var mouse_sensitivity: float = 0.002
@export var walk_speed: float = 14.0
@export var fly_horizontal_speed: float = 22.0
@export var fly_vertical_speed: float = 28.0
@export var eye_height: float = 1.65
@export var ground_snap_smooth: float = 14.0
@export var land_clearance: float = 0.12
@export var takeoff_clearance: float = 0.55
@export var land_hysteresis: float = 0.22
@export var keyboard_rotate_speed: float = 2.0
@export var keyboard_pitch_speed: float = 1.5
@export var keyboard_zoom_speed: float = 30.0
@export var min_fov: float = 20.0
@export var max_fov: float = 90.0

var camera: Camera3D
var terrain_renderer: TerrainRenderer
var world_grid: WorldGrid
var _movement_paused: Callable = Callable()

var _yaw: float = 0.0
var _pitch: float = 0.0
var _airborne: bool = false
var _base_fov: float = 60.0
var _active: bool = false


func _ready() -> void:
	camera = Camera3D.new()
	camera.name = "GroundFirstPersonCamera"
	camera.far = 2500.0
	camera.near = 0.08
	camera.fov = _base_fov
	camera.position = Vector3(0.0, eye_height, 0.0)
	add_child(camera)
	var listener := AudioListener3D.new()
	listener.name = "AudioListener"
	camera.add_child(listener)
	camera.current = false
	set_process(false)
	set_process_unhandled_input(false)


func setup(p_terrain: TerrainRenderer, p_grid: WorldGrid, pause_movement: Callable) -> void:
	terrain_renderer = p_terrain
	world_grid = p_grid
	_movement_paused = pause_movement


func is_active() -> bool:
	return _active and camera != null and camera.current


func get_minimap_focus_xz() -> Vector2:
	return Vector2(global_position.x, global_position.z)


func get_minimap_look_dir_xz() -> Vector2:
	if camera == null:
		return Vector2(0.0, -1.0)
	var fwd := -camera.global_transform.basis.z
	var dx := fwd.x
	var dz := fwd.z
	var len_sq := dx * dx + dz * dz
	if len_sq < 1e-6:
		return Vector2(0.0, -1.0)
	var inv := 1.0 / sqrt(len_sq)
	return Vector2(dx * inv, dz * inv)


func activate_at_world_xz(x: float, z: float) -> void:
	if terrain_renderer == null or world_grid == null:
		return
	var y := _support_height_at(x, z) + land_clearance
	global_position = Vector3(x, y, z)
	_airborne = false
	_default_yaw_toward_map_center()
	_pitch = 0.0
	_enable()


func activate_at_marker(marker: Node3D) -> void:
	if marker == null or not is_instance_valid(marker):
		return
	activate_at_world_xz(marker.global_position.x, marker.global_position.z)


func activate_below_orbital_focus(cam_ctrl: CameraController) -> void:
	if cam_ctrl == null or terrain_renderer == null or world_grid == null:
		return
	var fp: Vector3 = cam_ctrl.focus_point
	activate_at_world_xz(fp.x, fp.z)


func _default_yaw_toward_map_center() -> void:
	var half: float = world_grid.grid_size * world_grid.TILE_SIZE * 0.5
	var dx: float = half - global_position.x
	var dz: float = half - global_position.z
	_yaw = atan2(dx, dz)


func deactivate() -> void:
	_active = false
	if camera:
		camera.current = false
	set_process(false)
	set_process_unhandled_input(false)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func _enable() -> void:
	_active = true
	camera.fov = _base_fov
	camera.position = Vector3(0.0, eye_height, 0.0)
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	camera.current = true
	var listener = camera.get_node_or_null("AudioListener") as AudioListener3D
	if listener:
		listener.make_current()
	set_process(true)
	set_process_unhandled_input(true)


func _is_frozen() -> bool:
	return _movement_paused.is_valid() and bool(_movement_paused.call())


func _process(delta: float) -> void:
	if not _active or camera == null or not camera.current:
		return
	if _is_frozen():
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		return
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

	_handle_keyboard_look(delta)
	var map_max: float = world_grid.grid_size * world_grid.TILE_SIZE
	var margin: float = 1.0

	if Input.is_physical_key_pressed(KEY_SHIFT) and not _airborne:
		_airborne = true
		global_position.y += takeoff_clearance

	if _airborne:
		_process_airborne(delta, map_max, margin)
	else:
		_process_grounded(delta, map_max, margin)

	_update_camera_rotation()


func _support_height_at(x: float, z: float) -> float:
	var th: float = terrain_renderer.get_terrain_surface_height_at(x, z)
	var wh: float = terrain_renderer.get_water_height_at(x, z)
	return maxf(th, wh)


func _process_grounded(delta: float, map_max: float, margin: float) -> void:
	var move := _read_move_flat(walk_speed, delta)
	global_position.x += move.x
	global_position.z += move.z
	global_position.x = clampf(global_position.x, margin, map_max - margin)
	global_position.z = clampf(global_position.z, margin, map_max - margin)
	var ground: float = _support_height_at(global_position.x, global_position.z) + land_clearance
	global_position.y = lerpf(global_position.y, ground, 1.0 - exp(-ground_snap_smooth * delta))


func _process_airborne(delta: float, map_max: float, margin: float) -> void:
	var move := _read_move_flat(fly_horizontal_speed, delta)
	global_position.x += move.x
	global_position.z += move.z
	global_position.x = clampf(global_position.x, margin, map_max - margin)
	global_position.z = clampf(global_position.z, margin, map_max - margin)

	if Input.is_physical_key_pressed(KEY_SHIFT):
		global_position.y += fly_vertical_speed * delta
	if Input.is_physical_key_pressed(KEY_CTRL):
		global_position.y -= fly_vertical_speed * delta

	var ground: float = _support_height_at(global_position.x, global_position.z) + land_clearance
	if global_position.y < ground:
		global_position.y = ground

	if Input.is_physical_key_pressed(KEY_CTRL) and global_position.y <= ground + land_hysteresis:
		global_position.y = ground
		_airborne = false


func _read_move_flat(speed: float, delta: float) -> Vector3:
	var move := Vector3.ZERO
	if Input.is_action_pressed("camera_up"):
		move.z -= 1.0
	if Input.is_action_pressed("camera_down"):
		move.z += 1.0
	if Input.is_action_pressed("camera_left"):
		move.x -= 1.0
	if Input.is_action_pressed("camera_right"):
		move.x += 1.0
	if Input.is_key_pressed(KEY_UP):
		move.z -= 1.0
	if Input.is_key_pressed(KEY_DOWN):
		move.z += 1.0
	if Input.is_key_pressed(KEY_LEFT):
		move.x -= 1.0
	if Input.is_key_pressed(KEY_RIGHT):
		move.x += 1.0
	if move == Vector3.ZERO:
		return Vector3.ZERO
	move = move.normalized()
	var yaw_rad := _yaw
	return Vector3(
		(move.x * cos(yaw_rad) + move.z * sin(yaw_rad)) * speed * delta,
		0.0,
		(-move.x * sin(yaw_rad) + move.z * cos(yaw_rad)) * speed * delta
	)


func _handle_keyboard_look(delta: float) -> void:
	if Input.is_key_pressed(KEY_Q):
		_yaw += keyboard_rotate_speed * delta
	if Input.is_key_pressed(KEY_E):
		_yaw -= keyboard_rotate_speed * delta
	if Input.is_key_pressed(KEY_Z):
		_pitch = clampf(_pitch + keyboard_pitch_speed * delta, -TAU / 4.0 * 0.92, TAU / 4.0 * 0.92)
	if Input.is_key_pressed(KEY_X):
		_pitch = clampf(_pitch - keyboard_pitch_speed * delta, -TAU / 4.0 * 0.92, TAU / 4.0 * 0.92)
	if Input.is_key_pressed(KEY_R):
		camera.fov = clampf(camera.fov - keyboard_zoom_speed * delta, min_fov, max_fov)
	if Input.is_key_pressed(KEY_F):
		camera.fov = clampf(camera.fov + keyboard_zoom_speed * delta, min_fov, max_fov)


func _unhandled_input(event: InputEvent) -> void:
	if not _active or camera == null or not camera.current or _is_frozen():
		return
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		var motion := event as InputEventMouseMotion
		_yaw -= motion.relative.x * mouse_sensitivity
		_pitch -= motion.relative.y * mouse_sensitivity
		_pitch = clampf(_pitch, -TAU / 4.0 * 0.92, TAU / 4.0 * 0.92)


func _update_camera_rotation() -> void:
	rotation = Vector3(0.0, _yaw, 0.0)
	camera.rotation = Vector3(_pitch, 0.0, 0.0)
	camera.position = Vector3(0.0, eye_height, 0.0)
