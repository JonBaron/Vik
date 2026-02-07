extends Node3D
## Main game controller

# Preload scripts with class_name to ensure they're available
const ShipNameGeneratorScript = preload("res://scripts/ship/ship_name_generator.gd")

var world_grid: WorldGrid
var terrain_renderer: TerrainRenderer
var tick_label: Label
var resource_list: VBoxContainer
var tile_info: Label
var building_info: Label

var resource_labels: Dictionary = {}

# Tile hover marker
var tile_marker: MeshInstance3D
var current_hover_tile: Vector2i = Vector2i(-1, -1)

# Ship builder
var ship_builder_scene = preload("res://scenes/ship_builder.tscn")
var ship_builder_instance: Control = null

# Langhus overlay
var langhus_scene = preload("res://scenes/langhus.tscn")
var langhus_instance: Control = null
var _loading_screen_hidden_for_langhus: bool = false

# Loading screen
var loading_screen_scene = preload("res://scenes/loading_screen.tscn")
var loading_screen: CanvasLayer = null

# Built ships
var ships: Array[Dictionary] = []


func _ready() -> void:
	# Show loading screen first
	_show_loading_screen()
	await get_tree().process_frame
	_update_loading(10, "Initialiserer...")
	
	# Get node references safely
	world_grid = $WorldGrid as WorldGrid
	terrain_renderer = $TerrainRenderer as TerrainRenderer
	
	# UI references
	tick_label = $UI/ResourcePanel/VBoxContainer/TickLabel
	resource_list = $UI/ResourcePanel/VBoxContainer/ResourceList
	tile_info = $UI/InfoPanel/VBoxContainer/TileInfo
	building_info = $UI/InfoPanel/VBoxContainer/BuildingInfo
	
	if not world_grid:
		push_error("Main: WorldGrid not found!")
		return
	
	if not terrain_renderer:
		push_error("Main: TerrainRenderer not found!")
		return
	
	# Connect signals
	GameState.tick_processed.connect(_on_tick_processed)
	GameState.resources_changed.connect(_on_resources_changed)
	world_grid.terrain_generated.connect(_on_terrain_generated)
	
	# Connect ship builder button
	var ship_btn = $UI/ShipBuilderBtn as Button
	if ship_btn:
		ship_btn.pressed.connect(open_ship_builder)
	
	# Connect new game button
	var new_game_btn = $UI/NewGameBtn as Button
	if new_game_btn:
		new_game_btn.pressed.connect(new_game)
	
	# Connect save game button
	var save_game_btn = $UI/SaveGameBtn as Button
	if save_game_btn:
		save_game_btn.pressed.connect(save_game)
	
	# Connect ship test scene button
	var ship_test_btn = $UI/ShipTestBtn as Button
	if ship_test_btn:
		ship_test_btn.pressed.connect(_open_ship_test_scene)
	
	# Connect random ship button
	var random_ship_btn = $UI/RandomShipBtn as Button
	if random_ship_btn:
		random_ship_btn.pressed.connect(_spawn_random_ship)
	
	# Connect Langhus button
	var langhus_btn = $UI/LanghusBtn as Button
	if langhus_btn:
		langhus_btn.pressed.connect(open_langhus)
	
	# Check for existing save game
	if SaveSystem.save_exists():
		_update_loading(20, "Laster lagret spill...")
		print("Main: Loading saved game...")
		await get_tree().process_frame
		_load_saved_game()
	else:
		# No save exists - show "New Game" prompt
		_update_loading(0, "")
		_show_new_game_prompt()
		return  # Don't continue - wait for user to click New Game


func _show_loading_screen() -> void:
	loading_screen = loading_screen_scene.instantiate()
	add_child(loading_screen)
	var loading_script_node = loading_screen.get_node_or_null("LoadingScreen")
	if loading_script_node and loading_script_node.has_signal("langhus_requested"):
		loading_script_node.langhus_requested.connect(open_langhus)


var _loading_start_time: int = 0

