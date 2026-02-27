extends Node
## Autoload: Global game state management

const Resources = preload("res://game_engine/economy/resources.gd")
const ResourceConstants = preload("res://game_engine/economy/resource_constants.gd")
const AiShipController = preload("res://game_engine/ai/ai_ship_controller.gd")
const Events = preload("res://game_engine/event/events.gd")
const JarlNameGenerator = preload("res://game_engine/ai/jarl_name_generator.gd")

signal turn_advanced(tick_count: int, season: int)
signal resources_changed(resource_id: String, amount: int)
signal request_ship_spawn
signal unit_moved(unit: Dictionary, old_tile_pos: Vector2i, new_tile_pos: Vector2i)
signal langhus_slots_changed
## Emitted when crops were insufficient; event dict has type "GameOverNoFood", title, body. Show event modal.
signal event_no_food(event_dict: Dictionary)
## Emitted when langhus_population reaches 0 (e.g. all died of hunger). reason: e.g. "Alle er døde av sult"
signal game_over(reason: String)

# Game time (turn-based: one turn = one season)
var tick_count: int = 0
var season: int = 1  # 0=winter, 1=spring, 2=summer, 3=autumn; game starts in spring

# Resources storage
var resources: Dictionary = {}

# Langhus: resources produced per active slot per turn (single source of truth for UI and production)
const LANGHUS_RESOURCES_PER_SLOT_PER_TURN := 3
# Langhus: population (workers). All start with 2. Cannot activate more slots than population.
var langhus_population: int = 2
# Langhus: which figure slots are active (slot node name -> true). New game: none active.
var active_langhus_slots: Dictionary = {}

# World reference (set by WorldGrid)
var world_grid = null

# AI players (Jarls), each controlling many units (ships).
# AI: { "id": String, "name": String, "units": Array }
# Unit: { "node": Node3D, "tile_pos": Vector2i, "captain_name": String }
var ai_players: Array = []
# Callback for when a ship reaches map edge (set by World): Callable(unit: Dictionary). Called from process_ai_turn.
var on_ship_exit: Callable = Callable()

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
	active_langhus_slots = {
		"SlotFarmer": true,
		"SlotLumber": true,
	}
	langhus_population = 2
	langhus_slots_changed.emit()


## Single entry point for langhus slot clicks. Game engine owns all assignment logic; UI only displays state.
## Handles: click active → deactivate. Click empty → activate (or swap if at capacity).
func on_langhus_slot_clicked(slot_id: String) -> void:
	if slot_id not in ResourceConstants.SLOT_TO_RESOURCE_ID:
		return
	var was_active: bool = active_langhus_slots.get(slot_id, false)
	if was_active:
		active_langhus_slots.erase(slot_id)
	else:
		if active_langhus_slots.size() < langhus_population:
			active_langhus_slots[slot_id] = true
		else:
			# At capacity: swap – deactivate random active slot, activate clicked
			var candidates: Array[String] = []
			for sid in active_langhus_slots:
				candidates.append(sid)
			if not candidates.is_empty():
				var swap_out: String = candidates[randi() % candidates.size()]
				active_langhus_slots.erase(swap_out)
				active_langhus_slots[slot_id] = true
	langhus_slots_changed.emit()


## Returns true if the change was applied. For external use (e.g. save/load). Prefer on_langhus_slot_clicked for UI.
func set_langhus_slot_active(slot_id: String, active: bool) -> bool:
	if active:
		if active_langhus_slots.size() >= langhus_population and not active_langhus_slots.get(slot_id, false):
			return false
		active_langhus_slots[slot_id] = true
	else:
		active_langhus_slots.erase(slot_id)
	langhus_slots_changed.emit()
	return true


func is_langhus_slot_active(slot_id: String) -> bool:
	return active_langhus_slots.get(slot_id, false)


## Returns how much of the slot's resource will be produced next turn (0 if slot inactive).
func get_langhus_slot_production_per_turn(slot_id: String) -> int:
	if not is_langhus_slot_active(slot_id):
		return 0
	return LANGHUS_RESOURCES_PER_SLOT_PER_TURN


