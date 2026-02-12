extends Node3D
## World game controller: 3D game world, turn-based game, in-game UI.

var world_grid: WorldGrid
var terrain_renderer: TerrainRenderer
var tick_label: Label
var resource_list: VBoxContainer
var tile_info: Label
var building_info: Label

var resource_labels: Dictionary = {}

var tile_marker: MeshInstance3D
var langhus_marker: Node3D
var current_hover_tile: Vector2i = Vector2i(-1, -1)

var langhus_scene = preload("res://scenes/world/langhus/langhus.tscn")
var longhouse_scene = preload("res://assets/models/buildings/longhouse/scene.gltf") as PackedScene
var smoke_scene = preload("res://Smoke_Project/Smoke_Scene.tscn")
var langhus_instance: Control = null
var _loading_screen_hidden_for_langhus: bool = false

var loading_overlay_scene = preload("res://scenes/start_screen/loading_overlay.tscn")
var loading_screen: CanvasLayer = null

## Track per-ship movement tweens so we can kill them before starting a new animation
var _ship_movement_tweens: Dictionary = {}


func _ready() -> void:
	_show_loading_screen()
	await get_tree().process_frame
	_update_loading(10, "Initialiserer...")

	terrain_renderer = $TerrainRenderer as TerrainRenderer
	tick_label = $UI/ResourcePanel/VBoxContainer/TickLabel
	resource_list = $UI/ResourcePanel/VBoxContainer/ResourceList
	tile_info = $UI/InfoPanel/VBoxContainer/TileInfo
	building_info = $UI/InfoPanel/VBoxContainer/BuildingInfo

	if not terrain_renderer:
		push_error("World: TerrainRenderer not found!")
		return

	# Tile world lives in GameEngine (GameSession); create and register
	GameSession.clear_tile_world()
	var tile_world_script = load("res://scripts/game_engine/tile_world.gd") as GDScript
	var tw = Node.new()
	tw.name = "TileWorld"
	tw.set_script(tile_world_script)
	GameSession.add_child(tw)
	world_grid = GameSession.get_tile_world() as WorldGrid
	terrain_renderer.world_grid = world_grid

	if not world_grid:
		push_error("World: Tile world (GameEngine) not ready!")
		return

	GameState.turn_advanced.connect(_on_turn_advanced)
	GameState.resources_changed.connect(_on_resources_changed)
	GameState.request_ship_spawn.connect(_on_request_ship_spawn)
	GameState.unit_moved.connect(_on_unit_moved)
	world_grid.terrain_generated.connect(_on_terrain_generated)

	var en_turn_btn = $UI/EnTurnBtn as Button
	if en_turn_btn:
		en_turn_btn.pressed.connect(_advance_turn)
	var new_game_btn = get_node_or_null("UI/NewGameBtn") as Button
	if new_game_btn:
		new_game_btn.pressed.connect(new_game)
	var save_game_btn = get_node_or_null("UI/SaveGameBtn") as Button
	if save_game_btn:
		save_game_btn.pressed.connect(save_game)
	var langhus_btn = get_node_or_null("UI/LanghusBtn") as Button
	if langhus_btn:
		langhus_btn.pressed.connect(open_langhus)

	if GameState.pending_action == "load_game":
		_update_loading(20, "Laster lagret spill...")
		print("World: Loading saved game...")
		await get_tree().process_frame
		GameState.pending_action = ""
		_load_saved_game()
	else:
		GameState.pending_action = ""
		_update_loading(20, "Genererer verden...")
		print("World: Starting world generation...")
		await get_tree().process_frame
		GameSession.start_new_game(world_grid)


func _show_loading_screen() -> void:
	loading_screen = loading_overlay_scene.instantiate()
	add_child(loading_screen)


var _loading_start_time: int = 0

func _update_loading(percent: float, status: String) -> void:
	if _loading_start_time == 0:
		_loading_start_time = Time.get_ticks_msec()
	var elapsed_ms = Time.get_ticks_msec() - _loading_start_time
	var elapsed_sec = elapsed_ms / 1000.0
	print("[Loading %.2fs] %d%% - %s" % [elapsed_sec, int(percent), status])
	if loading_screen:
		var bg = loading_screen.get_node_or_null("LoadingOverlay")
		if bg and bg.has_method("set_progress"):
			bg.set_progress(percent, status)