func _update_loading(percent: float, status: String) -> void:
	if _loading_start_time == 0:
		_loading_start_time = Time.get_ticks_msec()
	
	var elapsed_ms = Time.get_ticks_msec() - _loading_start_time
	var elapsed_sec = elapsed_ms / 1000.0
	print("[Loading %.2fs] %d%% - %s" % [elapsed_sec, int(percent), status])
	
	if loading_screen:
		var bg = loading_screen.get_node_or_null("LoadingScreen")
		if bg and bg.has_method("set_progress"):
			bg.set_progress(percent, status)


func _hide_loading_screen() -> void:
	var total_time = (Time.get_ticks_msec() - _loading_start_time) / 1000.0
	print("[Loading %.2fs] Complete!" % total_time)
	_loading_start_time = 0  # Reset for next loading
	
	if loading_screen:
		var bg = loading_screen.get_node_or_null("LoadingScreen")
		if bg and bg.has_method("fade_out"):
			bg.fade_out(0.5)
		else:
			loading_screen.queue_free()
		loading_screen = null


func _on_terrain_generated() -> void:
	_update_loading(40, "Bygger landskap...")
	print("Main: Terrain generated, creating 3D mesh...")
	
	# Allow UI to update; pass progress callback for detailed loading text
	await get_tree().process_frame
	terrain_renderer.generate_terrain(Callable(self, "_update_loading"))
	
	_update_loading(55, "Plasserer bygninger...")
	await get_tree().process_frame
	_place_starting_buildings()
	
	_update_loading(85, "Oppdaterer ressursliste...")
	await get_tree().process_frame
	_setup_resource_display()
	_create_tile_marker()
	
	_update_loading(95, "Ferdig!")
	await get_tree().create_timer(0.3).timeout
	
	_hide_loading_screen()
	print("Main: Ready!")


func _place_starting_buildings() -> void:
	# Find suitable tiles for starting buildings
	var grid_size = world_grid.GRID_SIZE
	var placed_forest = false
	var placed_bog = false
	var placed_meadow = false
	
	for x in range(grid_size):
		for y in range(grid_size):
			if placed_forest and placed_bog and placed_meadow:
				break
			
			var terrain = world_grid.get_terrain_at(Vector2i(x, y))
			var pos = Vector2i(x, y)
			
			match terrain:
				"hard_wood_forest", "soft_wood_forest", "mixed_forest":
					if not placed_forest:
						if world_grid.place_building(pos, "forest_camp", 2):
							print("Main: Placed forest_camp at (%d, %d)" % [x, y])
							placed_forest = true
				"bog":
					if not placed_bog:
						if world_grid.place_building(pos, "bog_iron_pit", 1):
							print("Main: Placed bog_iron_pit at (%d, %d)" % [x, y])
							placed_bog = true
				"meadow":
					if not placed_meadow:
						if world_grid.place_building(pos, "sheep_pasture", 1):
							print("Main: Placed sheep_pasture at (%d, %d)" % [x, y])
							placed_meadow = true


func _setup_resource_display() -> void:
	if not resource_list:
		return
	
	# Clear existing
	for child in resource_list.get_children():
		child.queue_free()
	
	# Add labels for key resources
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


