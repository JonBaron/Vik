extends Node3D
## Test scene for rapid ship generation iteration
## Skips terrain generation for fast loading

@onready var camera: Camera3D = $Camera3D
@onready var ships_container: Node3D = $Ships
@onready var water_mesh: MeshInstance3D = $Water

# Camera control - free fly mode
var camera_target: Vector3 = Vector3.ZERO
var camera_distance: float = 20.0
var camera_angle: float = 0.0
var camera_pitch: float = 0.5
var camera_speed: float = 15.0

var target_ship_index: int = 0
var ships: Array[Node3D] = []

# Ship generator
const BezierShipGenerator = preload("res://scripts/entities/bezier_ship_generator.gd")

# Debug visualization
var show_bezier_curves: bool = true
var curves_only_mode: bool = true  # Only show curves, no 3D meshes
var strakes_only_mode: bool = false  # Only show strakes (orange lines)


func _ready() -> void:
	print("=== Ship Test Scene ===")
	# _create_water()  # Disabled for cleaner curve visualization
	_create_test_ships()
	_update_camera()
	print("Ship Test: Ready (3 views per ship: Curves | Wireframe | Final)")
	print("  WASD/QE - Move camera")
	print("  LEFT/RIGHT - Cycle ships")
	print("  SCROLL - Zoom")
	print("  RIGHT-CLICK + drag - Orbit")
	print("  O - Toggle strakes only (orange lines)")
	print("  SPACE - Take screenshot")
	print("  ESC/F5 - Return to main game")


func _create_water() -> void:
	# Simple water plane
	var plane = PlaneMesh.new()
	plane.size = Vector2(300, 300)
	plane.subdivide_width = 32
	plane.subdivide_depth = 32
	water_mesh.mesh = plane
	
	# Simple blue material for speed
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.1, 0.25, 0.4)
	mat.metallic = 0.3
	mat.roughness = 0.3
	water_mesh.material_override = mat


func _create_test_ships() -> void:
	print("Creating test ships with Bezier hull generator...")
	
	# Create ships with varying rib counts (from smallest to largest)
	var test_configs = [
		{"ribs": 2, "name": "Stokkebåt"},   # Smallest - log boat
		{"ribs": 3, "name": "Pram"},         # Tiny rowboat
		{"ribs": 5, "name": "Småbåt"},       # Small boat
		{"ribs": 8, "name": "Færing"},       # 4-oar boat
		{"ribs": 12, "name": "Karv"},        # Coastal vessel
		{"ribs": 16, "name": "Langskip"},    # Longship
		{"ribs": 20, "name": "Snekkje"},     # War/trade ship
		{"ribs": 25, "name": "Drakeskip"},   # Dragon ship
	]
	
	var spacing_x = 35.0  # Space between ship types (reduced from 50)
	var spacing_z = 15.0  # Space between views (reduced from 20)
	var x_offset = -spacing_x * (test_configs.size() - 1) * 0.5
	
	for i in range(test_configs.size()):
		var config = test_configs[i]
		var rib_count = config.ribs
		
		# Calculate historically accurate dimensions based on rib count (spant)
		var dims = BezierShipGenerator.calculate_ship_dimensions(rib_count)
		var length = dims.length
		var beam = dims.beam
		
		print("  Creating %s: %d spant, %.1fm x %.1fm (3 views)" % [config.name, rib_count, length, beam])
		
		var base_x = x_offset + i * spacing_x
		
		# Ship info for label
		var ship_info = "%s\n%d spant | %.1fm x %.1fm" % [config.name, rib_count, length, beam]
		
		# === VIEW 1: Bezier Curves (front row) ===
		var ship_curves = BezierShipGenerator.create_ship(length, beam, rib_count, true, true, strakes_only_mode)
		ship_curves.name = config.name + "_Curves"
		ship_curves.position = Vector3(base_x, 0.3, -spacing_z)
		ship_curves.add_child(_create_ship_label(ship_info + "\n[Bezier]", length))
		ships_container.add_child(ship_curves)
		ships.append(ship_curves)
		
		# === VIEW 2: Wireframe Mesh (middle row) ===
		var ship_wireframe = BezierShipGenerator.create_ship(length, beam, rib_count, false, false, false)
		ship_wireframe.name = config.name + "_Wireframe"
		ship_wireframe.position = Vector3(base_x, 0.3, 0)
		ship_wireframe.add_child(_create_ship_label(ship_info + "\n[Wireframe]", length))
		_apply_wireframe_material(ship_wireframe)
		ships_container.add_child(ship_wireframe)
		ships.append(ship_wireframe)
		
		# === VIEW 3: Final Mesh (back row) ===
		var ship_final = BezierShipGenerator.create_ship(length, beam, rib_count, false, false, false)
		ship_final.name = config.name + "_Final"
		ship_final.position = Vector3(base_x, 0.3, spacing_z)
		ship_final.add_child(_create_ship_label(ship_info + "\n[Final]", length))
		ships_container.add_child(ship_final)
		ships.append(ship_final)
	
	print("Created %d ship views (%d ships x 3 views)" % [ships.size(), test_configs.size()])
	
	# Focus on first ship (curves view)
	if not ships.is_empty():
		camera_target = ships[0].global_position + Vector3(0, 0, spacing_z)  # Center on middle view


