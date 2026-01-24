extends Node3D
## Main game controller

@onready var world_grid: WorldGrid = $WorldGrid
@onready var terrain_renderer: TerrainRenderer = $TerrainRenderer
@onready var tick_label: Label = $UI/ResourcePanel/VBoxContainer/TickLabel
@onready var resource_list: VBoxContainer = $UI/ResourcePanel/VBoxContainer/ResourceList
@onready var tile_info: Label = $UI/InfoPanel/VBoxContainer/TileInfo
@onready var building_info: Label = $UI/InfoPanel/VBoxContainer/BuildingInfo

var resource_labels: Dictionary = {}


func _ready() -> void:
	# Connect signals
	GameState.tick_processed.connect(_on_tick_processed)
	GameState.resources_changed.connect(_on_resources_changed)
	world_grid.terrain_generated.connect(_on_terrain_generated)
	
	# Generate world
	world_grid.generate_world()
	
	# Setup resource display
	_setup_resource_display()


func _on_terrain_generated() -> void:
	terrain_renderer.generate_terrain()
	
	# Place some starting buildings for testing
	_place_starting_buildings()


func _place_starting_buildings() -> void:
	# Find suitable tiles for starting buildings
	var grid_size = world_grid.GRID_SIZE
	
	for x in range(grid_size):
		for y in range(grid_size):
			var terrain = world_grid.get_terrain_at(Vector2i(x, y))
			var pos = Vector2i(x, y)
			
			# Place one of each tier 1 building type
			match terrain:
				"hard_wood_forest":
					if not _has_building_type("forest_camp"):
						world_grid.place_building(pos, "forest_camp", 2)
				"bog":
					if not _has_building_type("bog_iron_pit"):
						world_grid.place_building(pos, "bog_iron_pit", 1)
				"meadow":
					if not _has_building_type("sheep_pasture"):
						world_grid.place_building(pos, "sheep_pasture", 1)


func _has_building_type(building_id: String) -> bool:
	for pos in world_grid.buildings:
		if world_grid.buildings[pos].id == building_id:
			return true
	return false


func _setup_resource_display() -> void:
	# Clear existing
	for child in resource_list.get_children():
		child.queue_free()
	
	# Add labels for key resources
	var display_resources = [
		"soft_wood_log", "hard_wood_log", "hard_wood_planks",
		"bog_iron", "iron", "iron_nails",
		"wool_raw", "wool_yarn", "woven_cloth", "sail"
	]
	
	for resource_id in display_resources:
		var label = Label.new()
		label.text = "%s: %d" % [resource_id, GameState.get_resource(resource_id)]
		resource_list.add_child(label)
		resource_labels[resource_id] = label


func _on_tick_processed(tick_number: int) -> void:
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
