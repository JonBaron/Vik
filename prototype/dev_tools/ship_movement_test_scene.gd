extends Node3D
## Dev tool: Ship movement test scene
## Water-only world matching game scale (32x32 tiles, 1024m). 8 ships spawn in center
## and move immediately to 8 fixed destinations (N, NE, E, SE, S, SW, W, NW).
## Tests ship movement animation, path visual, and rotation.

const ShipGenerator = preload("res://game_rendering/ship/ship_generator.gd")
const CameraControllerScene = preload("res://game_rendering/camera/camera_controller.gd")
const WaterRenderer = preload("res://game_rendering/terrain/water_renderer.gd")
const WorldGrid = preload("res://game_engine/tiles/tile_world.gd")

# Match game world: 32 tiles × 32m = 1024m
const WORLD_SIZE: float = 1024.0
const TILE_SIZE: float = 32.0
const CENTER: Vector3 = Vector3(512.0, 0.0, 512.0)

# Ship movement (same as world.gd)
const SHIP_TURN_DURATION := 2.0
const SHIP_MOVE_DURATION := 5.0

# Offsets for 8 ships in a small ring (radius ~20m) so paths don't overlap
const SHIP_START_OFFSETS: Array[Vector3] = [
	Vector3(0, 0, -20),   # N
	Vector3(14, 0, -14),  # NE
	Vector3(20, 0, 0),    # E
	Vector3(14, 0, 14),   # SE
	Vector3(0, 0, 20),    # S
	Vector3(-14, 0, 14),  # SW
	Vector3(-20, 0, 0),   # W
	Vector3(-14, 0, -14), # NW
]

# Destinations: ~160m (5 tiles) from center in each direction
const DEST_DISTANCE: float = 160.0
const DEST_DIRECTIONS: Array[Vector3] = [
	Vector3(0, 0, -1),    # N
	Vector3(0.707, 0, -0.707),   # NE
	Vector3(1, 0, 0),    # E
	Vector3(0.707, 0, 0.707),   # SE
	Vector3(0, 0, 1),    # S
	Vector3(-0.707, 0, 0.707),   # SW
	Vector3(-1, 0, 0),   # W
	Vector3(-0.707, 0, -0.707),  # NW
]

var _ship_movement_tweens: Dictionary = {}
var _camera_controller: Node3D
var _ships_container: Node3D
var _water_renderer: Node3D
var _world_grid: Node
var _path_container: Node3D
var _path_visible: bool = true

# Water shader wake uniforms (matches world.gd pattern)
const TRAIL_MAX_POINTS: int = 16
const TRAIL_SAMPLE_INTERVAL: float = 0.3  # seconds between trail samples
const TRAIL_MIN_DISTANCE: float = 1.5     # metres – skip sample if ship hasn't moved
var _water_material: ShaderMaterial
var _ship_trails: Dictionary = {}  # int (instance_id) -> Array[Vector4]
var _trail_timer: float = 0.0

# Debug labels (like ship_test)
const LABEL_3D_SCALE: float = 0.15
const AXIS_LENGTH: float = 8.0


func _ready() -> void:
	print("=== Ship Movement Test Scene ===")
	_setup_environment()
	_setup_lighting()
	_create_water()
	_setup_camera()
	_create_ui()
	_create_and_animate_ships()
	print("8 ships moving to fixed destinations. WASD pan, mouse wheel zoom, middle/right drag orbit.")


func _process(delta: float) -> void:
	_update_ship_wake_uniforms(delta)


func _setup_environment() -> void:
	var env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky = Sky.new()
	var sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.35, 0.5, 0.75)
	sky_mat.sky_horizon_color = Color(0.55, 0.68, 0.82)
	sky_mat.ground_bottom_color = Color(0.08, 0.18, 0.28)
	sky_mat.ground_horizon_color = Color(0.22, 0.38, 0.52)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.65, 0.7)
	env.ambient_light_energy = 0.5
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.ssao_enabled = true
	env.ssil_enabled = true
	env.glow_enabled = true
	var world_env = $WorldEnvironment
	world_env.environment = env


