extends Node3D
## Test scene for rapid ship generation iteration
## Skips terrain generation for fast loading

@onready var camera: Camera3D = $Camera3D
@onready var ships_container: Node3D = $Ships
@onready var water_mesh: MeshInstance3D = $Water

# Camera control
var camera_distance: float = 20.0
var camera_angle: float = 0.0
var camera_pitch: float = 0.4
var target_ship_index: int = 0
var ships: Array[Node3D] = []

# Ship generator
const BezierShipGenerator = preload("res://scripts/entities/bezier_ship_generator.gd")


func _ready() -> void:
	print("=== Ship Test Scene ===")
	_create_water()
	_create_test_ships()
	_update_camera()
	print("Ship Test: Ready - Use LEFT/RIGHT to cycle ships, SCROLL to zoom")


func _create_water() -> void:
	# Simple water plane
	var plane = PlaneMesh.new()
	plane.size = Vector2(200, 200)
	plane.subdivide_width = 64
	plane.subdivide_depth = 64
	water_mesh.mesh = plane
	
	# Try to load water shader
	var shader = load("res://shaders/water.gdshader")
	if shader:
		var mat = ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("deep_color", Color(0.05, 0.15, 0.25, 0.9))
		mat.set_shader_parameter("shallow_color", Color(0.12, 0.32, 0.42, 0.9))
		mat.set_shader_parameter("metallic", 0.5)
		mat.set_shader_parameter("roughness", 0.15)
		mat.set_shader_parameter("wave_speed", 0.3)
		mat.set_shader_parameter("wave_height", 0.1)
		mat.set_shader_parameter("wave_scale", 0.02)
		water_mesh.material_override = mat
	else:
		var mat = StandardMaterial3D.new()
		mat.albedo_color = Color(0.1, 0.2, 0.35)
		water_mesh.material_override = mat


func _create_test_ships() -> void:
	print("Creating test ships with Bezier hull generator...")
	
	# Create ships with varying rib counts
	var test_configs = [
		{"ribs": 5, "name": "Småbåt"},
		{"ribs": 8, "name": "Færing"},
		{"ribs": 12, "name": "Karv"},
		{"ribs": 16, "name": "Langskip"},
		{"ribs": 20, "name": "Snekkje"},
		{"ribs": 25, "name": "Drakeskip"},
	]
	
	var spacing = 25.0  # More space between ships for inspection
	var x_offset = -spacing * (test_configs.size() - 1) * 0.5
	
	for i in range(test_configs.size()):
		var config = test_configs[i]
		var rib_count = config.ribs
		
		# Calculate dimensions
		var length = 4.0 + (rib_count - 2) * 1.3
		var beam = 1.0 + rib_count * 0.12
		
		print("  Creating %s: %d ribs, %.1fm x %.1fm" % [config.name, rib_count, length, beam])
		
		# Create ship using new Bezier generator
		var ship = BezierShipGenerator.create_ship(length, beam, rib_count)
		ship.name = config.name
		ship.position = Vector3(x_offset + i * spacing, 0.2, 0)
		
		# Add bobbing motion
		var motion = ShipMotion.new()
		motion.name = "Motion_" + config.name
		motion.set_ship_size(rib_count)
		motion.add_child(ship)
		
		ships_container.add_child(motion)
		ships.append(motion)
	
	print("Created %d test ships" % ships.size())


func _update_camera() -> void:
	if ships.is_empty():
		return
	
	var target = ships[target_ship_index]
	var target_pos = target.global_position
	
	# Orbit camera around target
	var offset = Vector3(
		sin(camera_angle) * camera_distance,
		camera_distance * camera_pitch,
		cos(camera_angle) * camera_distance
	)
	
	camera.global_position = target_pos + offset
	camera.look_at(target_pos + Vector3(0, 0.5, 0))


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_LEFT:
				target_ship_index = (target_ship_index - 1 + ships.size()) % ships.size()
				print("Viewing: %s" % ships[target_ship_index].name)
			KEY_RIGHT:
				target_ship_index = (target_ship_index + 1) % ships.size()
				print("Viewing: %s" % ships[target_ship_index].name)
			KEY_ESCAPE:
				get_tree().quit()
	
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera_distance = max(5.0, camera_distance - 2.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera_distance = min(50.0, camera_distance + 2.0)
	
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		camera_angle += event.relative.x * 0.01
		camera_pitch = clamp(camera_pitch + event.relative.y * 0.005, 0.1, 1.5)


func _process(_delta: float) -> void:
	_update_camera()