func _hide_loading_screen() -> void:
	var total_time = (Time.get_ticks_msec() - _loading_start_time) / 1000.0
	print("[Loading %.2fs] Complete!" % total_time)
	_loading_start_time = 0
	if loading_screen:
		var bg = loading_screen.get_node_or_null("LoadingOverlay")
		if bg and bg.has_method("fade_out"):
			bg.fade_out(0.5)
		else:
			loading_screen.queue_free()
		loading_screen = null


func _on_terrain_generated() -> void:
	_update_loading(40, "Bygger landskap...")
	print("World: Terrain generated, creating 3D mesh...")
	await get_tree().process_frame
	terrain_renderer.generate_terrain(Callable(self, "_update_loading"))
	_update_loading(85, "Oppdaterer ressursliste...")
	await get_tree().process_frame
	_setup_resource_display()
	_create_tile_marker()
	_create_langhus_marker()
	terrain_renderer.apply_season(GameState.season, false)
	_update_tick_label()
	_update_loading(95, "Ferdig!")
	await get_tree().create_timer(0.3).timeout
	_hide_loading_screen()
	var en_turn_btn = $UI/EnTurnBtn as Button
	if en_turn_btn:
		en_turn_btn.grab_focus()
	print("World: Ready!")


func _setup_resource_display() -> void:
	if not resource_list:
		return
	for child in resource_list.get_children():
		child.queue_free()
	var display_resources = [
		"soft_wood_log", "hard_wood_log", "hard_wood_planks",
		"bog_iron", "iron", "iron_nails",
		"wool_raw", "woven_cloth", "sail"
	]
	for resource_id in display_resources:
		var label = Label.new()
		label.text = "%s: %d" % [resource_id, GameState.get_resource(resource_id)]
		resource_list.add_child(label)
		resource_labels[resource_id] = label


func _on_turn_advanced(_tick_count: int, _season: int) -> void:
	_update_tick_label()
	_update_resource_display()
	if terrain_renderer and terrain_renderer.terrain_mesh_instance:
		terrain_renderer.apply_season(GameState.season, true)


func _advance_turn() -> void:
	if loading_screen and is_instance_valid(loading_screen):
		return
	if langhus_instance and langhus_instance.visible:
		return
	GameState.advance_turn()


func _update_tick_label() -> void:
	if not tick_label:
		return
	var season_names: Array[String] = ["Vinter", "Vår", "Sommer", "Høst"]
	var season_name: String = season_names[clampi(GameState.season, 0, 3)]
	var year: int = GameState.tick_count / 4 + 1
	tick_label.text = "%s, år %d (turn %d)" % [season_name, year, GameState.tick_count]


func _on_resources_changed(resource_id: String, amount: int) -> void:
	if resource_id in resource_labels:
		resource_labels[resource_id].text = "%s: %d" % [resource_id, amount]


func _update_resource_display() -> void:
	for resource_id in resource_labels:
		var amount = GameState.get_resource(resource_id)
		resource_labels[resource_id].text = "%s: %d" % [resource_id, amount]


func _create_tile_marker() -> void:
	tile_marker = MeshInstance3D.new()
	tile_marker.name = "TileMarker"
	var tile_size = world_grid.TILE_SIZE
	var plane = PlaneMesh.new()
	plane.size = Vector2(tile_size, tile_size)
	tile_marker.mesh = plane
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 1.0, 0.3, 0.4)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = true
	tile_marker.material_override = mat
	tile_marker.visible = false
	add_child(tile_marker)


func _create_langhus_marker() -> void:
	var old = get_node_or_null("LanghusMarker")
	if old:
		old.queue_free()
	var old_smoke = get_node_or_null("LanghusSmoke")
	if old_smoke:
		old_smoke.queue_free()
	var center = world_grid.get_start_center_tile()
	var tile_size = world_grid.TILE_SIZE
	var center_x = (center.x + 0.5) * tile_size
	var center_z = (center.y + 0.5) * tile_size
	var height = world_grid.get_height_at(center) + 0.5
	var node = longhouse_scene.instantiate() as Node3D
	node.name = "LanghusMarker"
	node.position = Vector3(center_x, height, center_z)
	node.scale = Vector3.ONE * (tile_size / 30.0)
	add_child(node)
	langhus_marker = node
	var smoke = smoke_scene.instantiate() as Node3D
	smoke.name = "LanghusSmoke"
	smoke.position = Vector3(center_x, height + 13.0, center_z)
	add_child(smoke)