func _on_tick_processed(tick_number: int) -> void:
	if tick_label:
		tick_label.text = "Tick: %d (x%.1f)" % [tick_number, GameState.tick_speed]
		if GameState.is_paused:
			tick_label.text += " [PAUSED]"
	
	_update_resource_display()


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
	
	# Create a flat quad mesh for the marker
	var tile_size = world_grid.TILE_SIZE
	
	# Create a simple plane mesh for the tile marker
	var plane = PlaneMesh.new()
	plane.size = Vector2(tile_size, tile_size)
	tile_marker.mesh = plane
	
	# Create transparent highlight material
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 1.0, 0.3, 0.4)  # Yellow-ish highlight
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = true  # Always visible on top
	tile_marker.material_override = mat
	
	# Start hidden
	tile_marker.visible = false
	add_child(tile_marker)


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
		
		# Check if valid tile
		if tile_x >= 0 and tile_x < world_grid.GRID_SIZE and tile_y >= 0 and tile_y < world_grid.GRID_SIZE:
			current_hover_tile = tile_pos
			
			# Position marker at tile center, slightly above terrain
			var tile_size = world_grid.TILE_SIZE
			var center_x = (tile_x + 0.5) * tile_size
			var center_z = (tile_y + 0.5) * tile_size
			var height = world_grid.get_height_at(tile_pos) + 0.5  # Slightly above
			
			tile_marker.position = Vector3(center_x, height, center_z)
			tile_marker.visible = true
			
			# Update info display while hovering
			_show_tile_info(tile_pos)
		else:
			tile_marker.visible = false
			current_hover_tile = Vector2i(-1, -1)
	else:
		tile_marker.visible = false
		current_hover_tile = Vector2i(-1, -1)


func _input(event: InputEvent) -> void:
	# When loading screen is visible (e.g. "New Game" prompt), do not handle input here
	# so that loading screen buttons receive clicks and key events.
	if loading_screen and is_instance_valid(loading_screen):
		return
	
	# Handle tile clicking
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if current_hover_tile != Vector2i(-1, -1) and not ship_builder_instance:
			_handle_tile_click(current_hover_tile)
	
	# Keyboard shortcuts
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_B:
				if ship_builder_instance:
					close_ship_builder()
				else:
					open_ship_builder()
			KEY_N:
				if not ship_builder_instance:
					new_game()
			KEY_S:
				if event.ctrl_pressed:
					save_game()
			KEY_ESCAPE:
				if langhus_instance and langhus_instance.visible:
					close_langhus()
				elif ship_builder_instance:
					close_ship_builder()
			KEY_F5:
				_open_ship_test_scene()
			KEY_L:
				if langhus_instance:
					close_langhus()
				else:
					open_langhus()


func _handle_tile_click(tile_pos: Vector2i) -> void:
	# Flash the marker to indicate click
	if tile_marker:
		var mat = tile_marker.material_override as StandardMaterial3D
		if mat:
			mat.albedo_color = Color(0.3, 1.0, 0.3, 0.6)  # Green flash
			# Reset color after short delay
			await get_tree().create_timer(0.15).timeout
			mat.albedo_color = Color(1.0, 1.0, 0.3, 0.4)  # Back to yellow
	
	print("Clicked tile: (%d, %d)" % [tile_pos.x, tile_pos.y])


func _show_tile_info(pos: Vector2i) -> void:
	if not tile_info or not building_info:
		return
	
	var terrain = world_grid.get_terrain_at(pos)
	var terrain_data = GameData.get_terrain(terrain)
	var height = world_grid.get_height_at(pos)
	
	tile_info.text = "Tile (%d, %d)\nTerreng: %s\nHøyde: %.1fm" % [
		pos.x, pos.y,
		terrain_data.get("name", terrain),
		height
	]
	
	var building = world_grid.get_building_at(pos)
	if building:
		var building_data = GameData.get_building(building.id)
		building_info.text = "Bygning: %s\nArbeidere: %d" % [
			building_data.get("name", building.id),
			building.get("workers", 0)
		]
	else:
		var allowed = GameData.get_allowed_buildings(terrain)
		if allowed:
			building_info.text = "Kan bygge: %s" % [", ".join(allowed.slice(0, 3))]
		else:
			building_info.text = "Kan ikke bygge her"


func _open_ship_test_scene() -> void:
	get_tree().change_scene_to_file("res://scenes/ship_test.tscn")


