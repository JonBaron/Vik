extends Node
## Autoload: Global game state management

signal tick_processed(tick_number: int)
signal turn_advanced(tick_count: int, season: int)
signal resources_changed(resource_id: String, amount: int)
@warning_ignore("unused_signal")  # Used by terrain_renderer when implemented
signal building_placed(position: Vector2i, building_id: String)
@warning_ignore("unused_signal")  # Used by terrain_renderer when implemented
signal building_removed(position: Vector2i)

# Game time (turn-based: one turn = one season)
var tick_count: int = 0
var season: int = 1  # 0=winter, 1=spring, 2=summer, 3=autumn; game starts in spring
var is_paused: bool = false
var tick_speed: float = 1.0  # Unused in turn-based mode

# Resources storage
var resources: Dictionary = {}

# World reference (set by WorldGrid)
var world_grid = null

# Flow: set by start screen before switching to loading, read by World in _ready()
# "new_game" | "load_game" | ""
var pending_action: String = ""


func _ready() -> void:
	# Initialize starting resources
	resources = {
		"soft_wood_log": 50,
		"hard_wood_log": 0,
		"hard_wood_roots": 0,
		"bog_iron": 0,
		"iron": 0,
		"iron_nails": 0,
		"wool_raw": 0,
		"wool_yarn": 0,
		"woven_cloth": 0,
		"flax": 0,
		"rope": 0,
		"tar": 0,
		"sail": 0,
		"hard_wood_planks": 0,
		"oars": 0,
		"stone": 20,
	}


func add_resource(resource_id: String, amount: int) -> void:
	if resource_id in resources:
		resources[resource_id] += amount
	else:
		resources[resource_id] = amount
	resources_changed.emit(resource_id, resources[resource_id])


func remove_resource(resource_id: String, amount: int) -> bool:
	if resource_id not in resources:
		return false
	if resources[resource_id] < amount:
		return false
	resources[resource_id] -= amount
	resources_changed.emit(resource_id, resources[resource_id])
	return true


func get_resource(resource_id: String) -> int:
	return resources.get(resource_id, 0)


func has_resources(requirements: Dictionary) -> bool:
	for resource_id in requirements:
		if get_resource(resource_id) < requirements[resource_id]:
			return false
	return true


func spend_resources(requirements: Dictionary) -> bool:
	if not has_resources(requirements):
		return false
	for resource_id in requirements:
		remove_resource(resource_id, requirements[resource_id])
	return true


func advance_turn() -> void:
	if is_paused:
		return
	season = (season + 1) % 4  # winter -> spring -> summer -> autumn -> winter
	process_tick()
	turn_advanced.emit(tick_count, season)


func process_tick() -> void:
	if is_paused:
		return
	
	tick_count += 1
	
	# Process all buildings
	if world_grid:
		for pos in world_grid.buildings:
			var building = world_grid.buildings[pos]
			_process_building(building)
	
	tick_processed.emit(tick_count)


func _process_building(building: Dictionary) -> void:
	var building_data = GameData.get_building(building.id)
	if building_data.is_empty():
		return
	
	var production = building_data.get("production", {})
	if production.is_empty():
		return
	
	# Check if building has input requirements
	var input_resource = production.get("input", "")
	var output_resource = production.get("output", "")
	
	if output_resource.is_empty():
		return
	
	# Extraction buildings (no input)
	if input_resource.is_empty() or input_resource == "terrain_wood":
		var rate = production.get("rate_per_worker_per_tick", 1)
		var workers = building.get("workers", 1)
		add_resource(output_resource, int(rate * workers))
	else:
		# Processing buildings (input -> output)
		var ratio_str = production.get("ratio", "")
		if ratio_str.is_empty():
			return
		
		# Parse ratio like "1 bog_iron → 1 iron"
		var input_amount = 1
		var output_amount = 1
		
		# Simple parsing - assumes format "X input → Y output"
		var parts = ratio_str.split("→")
		if parts.size() == 2:
			var input_parts = parts[0].strip_edges().split(" ")
			var output_parts = parts[1].strip_edges().split(" ")
			if input_parts.size() >= 1:
				input_amount = int(input_parts[0])
			if output_parts.size() >= 1:
				output_amount = int(output_parts[0])
		
		# Check if we have input resources
		if get_resource(input_resource) >= input_amount:
			remove_resource(input_resource, input_amount)
			add_resource(output_resource, output_amount)


func toggle_pause() -> void:
	is_paused = not is_paused


func set_tick_speed(speed: float) -> void:
	tick_speed = clamp(speed, 0.1, 10.0)