func _create_ui() -> void:
	var canvas = CanvasLayer.new()
	canvas.name = "UI"
	add_child(canvas)

	var close_btn = Button.new()
	close_btn.name = "CloseBtn"
	close_btn.text = "Lukk"
	close_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	close_btn.offset_left = -90
	close_btn.offset_top = 10
	close_btn.offset_right = -10
	close_btn.offset_bottom = 50
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.pressed.connect(_go_to_start_screen)
	canvas.add_child(close_btn)

	var btn = Button.new()
	btn.name = "RestartTestBtn"
	btn.text = "Kjør test på nytt"
	btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	btn.offset_left = -260
	btn.offset_top = 10
	btn.offset_right = -100
	btn.offset_bottom = 50
	btn.pressed.connect(_on_restart_test)
	canvas.add_child(btn)

	# Water shader toggle panel (wired to WaterRenderer exports used in-game)
	var panel = PanelContainer.new()
	panel.name = "WaterTogglePanel"
	panel.set_anchors_preset(Control.PRESET_TOP_LEFT)
	panel.offset_left = 10
	panel.offset_top = 60
	panel.offset_right = 290
	panel.offset_bottom = 260
	canvas.add_child(panel)

	var vbox = VBoxContainer.new()
	vbox.name = "VBox"
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)

	var title = Label.new()
	title.text = "Water shader toggles"
	vbox.add_child(title)

	_add_water_toggle(vbox, "Wave foam", "enable_wave_foam")
	_add_water_toggle(vbox, "Shore foam", "enable_shore_foam")
	_add_water_toggle(vbox, "Ship foam", "enable_ship_foam")
	_add_water_toggle(vbox, "Kelvin V-wake", "enable_kelvin_wake")
	_add_water_toggle(vbox, "Wake trail", "enable_trail_foam")

	var sep = HSeparator.new()
	vbox.add_child(sep)
	_add_path_toggle(vbox)


func _go_to_start_screen() -> void:
	get_tree().change_scene_to_file("res://start_screen/start_screen.tscn")


func _on_restart_test() -> void:
	_restart_test()


func _add_water_toggle(parent: Control, label: String, prop_name: String) -> void:
	var cb = CheckButton.new()
	cb.text = label
	cb.focus_mode = Control.FOCUS_NONE
	parent.add_child(cb)

	var initial := true
	if is_instance_valid(_water_renderer) and (prop_name in _water_renderer):
		initial = bool(_water_renderer.get(prop_name))
	cb.button_pressed = initial

	cb.toggled.connect(func(pressed: bool) -> void:
		if is_instance_valid(_water_renderer) and (prop_name in _water_renderer):
			_water_renderer.set(prop_name, pressed)
	)


func _add_path_toggle(parent: Control) -> void:
	var cb = CheckButton.new()
	cb.text = "Helper lines"
	cb.focus_mode = Control.FOCUS_NONE
	parent.add_child(cb)

	cb.button_pressed = _path_visible
	cb.toggled.connect(func(pressed: bool) -> void:
		_path_visible = pressed
		if is_instance_valid(_path_container):
			_path_container.visible = pressed
	)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_ESCAPE or event.keycode == KEY_F5:
			_go_to_start_screen()


## Push ship positions/headings into the water shader for hull foam + wake (matches world.gd).
func _update_ship_wake_uniforms(delta: float) -> void:
	if not _water_material:
		return
	var ships := get_tree().get_nodes_in_group("world_ships")
	var count := mini(ships.size(), 8)
	var data := PackedVector4Array()
	data.resize(8)
	for i in 8:
		data[i] = Vector4(0.0, 0.0, 1.0, 0.0)
	for i in count:
		var ship := ships[i] as Node3D
		if not is_instance_valid(ship):
			count -= 1
			continue
		var ry: float = ship.rotation.y
		data[i] = Vector4(ship.position.x, ship.position.z, cos(ry), -sin(ry))
	_water_material.set_shader_parameter("ship_count", count)
	_water_material.set_shader_parameter("ship_data", data)

	_trail_timer += delta
	if _trail_timer >= TRAIL_SAMPLE_INTERVAL:
		_trail_timer -= TRAIL_SAMPLE_INTERVAL
		_sample_ship_trails(ships, count)

	# Godot shader uniform arrays need plain Array for reliable upload.
	var trail_data: Array[Vector4] = []
	trail_data.resize(8 * TRAIL_MAX_POINTS)
	var trail_counts: Array[float] = []
	trail_counts.resize(8)
	var default_pt := Vector4(0.0, 0.0, 1.0, 0.0)
	for j in trail_data.size():
		trail_data[j] = default_pt
	for j in trail_counts.size():
		trail_counts[j] = 0.0
	for i in count:
		var ship := ships[i] as Node3D
		if not is_instance_valid(ship):
			continue
		var sid: int = ship.get_instance_id()
		var trail: Array = _ship_trails.get(sid, []) as Array
		trail_counts[i] = float(trail.size())
		for j in trail.size():
			trail_data[i * TRAIL_MAX_POINTS + j] = trail[j]
	_water_material.set_shader_parameter("ship_trail_data", trail_data)
	_water_material.set_shader_parameter("ship_trail_counts", trail_counts)


