extends Node
class_name SaveSystem
## Handles saving and loading game state to disk

const SAVE_DIR = "user://saves/"
const SAVE_FILE = "savegame.json"
const SAVE_PATH = SAVE_DIR + SAVE_FILE


static func save_exists() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


## world_grid: Node with grid_size, terrain, heightmap (e.g. WorldGrid / tile_world.gd)
static func save_game(world_grid: Node) -> bool:
	# Ensure save directory exists
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		var dir = DirAccess.open("user://")
		if dir:
			dir.make_dir("saves")
	
	var save_data = {
		"version": 1,
		"timestamp": Time.get_datetime_string_from_system(),
		"game_state": _serialize_game_state(),
		"world": _serialize_world(world_grid)
	}
	
	var json_string = JSON.stringify(save_data, "\t")
	
	var file = FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if not file:
		push_error("SaveSystem: Could not open save file for writing")
		return false
	
	file.store_string(json_string)
	file.close()
	
	print("SaveSystem: Game saved to %s" % SAVE_PATH)
	return true


static func load_game() -> Dictionary:
	if not save_exists():
		push_warning("SaveSystem: No save file found")
		return {}
	
	var file = FileAccess.open(SAVE_PATH, FileAccess.READ)
	if not file:
		push_error("SaveSystem: Could not open save file for reading")
		return {}
	
	var json_string = file.get_as_text()
	file.close()
	
	var json = JSON.new()
	var error = json.parse(json_string)
	if error != OK:
		push_error("SaveSystem: Failed to parse save file")
		return {}
	
	print("SaveSystem: Game loaded from %s" % SAVE_PATH)
	return json.data


static func _serialize_game_state() -> Dictionary:
	var human = GameState.get_player(GameState.get_current_human_player_id())
	var ship_colors: Dictionary = {}
	if human:
		ship_colors = {
			"sail_1": human.sail_color_1,
			"sail_2": human.sail_color_2,
			"top_strake": human.top_strake_color,
			"stem_ornament": human.stem_ornament_color
		}
	return {
		"tick_count": GameState.tick_count,
		"season": GameState.season,
		"resources": GameState.resources.duplicate(),
		"langhus_population": GameState.langhus_population,
		"active_langhus_slots": GameState.active_langhus_slots.keys(),
		"ship_colors": ship_colors
	}


static func _serialize_world(world_grid: Node) -> Dictionary:
	var grid_size = world_grid.grid_size
	var terrain_data: Array = []
	var height_data: Array = []
	for x in range(grid_size):
		var terrain_row: Array = []
		var height_row: Array = []
		for y in range(grid_size):
			var pos = Vector2i(x, y)
			terrain_row.append(world_grid.get_terrain_at(pos))
			height_row.append(world_grid.get_height_at(pos))
		terrain_data.append(terrain_row)
		height_data.append(height_row)
	return {
		"seed": world_grid.world_seed,
		"grid_size": grid_size,
		"tile_size": world_grid.TILE_SIZE,
		"terrain": terrain_data,
		"heights": height_data
	}


static func apply_game_state(data: Dictionary) -> void:
	if data.has("game_state"):
		GameState.apply_loaded_state(data.game_state)


static func apply_world_data(world_grid: Node, data: Dictionary) -> void:
	if not data.has("world"):
		return
	
	var world = data.world
	var grid_size = world.get("grid_size", WorldGrid.DEFAULT_GRID_SIZE)
	
	# Initialize grid to saved size first (GameEngine state)
	world_grid.set_grid_size(grid_size)
	world_grid.world_seed = world.get("seed", 0)
	
	var terrain_data = world.get("terrain", [])
	var height_data = world.get("heights", [])
	for x in range(min(grid_size, terrain_data.size())):
		for y in range(min(grid_size, terrain_data[x].size())):
			var pos = Vector2i(x, y)
			if x < terrain_data.size() and y < terrain_data[x].size():
				world_grid.set_terrain_at(pos, terrain_data[x][y])
			if x < height_data.size() and y < height_data[x].size():
				world_grid.set_height_at(pos, height_data[x][y])