## Returns total production of resource_id next turn (sum of all active slots producing it).
func get_resource_production_per_turn(resource_id: String) -> int:
	var total: int = 0
	for slot_id in ResourceConstants.SLOT_TO_RESOURCE_ID:
		if ResourceConstants.SLOT_TO_RESOURCE_ID[slot_id] == resource_id:
			total += get_langhus_slot_production_per_turn(slot_id)
	return total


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
	var ship_count: int = 0
	for ai in ai_players:
		ship_count += ai.units.size()
	var spawn_chance := 0.20
	if ship_count < 4:
		spawn_chance = 0.55  # 55% when below 4 ships
	var spawn_requested = randf() < spawn_chance
	if spawn_requested:
		print("  Spawn: requested.")
		request_ship_spawn.emit()
	else:
		print("  Spawn: no (not this turn).")
	
	var occupied = get_occupied_tile_positions()
	var ships_moved = AiShipController.process_ai_turn(world_grid, ai_players, occupied, func(u, o, n): unit_moved.emit(u, o, n), on_ship_exit)
	if ship_count > 0:
		print("  Ships moved: %d (total ships: %d, jarls: %d)" % [ships_moved, ship_count, ai_players.size()])
	else:
		print("  Ships moved: 0 (no ships in play).")
	
	# Ship-arrived events: for units at goal (water near langhus) without an event, generate one (e.g. Trade)
	var goal_tiles: Array = _get_goal_water_tiles()
	for ai in ai_players:
		for unit in ai.units:
			if not unit.get("event") and not unit.get("event_resolved", false):
				if unit.tile_pos in goal_tiles:
					var ev = Events.generate_ship_arrived_event(unit)
					if not ev.is_empty():
						unit["event"] = ev
						unit["event_resolved"] = false
	
	# Langhus: each active slot produces its resource per turn
	for slot_id in active_langhus_slots:
		var resource_id: String = ResourceConstants.SLOT_TO_RESOURCE_ID.get(slot_id, "")
		if resource_id != "":
			add_resource(resource_id, LANGHUS_RESOURCES_PER_SLOT_PER_TURN)
	
	# Food consumption: each population consumes 1 crops per turn
	var food_needed: int = langhus_population
	var crops_id: String = ResourceConstants.Id.CROPS
	var crops_available: int = get_resource(crops_id)
	var food_consumed: int = mini(food_needed, crops_available)
	if food_consumed > 0:
		remove_resource(crops_id, food_consumed)
	
	# Not enough food: lose 1 population, show no-food event; if 0 population -> game over
	if food_consumed < food_needed and langhus_population > 0:
		langhus_population -= 1
		# Deactivate slots if we now have more active than population
		while active_langhus_slots.size() > langhus_population:
			var slot_ids: Array = []
			for sid in active_langhus_slots:
				slot_ids.append(sid)
			if slot_ids.is_empty():
				break
			var drop: String = slot_ids[randi() % slot_ids.size()]
			active_langhus_slots.erase(drop)
		langhus_slots_changed.emit()
		var no_food_ev: Dictionary = {
			"type": "GameOverNoFood",
			"title": "Mangler mat",
			"body": "Det var ikke nok mat. En i langhuset sultet ihjel.",
			"data": {}
		}
		event_no_food.emit(no_food_ev)
		if langhus_population <= 0:
			game_over.emit("Alle er døde av sult")
	
	turn_advanced.emit(tick_count, season)


func register_ai_player_with_unit(unit_node: Node, tile_pos: Vector2i, captain_name: String = "") -> Dictionary:
	var unit = {"node": unit_node, "tile_pos": tile_pos, "captain_name": captain_name}
	var ai_index: int = _pick_ai_player_index_for_new_ship()
	var ai: Dictionary = ai_players[ai_index]
	ai.units.append(unit)
	ai_players[ai_index] = ai
	return ai


func _pick_ai_player_index_for_new_ship() -> int:
	if ai_players.is_empty() or randf() < 0.30:
		var ai_id = "jarl_%d" % ai_players.size()
		var ai_name: String = JarlNameGenerator.get_unique_name()
		var new_ai: Dictionary = {"id": ai_id, "name": ai_name, "units": []}
		ai_players.append(new_ai)
		return ai_players.size() - 1
	return randi() % ai_players.size()


func clear_ai_players() -> void:
	ai_players.clear()
	JarlNameGenerator.reset()


## Remove a unit from ai_players (e.g. when ship reaches map edge and despawns). Finds the ai that contains this unit.
func remove_ai_unit(unit: Dictionary) -> void:
	for i in range(ai_players.size() - 1, -1, -1):
		var ai = ai_players[i]
		var idx = ai.units.find(unit)
		if idx >= 0:
			ai.units.remove_at(idx)
			if ai.units.is_empty():
				ai_players.remove_at(i)
			return


func get_occupied_tile_positions() -> Array:
	var out: Array = []
	for ai in ai_players:
		for unit in ai.units:
			if unit.get("node") and is_instance_valid(unit.node):
				out.append(unit.tile_pos)
	return out


func _get_goal_water_tiles() -> Array:
	if not world_grid or not world_grid.has_method("get_start_center_tile") or not world_grid.has_method("get_water_tiles_in_radius"):
		return []
	var center: Vector2i = world_grid.get_start_center_tile()
	return world_grid.get_water_tiles_in_radius(center, 1.0, 5.0, [])