func _process(_delta: float) -> void:
	if tile_marker:
		_update_tile_hover()


func _update_tile_hover() -> void:
	var camera = get_viewport().get_camera_3d()
	if not camera or not world_grid:
		return
	var mouse_pos = get_viewport().get_mouse_position()
	var from = camera.project_ray_origin(mouse_pos)
	var to = from + camera.project_ray_normal(mouse_pos) * 2000
	var space_state = get_world_3d().direct_space_state
	var query = PhysicsRayQueryParameters3D.create(from, to)
	var result = space_state.intersect_ray(query)
	if result:
		var hit_pos = result.position
		var tile_x = int(hit_pos.x / world_grid.TILE_SIZE)
		var tile_y = int(hit_pos.z / world_grid.TILE_SIZE)
		var tile_pos = Vector2i(tile_x, tile_y)
		if tile_x >= 0 and tile_x < world_grid.grid_size and tile_y >= 0 and tile_y < world_grid.grid_size:
			current_hover_tile = tile_pos
			var tile_size = world_grid.TILE_SIZE
			var center_x = (tile_x + 0.5) * tile_size
			var center_z = (tile_y + 0.5) * tile_size
			var height = world_grid.get_height_at(tile_pos) + 0.5
			tile_marker.position = Vector3(center_x, height, center_z)
			tile_marker.visible = true
			_show_tile_info(tile_pos)
		else:
			tile_marker.visible = false
			current_hover_tile = Vector2i(-1, -1)
	else:
		tile_marker.visible = false
		current_hover_tile = Vector2i(-1, -1)


func _input(event: InputEvent) -> void:
	if loading_screen and is_instance_valid(loading_screen):
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if current_hover_tile != Vector2i(-1, -1):
			_handle_tile_click(current_hover_tile)
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_ENTER:
				_advance_turn()
				get_viewport().set_input_as_handled()
				return
			KEY_KP_ENTER:
				_advance_turn()
				get_viewport().set_input_as_handled()
				return
			KEY_N:
				new_game()
			KEY_S:
				if event.ctrl_pressed:
					save_game()
			KEY_ESCAPE:
				if langhus_instance and langhus_instance.visible:
					close_langhus()
			KEY_L:
				if langhus_instance:
					close_langhus()
				else:
					open_langhus()


func _handle_tile_click(tile_pos: Vector2i) -> void:
	if tile_pos == world_grid.get_start_center_tile():
		open_langhus()
		return
	if tile_marker:
		var mat = tile_marker.material_override as StandardMaterial3D
		if mat:
			mat.albedo_color = Color(0.3, 1.0, 0.3, 0.6)
			await get_tree().create_timer(0.15).timeout
			mat.albedo_color = Color(1.0, 1.0, 0.3, 0.4)
	print("Clicked tile: (%d, %d)" % [tile_pos.x, tile_pos.y])


func _show_tile_info(pos: Vector2i) -> void:
	if not tile_info:
		return
	var terrain = world_grid.get_terrain_at(pos)
	var tile_type = Tiles.get_by_id(terrain)
	var height = world_grid.get_height_at(pos)
	var name_str = tile_type.Name if tile_type else terrain
	tile_info.text = "Tile (%d, %d)\nTerreng: %s\nHøyde: %.1fm" % [
		pos.x, pos.y,
		name_str,
		height
	]
	if building_info:
		building_info.text = ""


func open_langhus() -> void:
	if langhus_instance:
		return
	langhus_instance = langhus_scene.instantiate()
	langhus_instance.closed.connect(close_langhus)
	$UI.add_child(langhus_instance)
	if loading_screen and is_instance_valid(loading_screen) and loading_screen.visible:
		loading_screen.visible = false
		_loading_screen_hidden_for_langhus = true
	print("Langhus opened")


func close_langhus() -> void:
	if langhus_instance:
		langhus_instance.queue_free()
		langhus_instance = null
		if _loading_screen_hidden_for_langhus and loading_screen and is_instance_valid(loading_screen):
			loading_screen.visible = true
			_loading_screen_hidden_for_langhus = false
		var en_turn_btn = $UI/EnTurnBtn as Button
		if en_turn_btn:
			en_turn_btn.grab_focus()
		print("Langhus closed")