func _spawn_random_ship() -> void:
	if not world_grid:
		push_warning("Ingen verdensgrid – start et spill først.")
		return
	var occupied = _get_occupied_ship_tiles()
	var water_tile = _find_water_tile(occupied)
	if water_tile == Vector2i(-1, -1):
		push_warning("Fant ingen vann-tile. Kan ikke plassere skip.")
		return
	# Random rib count (e.g. 5–18 spant)
	var rib_count = randi_range(5, 18)
	var dims = ShipGenerator.get_ship_dimensions(rib_count)
	var length = dims.length
	var beam = dims.beam
	var ship_name = ShipNameGeneratorScript.get_unique_name()
	var ship_node = ShipGenerator.create_ship(length, beam, rib_count, false, false)
	ship_node.name = ship_name
	_apply_random_top_strake_to_ship(ship_node)
	var tile_size = world_grid.TILE_SIZE
	var world_x = (water_tile.x + 0.5) * tile_size
	var world_z = (water_tile.y + 0.5) * tile_size
	var water_level = 0.1
	var motion_node = ShipMotion.new()
	motion_node.name = "Ship_" + ship_name
	motion_node.set_ship_size(rib_count)
	motion_node.position = Vector3(world_x, water_level, world_z)
	motion_node.rotation.y = randf() * TAU
	motion_node.add_child(ship_node)
	add_child(motion_node)
	print("Tilfeldig skip '%s' (%d spant, %.1fm) plassert på sjøen ved tile (%d, %d)" % [ship_name, rib_count, length, water_tile.x, water_tile.y])


# Ship Builder functions

func open_ship_builder() -> void:
	if ship_builder_instance:
		return  # Already open
	
	ship_builder_instance = ship_builder_scene.instantiate()
	ship_builder_instance.ship_built.connect(_on_ship_built)
	
	# Connect close button (absolute positioning layout)
	var close_btn = ship_builder_instance.get_node_or_null("CenterContainer/MainPanel/CloseButton")
	if close_btn:
		close_btn.pressed.connect(close_ship_builder)
	
	# Also allow clicking modal overlay to close
	var overlay = ship_builder_instance.get_node_or_null("ModalOverlay")
	if overlay:
		overlay.gui_input.connect(_on_modal_overlay_input)
	
	$UI.add_child(ship_builder_instance)
	print("Ship builder opened")


func open_langhus() -> void:
	if not langhus_instance:
		langhus_instance = langhus_scene.instantiate()
		langhus_instance.set_anchors_preset(Control.PRESET_FULL_RECT)
		langhus_instance.anchor_left = 0.1
		langhus_instance.anchor_top = 0.1
		langhus_instance.anchor_right = 0.9
		langhus_instance.anchor_bottom = 0.9
		langhus_instance.offset_left = 0.0
		langhus_instance.offset_top = 0.0
		langhus_instance.offset_right = 0.0
		langhus_instance.offset_bottom = 0.0
		langhus_instance.grow_horizontal = Control.GROW_DIRECTION_BOTH
		langhus_instance.grow_vertical = Control.GROW_DIRECTION_BOTH
		$UI.add_child(langhus_instance)
	var close_btn = langhus_instance.get_node_or_null("CenterContainer/Artboard/CloseButton")
	if close_btn and not close_btn.pressed.is_connected(close_langhus):
		close_btn.pressed.connect(close_langhus)
	# If we're on the loading screen, hide it so the Langhus overlay is visible
	if loading_screen and is_instance_valid(loading_screen) and loading_screen.visible:
		loading_screen.visible = false
		_loading_screen_hidden_for_langhus = true
	langhus_instance.visible = true
	print("Langhus opened")


func close_langhus() -> void:
	if langhus_instance:
		langhus_instance.visible = false
		if _loading_screen_hidden_for_langhus and loading_screen and is_instance_valid(loading_screen):
			loading_screen.visible = true
			_loading_screen_hidden_for_langhus = false
		print("Langhus closed")


func close_ship_builder() -> void:
	if ship_builder_instance:
		ship_builder_instance.queue_free()
		ship_builder_instance = null
		print("Ship builder closed")


func _on_modal_overlay_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		close_ship_builder()