func _update_camera() -> void:
	# Orbit camera around target
	var offset = Vector3(
		sin(camera_angle) * camera_distance,
		camera_distance * camera_pitch,
		cos(camera_angle) * camera_distance
	)
	
	camera.global_position = camera_target + offset
	camera.look_at(camera_target + Vector3(0, 0.5, 0))


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_LEFT:
				target_ship_index = (target_ship_index - 1 + ships.size()) % ships.size()
				camera_target = ships[target_ship_index].global_position
				print("Viewing: %s" % ships[target_ship_index].name)
			KEY_RIGHT:
				target_ship_index = (target_ship_index + 1) % ships.size()
				camera_target = ships[target_ship_index].global_position
				print("Viewing: %s" % ships[target_ship_index].name)
			KEY_O:
				strakes_only_mode = not strakes_only_mode
				print("Strakes only: %s" % ("ON (orange lines)" if strakes_only_mode else "OFF"))
				_regenerate_ships()
			KEY_SPACE:
				_take_screenshot()
			KEY_ESCAPE, KEY_F5:
				# Return to main game scene
				get_tree().change_scene_to_file("res://scenes/main.tscn")
	
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera_distance = max(3.0, camera_distance - 2.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera_distance = min(80.0, camera_distance + 2.0)
	
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		camera_angle += event.relative.x * 0.01
		camera_pitch = clamp(camera_pitch + event.relative.y * 0.005, 0.1, 2.0)


func _process(delta: float) -> void:
	# WASD camera movement
	var move_dir = Vector3.ZERO
	
	if Input.is_key_pressed(KEY_W):
		move_dir.z -= 1
	if Input.is_key_pressed(KEY_S):
		move_dir.z += 1
	if Input.is_key_pressed(KEY_A):
		move_dir.x -= 1
	if Input.is_key_pressed(KEY_D):
		move_dir.x += 1
	if Input.is_key_pressed(KEY_Q):
		move_dir.y -= 1
	if Input.is_key_pressed(KEY_E):
		move_dir.y += 1
	
	if move_dir != Vector3.ZERO:
		# Transform movement relative to camera angle
		var forward = Vector3(sin(camera_angle), 0, cos(camera_angle))
		var right = Vector3(cos(camera_angle), 0, -sin(camera_angle))
		
		camera_target += forward * move_dir.z * camera_speed * delta
		camera_target += right * move_dir.x * camera_speed * delta
		camera_target.y += move_dir.y * camera_speed * delta
	
	_update_camera()


func _regenerate_ships() -> void:
	# Clear existing ships
	for ship in ships:
		ship.queue_free()
	ships.clear()
	
	# Wait a frame and recreate
	await get_tree().process_frame
	_create_test_ships()


func _apply_wireframe_material(node: Node3D) -> void:
	# Apply different colors per component type
	_apply_colored_wireframe_recursive(node)


func _apply_colored_wireframe_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		var mesh_instance = node as MeshInstance3D
		var color = _get_wireframe_color_for_node(node)
		mesh_instance.material_override = _create_wireframe_material(color)
	
	for child in node.get_children():
		_apply_colored_wireframe_recursive(child)


func _get_wireframe_color_for_node(node: Node) -> Color:
	var node_name = node.name.to_lower()
	var parent_name = node.get_parent().name.to_lower() if node.get_parent() else ""
	
	# Deck - yellow (check first, before hull - "deckmesh" specifically)
	if "deckmesh" in node_name or "deck" in node_name:
		return Color(1.0, 0.9, 0.2)  # Yellow
	
	# Hull/Skrog mesh - GREEN (specifically "hullmesh")
	if "hullmesh" in node_name:
		return Color(0.2, 0.9, 0.3)  # Green
	
	# Keel and spine - red
	if "keel" in node_name or "spine" in node_name:
		return Color(1.0, 0.2, 0.2)  # Red
	
	# Stems (bow/stern) - orange
	if "stem" in node_name or "bowstem" in node_name or "sternstem" in node_name:
		return Color(1.0, 0.6, 0.2)  # Orange
	
	# Oars - cyan
	if "oar" in node_name or "oar" in parent_name:
		return Color(0.2, 0.9, 0.9)  # Cyan
	
	# Shields - magenta
	if "shield" in node_name or "shield" in parent_name:
		return Color(0.9, 0.2, 0.9)  # Magenta
	
	# Mast and yard - brown/tan
	if "mast" in node_name or "yard" in node_name or "pole" in node_name:
		return Color(0.8, 0.6, 0.3)  # Tan/brown
	
	# Crew/Vikings - light blue
	if "crew" in parent_name or "viking" in node_name:
		return Color(0.6, 0.8, 1.0)  # Light blue
	
	# Default - light gray
	return Color(0.7, 0.7, 0.7)


func _create_ship_label(text: String, ship_length: float) -> Label3D:
	var label = Label3D.new()
	label.name = "ShipLabel"
	label.text = text
	label.position = Vector3(0, ship_length * 0.3 + 2.0, 0)  # Above ship, scales with size
	label.font_size = 48
	label.outline_size = 6
	label.modulate = Color.WHITE
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true  # Always visible
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


func _create_wireframe_material(color: Color) -> Material:
	var shader = load("res://shaders/wireframe.gdshader")
	if shader:
		var mat = ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("wire_color", color)
		return mat
	else:
		# Fallback
		var mat = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = color
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		return mat


func _take_screenshot() -> void:
	# Get the viewport image
	var viewport = get_viewport()
	var image = viewport.get_texture().get_image()
	
	# Create screenshots folder if needed
	var dir = DirAccess.open("user://")
	if not dir.dir_exists("screenshots"):
		dir.make_dir("screenshots")
	
	# Generate filename with timestamp
	var datetime = Time.get_datetime_dict_from_system()
	var filename = "user://screenshots/ship_%04d%02d%02d_%02d%02d%02d.png" % [
		datetime.year, datetime.month, datetime.day,
		datetime.hour, datetime.minute, datetime.second
	]
	
	# Save the image
	var error = image.save_png(filename)
	if error == OK:
		var global_path = ProjectSettings.globalize_path(filename)
		print("Screenshot saved: %s" % global_path)
	else:
		print("Failed to save screenshot: error %d" % error)