func _sample_ship_trails(ships: Array[Node], count: int) -> void:
	var live_ids: Array[int] = []
	for i in range(count):
		var ship := ships[i] as Node3D
		if not is_instance_valid(ship):
			continue
		var sid: int = ship.get_instance_id()
		live_ids.append(sid)
		var ry: float = ship.rotation.y
		var pt := Vector4(ship.position.x, ship.position.z, cos(ry), -sin(ry))
		if not _ship_trails.has(sid):
			_ship_trails[sid] = [pt]
			continue
		var trail: Array = _ship_trails[sid] as Array
		var last: Vector4 = trail[0]
		var dx: float = pt.x - last.x
		var dz: float = pt.y - last.y  # vec4.y = world_z
		var dist_sq: float = dx * dx + dz * dz
		if dist_sq < TRAIL_MIN_DISTANCE * TRAIL_MIN_DISTANCE:
			continue
		trail.insert(0, pt)
		if trail.size() > TRAIL_MAX_POINTS:
			trail.resize(TRAIL_MAX_POINTS)
	for sid in _ship_trails.keys():
		if sid not in live_ids:
			_ship_trails.erase(sid)


func _setup_lighting() -> void:
	var sun = $DirectionalLight3D
	var basis = Basis(Vector3(0.866, -0.354, 0.354), Vector3(0, 0.707, 0.707), Vector3(-0.5, -0.612, 0.612))
	sun.transform = Transform3D(basis, Vector3(512, 300, 512))
	sun.shadow_enabled = true
	sun.shadow_opacity = 0.7
	sun.directional_shadow_max_distance = 1000.0


func _create_water() -> void:
	# Use the same WaterRenderer pipeline as in-game (ocean expanse mesh + reflection viewport).
	_world_grid = WorldGrid.new()
	_world_grid.name = "WorldGrid"
	add_child(_world_grid)
	_world_grid.set_grid_size(int(WORLD_SIZE / TILE_SIZE))
	_world_grid.set_tile_size_meters(TILE_SIZE)

	_water_renderer = WaterRenderer.new()
	_water_renderer.name = "WaterRenderer"
	add_child(_water_renderer)
	_water_renderer.generate_water(_world_grid)
	if _water_renderer and _water_renderer.ocean_expanse_mesh_instance:
		var mi := _water_renderer.ocean_expanse_mesh_instance as MeshInstance3D
		if mi and mi.material_override is ShaderMaterial:
			_water_material = mi.material_override as ShaderMaterial


func _setup_camera() -> void:
	_camera_controller = Node3D.new()
	_camera_controller.name = "CameraController"
	_camera_controller.set_script(CameraControllerScene)
	add_child(_camera_controller)
	await get_tree().process_frame  # Let CameraController _ready run
	if _camera_controller and _camera_controller.has_method("set_map_size"):
		_camera_controller.set_map_size(WORLD_SIZE)
	if _camera_controller and _camera_controller.has_method("focus_on"):
		_camera_controller.focus_on(CENTER)


func _create_and_animate_ships() -> void:
	_ships_container = Node3D.new()
	_ships_container.name = "Ships"
	add_child(_ships_container)

	# First: create all 8 path visuals from center (spawn) to each destination
	_path_container = Node3D.new()
	_path_container.name = "PathVisuals"
	_path_container.visible = _path_visible
	add_child(_path_container)
	for i in range(8):
		var dest_dir = DEST_DIRECTIONS[i]
		var to_pos = CENTER + dest_dir * DEST_DISTANCE
		var path_visual = _create_movement_path_visual(CENTER, to_pos)
		path_visual.name = "Path_%d" % i
		_path_container.add_child(path_visual)

	# Then: create ships and animate
	for i in range(8):
		var from_pos = CENTER + SHIP_START_OFFSETS[i]
		var dest_dir = DEST_DIRECTIONS[i]
		var to_pos = CENTER + dest_dir * DEST_DISTANCE

		var rom = 3 + (i % 4)  # Vary size 3–6 rom
		var use_sail = (i % 2) == 0
		var ship = ShipGenerator.create_ship_from_rom(rom, false, use_sail, not use_sail)
		_apply_ship_colors(ship)
		ship.name = "Ship_%d" % i
		ship.position = from_pos
		ship.add_to_group("world_ships")
		_ships_container.add_child(ship)
		WaterRenderer.tag_ship_for_reflection(ship)
		_add_ship_debug_visuals(ship, from_pos, i)
		# Defer so ship is fully in tree and rotation tween runs correctly for all 360° directions
		call_deferred("_animate_ship_movement", ship, from_pos, to_pos)

	_add_center_marker()