func new_game() -> void:
	print("World: Starting new game...")
	GameState.tick_count = 0
	GameState.season = 1  # Start in spring (Vår)
	_show_loading_screen()
	await get_tree().process_frame
	_update_loading(10, "Starter nytt spill...")
	terrain_renderer.clear_terrain()
	_clear_ships()
	_update_loading(30, "Genererer verden...")
	await get_tree().process_frame
	GameSession.start_new_game(world_grid)


func save_game() -> void:
	print("World: Saving game...")
	if SaveSystem.save_game(world_grid):
		print("World: Game saved successfully!")
	else:
		push_error("World: Failed to save game!")


func _load_saved_game() -> void:
	var save_data = SaveSystem.load_game()
	if save_data.is_empty():
		push_warning("World: No save data, generating new world")
		GameSession.start_new_game(world_grid)
		return
	_update_loading(30, "Gjenoppretter verden...")
	await get_tree().process_frame
	SaveSystem.apply_game_state(save_data)
	_update_loading(50, "Bygger kart...")
	await get_tree().process_frame
	SaveSystem.apply_world_data(world_grid, save_data)
	world_grid.terrain_generated.emit()


## Only call when starting a new game. AI ships that have spawned persist for the rest of the session.
func _clear_ships() -> void:
	GameState.clear_ai_players()
	for child in get_children():
		if child.name.begins_with("Ship_"):
			if child in _ship_movement_tweens:
				var t = _ship_movement_tweens[child]
				if t and is_instance_valid(t):
					t.kill()
				_ship_movement_tweens.erase(child)
			child.queue_free()


func _on_request_ship_spawn() -> void:
	if not world_grid:
		print("  -> No ship spawned (no world grid).")
		return
	var occupied = GameState.get_occupied_tile_positions()
	var tile_pos = world_grid.get_random_edge_deep_sea_tile(occupied)
	if tile_pos.x < 0 or tile_pos.y < 0:
		print("  -> No ship spawned (no valid edge tile).")
		return
	var rom = randi_range(2, 8)
	# Random propulsion: either sail or oars
	var use_sail: bool = randf() < 0.5
	var ship = ShipGenerator.create_ship_from_rom(rom, false, use_sail, not use_sail)
	_apply_random_ship_colors(ship)
	ship.name = "Ship_%d_%d" % [tile_pos.x, tile_pos.y]
	_position_ship_at_tile(ship, tile_pos)
	add_child(ship)
	GameState.register_ai_player_with_unit(ship, tile_pos)
	var prop_str: String = "seil" if use_sail else "årer"
	print("  -> Ship spawned at (%d, %d) (%s)" % [tile_pos.x, tile_pos.y, prop_str])


func _on_unit_moved(unit: Dictionary, old_tile_pos: Vector2i, new_tile_pos: Vector2i) -> void:
	var node = unit.get("node")
	if not node or not is_instance_valid(node):
		return
	
	# Signal sends (old_tile_pos, new_tile_pos). Ship moves from old to new.
	var from_pos = _tile_to_world_position(old_tile_pos)
	var to_pos = _tile_to_world_position(new_tile_pos)
	_animate_ship_movement(node as Node3D, from_pos, to_pos, 7.0)


func _tile_to_world_position(tile_pos: Vector2i) -> Vector3:
	var tile_size = world_grid.TILE_SIZE
	var center_x = (tile_pos.x + 0.5) * tile_size
	var center_z = (tile_pos.y + 0.5) * tile_size
	var y = 0.0  # Water surface
	return Vector3(center_x, y, center_z)


func _position_ship_at_tile(ship_node: Node3D, tile_pos: Vector2i) -> void:
	ship_node.position = _tile_to_world_position(tile_pos)


## Animate ship movement: first turn to face movement direction (~2 s), then move straight to destination.
## Ship does not spin while moving; it stops in the same heading it sailed.
const SHIP_TURN_DURATION := 2.0
const SHIP_MOVE_DURATION := 5.0