func _on_ship_built(ship_data: Dictionary) -> void:
	ships.append(ship_data)
	print("New ship added: %s" % ship_data.name)
	
	# Create 3D ship and place it on water
	_place_ship_on_water(ship_data)
	
	close_ship_builder()


func _place_ship_on_water(ship_data: Dictionary) -> void:
	# Find a deep sea tile for the ship (not already occupied)
	var occupied = _get_occupied_ship_tiles()
	var water_tile = _find_water_tile(occupied)
	if water_tile == Vector2i(-1, -1):
		push_warning("No water tile found to place ship!")
		return
	
	# Get unique Norse name for this ship
	var ship_name = ShipNameGeneratorScript.get_unique_name()
	
	# Create 3D ship using ShipGenerator
	var rib_count = ship_data.get("ribs", 5)
	var ship_node = ShipGenerator.create_ship(
		ship_data.length, 
		ship_data.beam, 
		rib_count,
		false,  # show_debug_curves
		false   # curves_only - show 3D mesh
	)
	ship_node.name = ship_name
	_apply_random_top_strake_to_ship(ship_node)
	
	# Calculate world position (center of tile, at water level)
	var tile_size = world_grid.TILE_SIZE
	var world_x = (water_tile.x + 0.5) * tile_size
	var world_z = (water_tile.y + 0.5) * tile_size
	var water_level = 0.1  # Slightly above water surface
	
	ship_node.position = Vector3(world_x, water_level, world_z)
	
	# Random rotation for variety
	ship_node.rotation.y = randf() * TAU
	
	# Add bobbing/swaying animation
	# We need to wrap the ship in a ShipMotion node
	var motion_node = ShipMotion.new()
	motion_node.name = "Ship_" + ship_name
	motion_node.set_ship_size(rib_count)
	motion_node.position = ship_node.position
	motion_node.rotation = ship_node.rotation
	
	# Reset ship_node position since motion_node will handle it
	ship_node.position = Vector3.ZERO
	ship_node.rotation.y = 0
	
	motion_node.add_child(ship_node)
	add_child(motion_node)
	
	var oar_pairs = max(1, rib_count - 1)
	var oar_count = oar_pairs * 2
	print("Bygget skip '%s' (%s) med %d årer med mast ved tile (%d, %d)" % [ship_name, ship_data.name, oar_count, water_tile.x, water_tile.y])


func _apply_random_top_strake_to_ship(ship_node: Node3D) -> void:
	var hull = ship_node.get_node_or_null("Hull/UnifiedHull") as MeshInstance3D
	if hull:
		var paint_color = ShipMaterials.get_random_top_strake_color()
		var paint_mat = ShipMaterials.top_strake_paint(paint_color)
		hull.set_surface_override_material(2, paint_mat)   # Top strake (bordgang)
		hull.set_surface_override_material(4, paint_mat)    # Stem ornaments (stavn-pynt, forut + akter)


func _get_occupied_ship_tiles() -> Array[Vector2i]:
	# Tiles that already have a ship (so we don't place two on the same tile)
	var tile_size = world_grid.TILE_SIZE
	var occupied: Array[Vector2i] = []
	for child in get_children():
		if child.name.begins_with("Ship_"):
			var pos = child.global_position
			occupied.append(Vector2i(int(pos.x / tile_size), int(pos.z / tile_size)))
	return occupied


func _find_water_tile(excluded_tiles: Array[Vector2i] = []) -> Vector2i:
	# Find a deep sea or shallow water tile, excluding tiles that already have a ship
	var grid_size = world_grid.GRID_SIZE
	var water_tiles: Array[Vector2i] = []
	var deep_water_tiles: Array[Vector2i] = []
	
	for x in range(grid_size):
		for y in range(grid_size):
			var tile = Vector2i(x, y)
			if tile in excluded_tiles:
				continue
			var terrain = world_grid.get_terrain_at(tile)
			if terrain == "deep_sea":
				deep_water_tiles.append(tile)
			elif terrain == "shallow_water" or terrain == "coastal_water":
				water_tiles.append(tile)
	
	# Prefer deep water, then any water
	if deep_water_tiles.size() > 0:
		return deep_water_tiles[randi() % deep_water_tiles.size()]
	elif water_tiles.size() > 0:
		return water_tiles[randi() % water_tiles.size()]
	
	return Vector2i(-1, -1)