func _restart_test() -> void:
	# Preserve UI toggle state (water toggles live on _water_renderer; helper lines tracked by _path_visible).
	_ship_movement_tweens.clear()
	_ship_trails.clear()
	_trail_timer = 0.0

	if is_instance_valid(_ships_container):
		_ships_container.queue_free()
	_ships_container = null
	if is_instance_valid(_path_container):
		_path_container.queue_free()
	_path_container = null
	var center_marker = get_node_or_null("CenterMarker")
	if center_marker:
		center_marker.queue_free()

	_create_and_animate_ships()

	if _camera_controller and _camera_controller.has_method("focus_on"):
		_camera_controller.focus_on(CENTER)


func _add_ship_debug_visuals(ship: Node3D, pos: Vector3, index: int) -> void:
	var debug_root = Node3D.new()
	debug_root.name = "DebugLabels"
	ship.add_child(debug_root)

	var dir_names = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	var coord_text = "Ship_%d %s\n(%.0f, %.0f, %.0f)" % [index, dir_names[index], pos.x, pos.y, pos.z]
	var label = _create_3d_label(coord_text)
	label.position = Vector3(0, 4.0, 0)  # Above ship
	debug_root.add_child(label)

	var axes = _create_axis_markers()
	debug_root.add_child(axes)


func _add_center_marker() -> void:
	var center_root = Node3D.new()
	center_root.name = "CenterMarker"
	center_root.position = CENTER
	add_child(center_root)

	var label = _create_3d_label("CENTER\n(%.0f, %.0f, %.0f)" % [CENTER.x, CENTER.y, CENTER.z])
	label.position = Vector3(0, 3.0, 0)
	label.modulate = Color(1.0, 0.9, 0.5)  # Slightly orange
	center_root.add_child(label)

	var axes = _create_axis_markers()
	center_root.add_child(axes)


func _create_3d_label(text: String) -> Label3D:
	var label = Label3D.new()
	label.text = text
	label.font_size = int(160 * LABEL_3D_SCALE)
	label.outline_size = int(16 * LABEL_3D_SCALE)
	label.modulate = Color(1, 1, 0.9)
	label.outline_modulate = Color(0.1, 0.1, 0.1)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


func _create_axis_markers() -> Node3D:
	var root = Node3D.new()
	root.name = "AxisMarkers"

	var thickness := 0.2
	var colors = [Color.RED, Color.GREEN, Color.BLUE]
	var axis_endpoints = [
		Vector3(AXIS_LENGTH, 0, 0),
		Vector3(0, AXIS_LENGTH, 0),
		Vector3(0, 0, AXIS_LENGTH),
	]
	var axis_labels = ["X", "Y", "Z"]

	for i in range(3):
		var start = Vector3.ZERO
		var end = axis_endpoints[i]
		var mid = (start + end) * 0.5
		var length = start.distance_to(end)

		var cyl = CylinderMesh.new()
		cyl.height = length
		cyl.top_radius = thickness
		cyl.bottom_radius = thickness
		cyl.radial_segments = 6

		var mi = MeshInstance3D.new()
		mi.mesh = cyl
		mi.position = mid

		var direction = (end - start).normalized()
		var up = Vector3.UP
		if abs(direction.dot(up)) > 0.99:
			up = Vector3.FORWARD
		var x_axis = up.cross(direction).normalized()
		var z_axis = x_axis.cross(direction).normalized()
		# CylinderMesh height is along Y; align with direction
		mi.basis = Basis(x_axis, direction, z_axis)

		var mat = StandardMaterial3D.new()
		mat.albedo_color = colors[i]
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mi.material_override = mat
		root.add_child(mi)

		var lbl = _create_3d_label(axis_labels[i])
		lbl.position = end + direction * 1.0
		lbl.modulate = colors[i]
		root.add_child(lbl)

	return root


