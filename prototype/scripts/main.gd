extends Node3D
## Main game controller

var world_grid: WorldGrid
var terrain_renderer: TerrainRenderer
var tick_label: Label
var resource_list: VBoxContainer
var tile_info: Label
var building_info: Label

var resource_labels: Dictionary = {}


func _ready() -> void:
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
	
	print("Main: Starting world generation...")
	
	# Generate world with a delay to ensure everything is ready
	await get_tree().process_frame
	world_grid.generate_world()
	
	# Setup resource display
	_setup_resource_display()
	
	print("Main: Ready!")


func _on_terrain_generated() -> void:
	print("Main: Terrain generated, creating 3D mesh...")
	terrain_renderer.generate_terrain()
	
	# Place some starting buildings for testing
	_place_starting_buildings()
	print("Main: 3D terrain ready!")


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


func _input(event: InputEvent) -> void:
	# Handle tile clicking
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_handle_tile_click(event.position)


func _handle_tile_click(screen_pos: Vector2) -> void:
	var camera = get_viewport().get_camera_3d()
	if not camera:
		return
	
	var from = camera.project_ray_origin(screen_pos)
	var to = from + camera.project_ray_normal(screen_pos) * 2000
	
	var space_state = get_world_3d().direct_space_state
	var query = PhysicsRayQueryParameters3D.create(from, to)
	var result = space_state.intersect_ray(query)
	
	if result:
		var hit_pos = result.position
		var tile_x = int(hit_pos.x / world_grid.TILE_SIZE)
		var tile_y = int(hit_pos.z / world_grid.TILE_SIZE)
		
		_show_tile_info(Vector2i(tile_x, tile_y))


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
