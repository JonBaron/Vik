extends Node
## Autoload: Global game state management

const Resources = preload("res://scripts/game_engine/economy/resources.gd")
const ResourceConstants = preload("res://scripts/game_engine/economy/resource_constants.gd")

signal turn_advanced(tick_count: int, season: int)
signal resources_changed(resource_id: String, amount: int)
signal request_ship_spawn
signal unit_moved(unit: Dictionary, old_tile_pos: Vector2i, new_tile_pos: Vector2i)

# Game time (turn-based: one turn = one season)
var tick_count: int = 0
var season: int = 1  # 0=winter, 1=spring, 2=summer, 3=autumn; game starts in spring

# Resources storage
var resources: Dictionary = {}

# Langhus: population (workers). All start with 2. Cannot activate more slots than population.
var langhus_population: int = 2
# Langhus: which figure slots are active (slot node name -> true). New game: none active.
var active_langhus_slots: Dictionary = {}

# World reference (set by WorldGrid)
var world_grid = null

# AI players: one per spawned ship; each has id and units list. Unit: { "node": Node3D, "tile_pos": Vector2i }
var ai_players: Array = []

# Flow: set by start screen before switching to loading, read by World in _ready()
# "new_game" | "load_game" | ""
var pending_action: String = ""


func _ready() -> void:
	# Initialize starting resources from economy (ResourceConstants.Id); stone as special starting amount
	resources = {}
	for rt in Resources.get_all():
		resources[rt.id] = 0
	resources["stone"] = 20


func reset_for_new_game() -> void:
	active_langhus_slots = {}
	langhus_population = 2


## Returns true if the change was applied. False if activating would exceed population (caller should revert slot UI).
func set_langhus_slot_active(slot_id: String, active: bool) -> bool:
	if active:
		if active_langhus_slots.size() >= langhus_population and not active_langhus_slots.get(slot_id, false):
			return false
		active_langhus_slots[slot_id] = true
	else:
		active_langhus_slots.erase(slot_id)
	return true


func is_langhus_slot_active(slot_id: String) -> bool:
	return active_langhus_slots.get(slot_id, false)


func get_langhus_idle_count() -> int:
	return maxi(0, langhus_population - active_langhus_slots.size())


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
	
	# Ship spawn: higher chance when fewer than 4 ships in session
	var ship_count = ai_players.size()
	var spawn_chance := 0.20
	if ship_count < 4:
		spawn_chance = 0.55  # 55% when below 4 ships
	var spawn_requested = randf() < spawn_chance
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
	
	# Langhus: each active slot produces +1 of its resource
	for slot_id in active_langhus_slots:
		var resource_id: String = ResourceConstants.SLOT_TO_RESOURCE_ID.get(slot_id, "")
		if resource_id != "":
			add_resource(resource_id, 1)
	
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
		print("  Advarsel: world_grid mangler, skip kan ikke velge destinasjon.")
		return 0
	var occupied = get_occupied_tile_positions()
	var moved_count := 0
	for ai in ai_players:
		for unit in ai.units:
			if not unit.get("node") or not is_instance_valid(unit.node):
				continue
			var old_pos: Vector2i = unit.tile_pos
			var ship_node = unit.node as Node3D
			var heading_y: float = ship_node.rotation.y if ship_node else 0.0
			
			# Try to find destination ~5 tiles away, only in front (180° forward)
			var new_pos = _find_ship_destination(old_pos, occupied, heading_y)
			var ship_name: String = unit.node.name if unit.get("node") else "?"
			if new_pos.x < 0 or new_pos.y < 0:
				# No valid destination found — log and skip this turn
				print("  %s: ingen gyldig destinasjon fra (%d, %d) (ingen vann foran eller sti blokkert)" % [ship_name, old_pos.x, old_pos.y])
				continue
			
			print("  %s: destinasjon (%d, %d) -> (%d, %d)" % [ship_name, old_pos.x, old_pos.y, new_pos.x, new_pos.y])
			# Update position
			occupied.erase(old_pos)
			unit.tile_pos = new_pos
			occupied.append(new_pos)
			unit_moved.emit(unit, old_pos, new_pos)
			moved_count += 1
	return moved_count


## Ship forward in tile space: same as world XZ (tile.x = world X, tile.y = world Z).
## Godot rotation.y gives +X = (cos θ, 0, -sin θ), so forward = (cos θ, -sin θ).
static func _tile_forward_from_heading_y(heading_y: float) -> Vector2:
	return Vector2(cos(heading_y), -sin(heading_y))


## True if target is within 180° in front of ship (dot product >= 0).
static func _is_in_front(current_pos: Vector2i, target_pos: Vector2i, heading_y: float) -> bool:
	var delta = Vector2(target_pos.x - current_pos.x, target_pos.y - current_pos.y)
	if delta.length_squared() < 0.01:
		return false
	var forward = _tile_forward_from_heading_y(heading_y)
	return delta.normalized().dot(forward) >= 0.0


## Find a destination for a ship, trying ~5 tiles away first, then shorter distances as fallback.
## Only considers tiles within 180° in front of the ship (forward hemisphere).
func _find_ship_destination(current_pos: Vector2i, occupied: Array, heading_y: float = 0.0) -> Vector2i:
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
		
		# Filter: path clear, not occupied, and only in front (180° forward)
		var valid_candidates: Array[Vector2i] = []
		for candidate in candidates:
			if candidate in occupied:
				continue
			if not _is_in_front(current_pos, candidate, heading_y):
				continue
			if world_grid.is_path_clear(current_pos, candidate):
				valid_candidates.append(candidate)
		
		# If we found valid candidates, pick one randomly
		if not valid_candidates.is_empty():
			return valid_candidates[randi() % valid_candidates.size()]
	
	# Fallback: use adjacent water tiles, only those in front
	var adjacent = world_grid.get_adjacent_water_tiles(current_pos)
	var free_adjacent: Array[Vector2i] = []
	for p in adjacent:
		if p not in occupied and _is_in_front(current_pos, p, heading_y):
			free_adjacent.append(p)
	
	if not free_adjacent.is_empty():
		return free_adjacent[randi() % free_adjacent.size()]
	
	# No valid destination found
	return Vector2i(-1, -1)
