extends Node
## Autoload: Global game state management

signal tick_processed(tick_number: int)
signal turn_advanced(tick_count: int, season: int)
signal resources_changed(resource_id: String, amount: int)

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
	tick_processed.emit(tick_count)


func toggle_pause() -> void:
	is_paused = not is_paused


func set_tick_speed(speed: float) -> void:
	tick_speed = clamp(speed, 0.1, 10.0)
