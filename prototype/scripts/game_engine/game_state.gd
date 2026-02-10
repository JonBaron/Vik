extends Node
## Autoload: Global game state management

signal turn_advanced(tick_count: int, season: int)
signal resources_changed(resource_id: String, amount: int)
signal request_ship_spawn
signal unit_moved(unit: Dictionary, old_tile_pos: Vector2i, new_tile_pos: Vector2i)

# Game time (turn-based: one turn = one season)
var tick_count: int = 0
var season: int = 1  # 0=winter, 1=spring, 2=summer, 3=autumn; game starts in spring

# Resources storage
var resources: Dictionary = {}

# World reference (set by WorldGrid)
var world_grid = null

# AI players: one per spawned ship; each has id and units list. Unit: { "node": Node3D, "tile_pos": Vector2i }
var ai_players: Array = []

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
	season = (season + 1) % 4  # winter -> spring -> summer -> autumn -> winter
	tick_count += 1
	
	var season_names: Array[String] = ["Vinter", "Vår", "Sommer", "Høst"]
	var season_name: String = season_names[clampi(season, 0, 3)]
	var year: int = tick_count / 4 + 1
	print("--- Turn %d (%s, år %d) ---" % [tick_count, season_name, year])
	
	# 20% chance: request a ship spawn at edge deep_sea (World handles spawn and register_ai_player_with_unit)
	var spawn_requested = randf() < 0.20
	if spawn_requested:
		print("  Spawn: requested.")
		request_ship_spawn.emit()
	else:
		print("  Spawn: no (not this turn).")
	
	var ships_moved = _process_ai_turn()
	if ai_players.size() > 0:
		print("  Ships moved: %d (total ships: %d)" % [ships_moved, ai_players.size()])
	else:
		print("  Ships moved: 0 (no ships in play).")
	
	turn_advanced.emit(tick_count, season)


func register_ai_player_with_unit(unit_node: Node, tile_pos: Vector2i) -> void:
	var unit = {"node": unit_node, "tile_pos": tile_pos}
	var ai_id = "ai_ship_%d" % ai_players.size()
	ai_players.append({"id": ai_id, "units": [unit]})


func clear_ai_players() -> void:
	ai_players.clear()


func get_occupied_tile_positions() -> Array:
	var out: Array = []
	for ai in ai_players:
		for unit in ai.units:
			if unit.get("node") and is_instance_valid(unit.node):
				out.append(unit.tile_pos)
	return out


func _process_ai_turn() -> int:
	if not world_grid:
		return 0
	var occupied = get_occupied_tile_positions()
	var moved_count := 0
	for ai in ai_players:
		for unit in ai.units:
			if not unit.get("node") or not is_instance_valid(unit.node):
				continue
			var old_pos: Vector2i = unit.tile_pos
			
			# Try to find destination ~5 tiles away
			var new_pos = _find_ship_destination(old_pos, occupied)
			if new_pos.x < 0 or new_pos.y < 0:
				# No valid destination found, skip this turn
				continue
			
			# Update position
			occupied.erase(old_pos)
			unit.tile_pos = new_pos
			occupied.append(new_pos)
			unit_moved.emit(unit, old_pos, new_pos)
			moved_count += 1
	return moved_count


## Find a destination for a ship, trying ~5 tiles away first, then shorter distances as fallback.
func _find_ship_destination(current_pos: Vector2i, occupied: Array) -> Vector2i:
	# Try different distances: 5, 4, 3, 2, 1 tiles
	var distances = [
		{"min": 4.5, "max": 5.5},
		{"min": 3.5, "max": 4.5},
		{"min": 2.5, "max": 3.5},
		{"min": 1.5, "max": 2.5},
		{"min": 0.5, "max": 1.5}
	]
	
	for dist in distances:
		# Find water tiles in radius around current position
		var candidates = world_grid.get_water_tiles_in_radius(
			current_pos, dist.min, dist.max, occupied
		)
		
		# Filter candidates: path must be clear and not occupied
		var valid_candidates: Array[Vector2i] = []
		for candidate in candidates:
			if candidate in occupied:
				continue
			if world_grid.is_path_clear(current_pos, candidate):
				valid_candidates.append(candidate)
		
		# If we found valid candidates, pick one randomly
		if not valid_candidates.is_empty():
			return valid_candidates[randi() % valid_candidates.size()]
	
	# Fallback: use adjacent water tiles
	var adjacent = world_grid.get_adjacent_water_tiles(current_pos)
	var free_adjacent: Array[Vector2i] = []
	for p in adjacent:
		if p not in occupied:
			free_adjacent.append(p)
	
	if not free_adjacent.is_empty():
		return free_adjacent[randi() % free_adjacent.size()]
	
	# No valid destination found
	return Vector2i(-1, -1)