## Spawn test ships with 2-30 ribs in a row along Y=30 - one ship per tile
func _spawn_all_ships_for_testing() -> void:
	print("Main: Spawning test ships (2-30 ribs)...")
	
	var tile_size = world_grid.TILE_SIZE  # 32m per tile
	var y_tile = 30  # Fixed Y position (tile coordinate)
	var water_level = 0.1
	
	# Generate ships from 2 to 30 spant (ribs) - one per tile
	# Uses historically accurate dimensions based on Oseberg and Gokstad
	var ship_count = 0
	for rib_count in range(5, 25):
		# Calculate historically accurate dimensions
		var dims = ShipGenerator.get_ship_dimensions(rib_count)
		var length = dims.length
		var beam = dims.beam
		var oar_pairs = dims.get("oar_pairs", 0)
		var rowers = dims.get("rowers", 0)
		var deck_crew = dims.get("deck_crew", 0)
		var total_crew = dims.get("total_crew", 0)
		var strake_count = ShipDesignParams.calculate_strake_count(rib_count)
		
		# One ship per tile - tile X = ship_count, centered in tile
		var x_tile = ship_count
		var world_x = (x_tile + 0.5) * tile_size  # Center of tile
		var world_z = (y_tile + 0.5) * tile_size  # Center of tile
		
		# Get unique Norse name for this ship
		var ship_name = ShipNameGeneratorScript.get_unique_name()
		
		# Create ship using ShipGenerator
		var ship_node = ShipGenerator.create_ship(length, beam, rib_count, false, false)
		ship_node.name = ship_name
		_apply_random_top_strake_to_ship(ship_node)
		
		# Create motion node for bobbing
		var motion_node = ShipMotion.new()
		motion_node.name = "Ship_" + ship_name
		motion_node.set_ship_size(rib_count)
		motion_node.position = Vector3(world_x, water_level, world_z)
		# Rotate each ship 30 degrees more than the previous to avoid overlap
		motion_node.rotation.y = PI + deg_to_rad(30 * ship_count)
		
		motion_node.add_child(ship_node)
		add_child(motion_node)
		
		ship_count += 1
		
		var mast_height_m = length * 0.48 if rib_count >= 5 else 0.0  # 20% taller
		var mast_str = "mast %.1fm" % mast_height_m if rib_count >= 5 else "—"
		print("  %s: %d spant, %d bordganger | %.1fm x %.1fm | %d årepar (%d roere, %d dekksmann, %d mann totalt) | %s | tile (%d, %d)" % [
			ship_name, rib_count, strake_count, length, beam, oar_pairs, rowers, deck_crew, total_crew, mast_str, x_tile, y_tile
		])
	
	print("Main: Spawned %d test ships (2-30 ribs)" % ship_count)


func _find_southern_water_tiles() -> Array[Vector2i]:
	var grid_size = world_grid.GRID_SIZE
	var water_tiles: Array[Vector2i] = []
	
	# Search from south (high Y) going north, find water tiles
	for y in range(grid_size - 1, -1, -1):
		for x in range(grid_size):
			var terrain = world_grid.get_terrain_at(Vector2i(x, y))
			if terrain in ["deep_sea", "shallow_water", "coastal_water"]:
				water_tiles.append(Vector2i(x, y))
		
		# Once we have enough tiles, stop
		if water_tiles.size() >= 15:
			break
	
	# Sort by X to spread ships out
	water_tiles.sort_custom(func(a, b): return a.x < b.x)
	
	return water_tiles