func _apply_ship_colors(ship: Node3D) -> void:
	var hull = ship.get_node_or_null("Hull")
	if not hull:
		return
	var mesh_instance = hull.get_node_or_null("UnifiedHull") as MeshInstance3D
	if not mesh_instance:
		return
	var stem_color = ShipMaterials.get_random_top_strake_color()
	var bordgang_color = ShipMaterials.get_random_top_strake_color()
	mesh_instance.set_surface_override_material(2, ShipMaterials.top_strake_paint(bordgang_color))
	mesh_instance.set_surface_override_material(4, ShipMaterials.top_strake_paint(stem_color))


func _animate_ship_movement(ship: Node3D, from_pos: Vector3, to_pos: Vector3) -> void:
	if not ship or not is_instance_valid(ship):
		return

	var direction = (to_pos - from_pos)
	var dist = direction.length()
	if dist < 0.01:
		return

	if ship in _ship_movement_tweens:
		var old_tween = _ship_movement_tweens[ship]
		if old_tween and is_instance_valid(old_tween):
			old_tween.kill()
		_ship_movement_tweens.erase(ship)

	direction = direction.normalized()
	# Ship mesh: Bow = +X (ship_curve_data.gd). Godot Y-up: +X right, +Z back; rotation.y gives +X = (cos θ, 0, -sin θ).
	# So we need θ = atan2(-direction.z, direction.x) so +X points at (dx, dz). Works for all 360° including diagonals.
	var target_rotation_y = atan2(-direction.z, direction.x)

	# Start from known state: position and rotation (all ships face +X until they turn)
	ship.position = from_pos
	ship.rotation = Vector3.ZERO

	var current_rotation := 0.0
	var rotation_diff = fmod(target_rotation_y - current_rotation + PI, TAU) - PI
	var final_rotation_y = current_rotation + rotation_diff

	var tween = create_tween()
	_ship_movement_tweens[ship] = tween
	tween.tween_property(ship, "rotation:y", final_rotation_y, SHIP_TURN_DURATION)
	tween.tween_callback(_snap_ship_heading.bind(ship, target_rotation_y))
	tween.tween_callback(_show_ship_stern_wake.bind(ship))
	tween.tween_property(ship, "position", to_pos, SHIP_MOVE_DURATION)
	tween.finished.connect(_on_ship_movement_finished.bind(ship, target_rotation_y))


func _show_ship_stern_wake(_ship: Node3D) -> void:
	pass


func _snap_ship_heading(ship: Node3D, heading_y: float) -> void:
	if is_instance_valid(ship):
		ship.rotation.y = heading_y


func _on_ship_movement_finished(ship: Node3D, _heading_y: float) -> void:
	if ship in _ship_movement_tweens:
		_ship_movement_tweens.erase(ship)


func _create_movement_path_visual(from_pos: Vector3, to_pos: Vector3) -> Node3D:
	var root = Node3D.new()
	root.name = "MovementPathVisual"
	var direction = (to_pos - from_pos).normalized()
	var distance = from_pos.distance_to(to_pos)
	var mid = (from_pos + to_pos) * 0.5
	var line_width := 0.4

	var line_mat = StandardMaterial3D.new()
	line_mat.albedo_color = Color(1.0, 0.2, 0.1)
	line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	# Cylinder from mid, extends along direction (Y→direction). Godot cylinder: height along Y.
	var cyl = CylinderMesh.new()
	cyl.height = distance
	cyl.top_radius = line_width * 0.5
	cyl.bottom_radius = line_width * 0.5
	cyl.radial_segments = 6
	var line_mi = MeshInstance3D.new()
	line_mi.name = "Line"
	line_mi.mesh = cyl
	line_mi.material_override = line_mat
	line_mi.position = mid
	# Rotate: cylinder Y must align with direction. Basis: Y = direction
	var up = Vector3.UP
	if abs(direction.dot(up)) > 0.99:
		up = Vector3.FORWARD
	var x_axis = up.cross(direction).normalized()
	var z_axis = x_axis.cross(direction).normalized()
	line_mi.basis = Basis(x_axis, direction, z_axis)
	root.add_child(line_mi)

	var arrow_size := 4.0
	var arrow_node = Node3D.new()
	arrow_node.name = "Arrow"
	arrow_node.transform = Transform3D(Basis.looking_at(direction, Vector3.UP), to_pos)
	var cone = CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = arrow_size * 0.4
	cone.height = arrow_size
	var arrow_mi = MeshInstance3D.new()
	arrow_mi.mesh = cone
	arrow_mi.rotation.x = -PI * 0.5
	arrow_mi.material_override = line_mat
	arrow_node.add_child(arrow_mi)
	root.add_child(arrow_node)
	return root