func _animate_ship_movement(ship: Node3D, from_pos: Vector3, to_pos: Vector3, _duration: float = 7.0) -> void:
	if not ship or not is_instance_valid(ship):
		return
	
	var direction = (to_pos - from_pos)
	var distance = direction.length()
	if distance < 0.01:
		return
	
	# Kill any existing movement tween on this ship (prevents position conflicts if turn advanced quickly)
	if ship in _ship_movement_tweens:
		var old_tween = _ship_movement_tweens[ship]
		if old_tween and is_instance_valid(old_tween):
			old_tween.kill()
		_ship_movement_tweens.erase(ship)
	
	direction = direction.normalized()
	# Ship mesh: Bow = +X (ship_curve_data.gd). Godot Y-up: +X right, +Z back; rotation.y gives +X = (cos θ, 0, -sin θ).
	# So we need θ = atan2(-direction.z, direction.x) so +X points at (dx, dz). Works for all 360° including diagonals.
	var target_rotation_y = atan2(-direction.z, direction.x)
	
	# Snap ship to start position first (ensures path visual and ship align)
	ship.position = from_pos
	
	# Path visual: use from_pos directly so line goes from ship to destination (tile centers)
	var path_visual = _create_movement_path_visual(from_pos, to_pos)
	ship.get_parent().add_child(path_visual)
	call_deferred("_set_path_visual_positions", path_visual, from_pos, to_pos)
	
	# Stern wake (kjølvann) only when moving forward, not during turn-in-place
	var current_rotation = ship.rotation.y
	var rotation_diff = fmod(target_rotation_y - current_rotation + PI, TAU) - PI
	var final_rotation_y = current_rotation + rotation_diff
	
	var tween = create_tween()
	_ship_movement_tweens[ship] = tween
	# Phase 1: turn in place to face movement direction (no wake)
	tween.tween_property(ship, "rotation:y", final_rotation_y, SHIP_TURN_DURATION)
	tween.tween_callback(_snap_ship_heading.bind(ship, target_rotation_y))
	tween.tween_callback(_show_ship_stern_wake.bind(ship))
	# Phase 2: move straight forward; show wake only during this phase
	tween.tween_property(ship, "position", to_pos, SHIP_MOVE_DURATION)
	
	tween.finished.connect(_on_ship_movement_finished.bind(ship, path_visual))


func _show_ship_stern_wake(ship: Node3D) -> void:
	if is_instance_valid(ship):
		var stern_wake = ship.get_node_or_null("SternWake")
		if stern_wake:
			stern_wake.visible = true


func _snap_ship_heading(ship: Node3D, heading_y: float) -> void:
	if is_instance_valid(ship):
		ship.rotation.y = heading_y


func _on_ship_movement_finished(ship: Node3D, path_visual: Node) -> void:
	if ship in _ship_movement_tweens:
		_ship_movement_tweens.erase(ship)
	if is_instance_valid(ship):
		var stern_wake = ship.get_node_or_null("SternWake")
		if stern_wake:
			stern_wake.visible = false
	if is_instance_valid(path_visual):
		path_visual.queue_free()


func _set_path_visual_positions(path_visual: Node, from_pos: Vector3, to_pos: Vector3) -> void:
	if not is_instance_valid(path_visual) or not path_visual.is_inside_tree():
		return
	var direction = (to_pos - from_pos).normalized()
	var mid = (from_pos + to_pos) * 0.5
	# Line: set global position and rotation so path matches tile grid
	var line = path_visual.get_node_or_null("Line")
	if line:
		line.global_position = mid
		line.rotation.y = atan2(direction.z, direction.x)
	# Arrow: at destination, pointing in movement direction
	var arrow = path_visual.get_node_or_null("Arrow")
	if arrow:
		arrow.global_transform = Transform3D(Basis.looking_at(direction, Vector3.UP), to_pos)


func _create_movement_path_visual(from_pos: Vector3, to_pos: Vector3) -> Node3D:
	var root = Node3D.new()
	root.name = "MovementPathVisual"
	var direction = (to_pos - from_pos).normalized()
	var distance = from_pos.distance_to(to_pos)
	var mid = (from_pos + to_pos) * 0.5
	var line_mat = StandardMaterial3D.new()
	line_mat.albedo_color = Color(1.0, 0.2, 0.1)
	line_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	line_mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	var line_width := 0.4
	var line_mesh = BoxMesh.new()
	line_mesh.size = Vector3(distance, line_width, line_width)
	var line_mi = MeshInstance3D.new()
	line_mi.name = "Line"
	line_mi.mesh = line_mesh
	line_mi.material_override = line_mat
	line_mi.position = mid
	line_mi.rotation.y = atan2(direction.z, direction.x)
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


## Same as ship_test: surface 2 = bordgang (top strake), surface 4 = stavn-pynt (bow+stern). Random from TOP_STRAKE_COLORS.
func _apply_random_ship_colors(ship: Node3D) -> void:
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