func _spawn_ship_at_tile(ship_def: Dictionary, tile_pos: Vector2i) -> void:
	var dims = ship_def.get("dimensions", {})
	var length = dims.get("length_m", 5.0)
	var beam = dims.get("breadth_m", 2.0)
	var hull_params = ship_def.get("hull", {})
	var strake_count = hull_params.get("strake_count", 5)
	var rib_count = strake_count  # Use strake count as rib count
	
	# Create the 3D ship using ShipGenerator
	var ship_node = ShipGenerator.create_ship(length, beam, rib_count, false, false)
	ship_node.name = "TestShip_" + ship_def.get("id", "unknown")
	_apply_random_top_strake_to_ship(ship_node)
	
	# Calculate world position
	var tile_size = world_grid.TILE_SIZE
	var world_x = (tile_pos.x + 0.5) * tile_size
	var world_z = (tile_pos.y + 0.5) * tile_size
	var water_level = 0.1
	
	# Create motion node for bobbing animation
	var motion_node = ShipMotion.new()
	motion_node.name = "ShipMotion_" + ship_def.get("id", "unknown")
	motion_node.set_ship_size(rib_count)
	motion_node.position = Vector3(world_x, water_level, world_z)
	
	# Face ships toward "camera" (north) for testing
	motion_node.rotation.y = PI  # Face north
	
	motion_node.add_child(ship_node)
	add_child(motion_node)
	
	var oar_pairs = max(1, rib_count - 1)
	print("  %s: %d spant, %d årer [mast]" % [ship_def.get("name", "?"), rib_count, oar_pairs * 2])


# Game management

func new_game() -> void:
	print("Main: Starting new game...")
	
	# Show loading screen
	_show_loading_screen()
	await get_tree().process_frame
	_update_loading(10, "Starter nytt spill...")
	
	# Clear existing terrain mesh
	terrain_renderer.clear_terrain()
	
	# Clear any existing ships and reset ship names
	_clear_ships()
	ShipNameGeneratorScript.reset()
	
	_update_loading(30, "Genererer verden...")
	await get_tree().process_frame
	
	# Generate new world with new random seed
	world_grid.generate_world()
	
	# The rest happens in _on_terrain_generated callback


func save_game() -> void:
	print("Main: Saving game...")
	if SaveSystem.save_game(world_grid):
		print("Main: Game saved successfully!")
	else:
		push_error("Main: Failed to save game!")


func _load_saved_game() -> void:
	var save_data = SaveSystem.load_game()
	if save_data.is_empty():
		push_warning("Main: No save data, generating new world")
		world_grid.generate_world()
		return
	
	_update_loading(30, "Gjenoppretter verden...")
	await get_tree().process_frame
	
	# Apply game state
	SaveSystem.apply_game_state(save_data)
	
	_update_loading(50, "Bygger kart...")
	await get_tree().process_frame
	
	# Apply world data (terrain, heights, buildings)
	SaveSystem.apply_world_data(world_grid, save_data)
	
	# Emit signal to trigger terrain rendering
	world_grid.terrain_generated.emit()


func _show_new_game_prompt() -> void:
	# Update loading screen to show "New Game" button instead of progress
	if loading_screen:
		var bg = loading_screen.get_node_or_null("LoadingScreen")
		if bg and bg.has_method("show_new_game_prompt"):
			# Connect signal for when user clicks "New Game"
			if bg.has_signal("new_game_requested"):
				bg.new_game_requested.connect(_on_new_game_from_loading)
			bg.show_new_game_prompt()
		else:
			# Fallback - just hide loading and let UI buttons handle it
			_hide_loading_screen()


func _on_new_game_from_loading() -> void:
	# Called when user clicks "New Game" from loading screen
	_update_loading(20, "Genererer verden (terreng, fjorder, øy)...")
	print("Main: Starting world generation...")
	await get_tree().process_frame
	world_grid.generate_world()


func _clear_ships() -> void:
	# Remove all spawned ships
	for child in get_children():
		if child.name.begins_with("ShipMotion"):
			child.queue_free()
