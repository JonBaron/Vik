extends Node
class_name SaveSystem
## Handles saving and loading game state to disk

const SAVE_DIR = "user://saves/"
const SAVE_FILE = "savegame.json"
const SAVE_PATH = SAVE_DIR + SAVE_FILE


static func save_exists() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


static func save_game(world_grid: WorldGrid) -> bool:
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
	return {
		"tick_count": GameState.tick_count,
		"season": GameState.season,
		"resources": GameState.resources.duplicate()
	}


static func _serialize_world(world_grid: WorldGrid) -> Dictionary:
	var grid_size = world_grid.grid_size
	var terrain_data: Array = []
	var height_data: Array = []
	var building_data: Array = []
	
	for x in range(grid_size):
		var terrain_row: Array = []
		var height_row: Array = []
		var building_row: Array = []
		
		for y in range(grid_size):
			var pos = Vector2i(x, y)
			terrain_row.append(world_grid.get_terrain_at(pos))
			height_row.append(world_grid.get_height_at(pos))
			
			var building = world_grid.get_building_at(pos)
			if building:
				building_row.append({
					"id": building.get("id", ""),
					"workers": building.get("workers", 1)
				})
			else:
				building_row.append(null)
		
		terrain_data.append(terrain_row)
		height_data.append(height_row)
		building_data.append(building_row)
	
	return {
		"seed": world_grid.world_seed,
		"grid_size": grid_size,
		"tile_size": world_grid.TILE_SIZE,
		"terrain": terrain_data,
		"heights": height_data,
		"buildings": building_data
	}


static func apply_game_state(data: Dictionary) -> void:
	if data.has("game_state"):
		var gs = data.game_state
		GameState.tick_count = gs.get("tick_count", 0)
		GameState.season = gs.get("season", 0)
		GameState.resources = gs.get("resources", {})


static func apply_world_data(world_grid: WorldGrid, data: Dictionary) -> void:
	if not data.has("world"):
		return
	
	var world = data.world
	var grid_size = world.get("grid_size", 32)
	
	# Initialize grid to saved size first (GameEngine state)
	world_grid.set_grid_size(grid_size)
	world_grid.world_seed = world.get("seed", 0)
	
	var terrain_data = world.get("terrain", [])
	var height_data = world.get("heights", [])
	var building_data = world.get("buildings", [])
	
	for x in range(min(grid_size, terrain_data.size())):
		for y in range(min(grid_size, terrain_data[x].size())):
			var pos = Vector2i(x, y)
			
			if x < terrain_data.size() and y < terrain_data[x].size():
				world_grid.set_terrain_at(pos, terrain_data[x][y])
			
			if x < height_data.size() and y < height_data[x].size():
				world_grid.set_height_at(pos, height_data[x][y])
			
			if x < building_data.size() and y < building_data[x].size():
				var bd = building_data[x][y]
				if bd != null and bd is Dictionary:
					var bid = bd.get("id", bd.get("type", ""))
					var workers = bd.get("workers", bd.get("level", 1))
					world_grid.restore_building(pos, bid, workers)
