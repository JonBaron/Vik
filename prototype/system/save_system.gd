extends Node
class_name SaveSystem
## Handles saving and loading game state to disk. Supports multiple save files.

const SAVE_DIR = "user://saves/"


static func _ensure_save_dir() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		var dir = DirAccess.open("user://")
		if dir:
			dir.make_dir("saves")


static func save_exists() -> bool:
	return not list_saves().is_empty()


## Save game. Uses custom_filename if provided (e.g. from heightmap image name), else timestamped.
## Saves to user://saves/ (same as all other saves).
## height_offset: subtract from each tile height when saving (from heightmap tool sea level).
## flip_vertical: DEPRECATED - use false. Canonical format stores grid directly (row 0 = North).
## Legacy: when true, flips N-S during save; load applies inverse. Use false for new saves.
static func save_game(world_grid: Node, custom_filename: String = "", height_offset: float = 0.0, flip_vertical: bool = false) -> bool:
	_ensure_save_dir()
	var filename: String
	if not custom_filename.is_empty():
		var base := custom_filename.get_file().get_basename()
		filename = (base if base.length() > 0 else "heightmap") + ".json"
	else:
		var dt := Time.get_datetime_dict_from_system()
		filename = "save_%04d%02d%02d_%02d%02d%02d.json" % [dt.year, dt.month, dt.day, dt.hour, dt.minute, dt.second]
	var path := SAVE_DIR + filename

	var save_data = {
		"version": 1,
		"timestamp": Time.get_datetime_string_from_system(),
		"game_state": _serialize_game_state(),
		"world": _serialize_world(world_grid, height_offset, flip_vertical)
	}

	var json_string = JSON.stringify(save_data, "\t")
	var file = FileAccess.open(path, FileAccess.WRITE)
	if not file:
		push_error("SaveSystem: Could not open save file for writing: %s" % path)
		return false

	file.store_string(json_string)
	file.close()
	print("SaveSystem: Game saved to %s" % path)
	return true


## List all save files sorted newest first. Returns Array[Dictionary] with keys:
## filename, path, timestamp, tick_count, season, season_display, year, grid_size
static func list_saves() -> Array:
	_ensure_save_dir()
	var dir := DirAccess.open(SAVE_DIR)
	if not dir:
		return []
	var files: Array = []
	dir.list_dir_begin()
	var fname := dir.get_next()
	while fname != "":
		if not dir.current_is_dir() and fname.ends_with(".json"):
			var info := _read_save_header(SAVE_DIR + fname)
			if not info.is_empty():
				info["filename"] = fname
				info["path"] = SAVE_DIR + fname
				files.append(info)
		fname = dir.get_next()
	dir.list_dir_end()
	files.sort_custom(func(a, b): return a.timestamp > b.timestamp)
	return files


## Read only the metadata from a save file (without loading the full world data).
static func _read_save_header(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		return {}
	var json_string := file.get_as_text()
	file.close()
	var json := JSON.new()
	if json.parse(json_string) != OK:
		return {}
	var data: Dictionary = json.data
	var gs: Dictionary = data.get("game_state", {})
	var world: Dictionary = data.get("world", {})
	var tick: int = int(gs.get("tick_count", 0))
	var season_idx: int = int(gs.get("season", 0))
	var season_names: Array[String] = ["Vinter", "Vår", "Sommer", "Høst"]
	var half: String = "Tidlig" if tick % GameState.TICKS_PER_SEASON == 0 else "Sen"
	var season_name: String = season_names[clampi(season_idx, 0, 3)]
	return {
		"timestamp": data.get("timestamp", "?"),
		"tick_count": tick,
		"season": season_idx,
		"season_display": "%s %s" % [half, season_name.to_lower()],
		"year": tick / GameState.TICKS_PER_YEAR + 1,
		"grid_size": int(world.get("grid_size", 0)),
	}


## Load a specific save file by path. Falls back to newest save if path is empty.
static func load_game(save_path: String = "") -> Dictionary:
	if save_path.is_empty():
		var saves := list_saves()
		if saves.is_empty():
			push_warning("SaveSystem: No save files found")
			return {}
		save_path = saves[0].path

	var file = FileAccess.open(save_path, FileAccess.READ)
	if not file:
		push_error("SaveSystem: Could not open save file: %s" % save_path)
		return {}

	var json_string = file.get_as_text()
	file.close()

	var json = JSON.new()
	var error = json.parse(json_string)
	if error != OK:
		push_error("SaveSystem: Failed to parse save file: %s" % save_path)
		return {}

	print("SaveSystem: Game loaded from %s" % save_path)
	return json.data


## Delete a save file.
static func delete_save(save_path: String) -> bool:
	if not FileAccess.file_exists(save_path):
		return false
	var dir := DirAccess.open(SAVE_DIR)
	if not dir:
		return false
	var fname := save_path.get_file()
	var err := dir.remove(fname)
	if err == OK:
		print("SaveSystem: Deleted %s" % save_path)
		return true
	push_error("SaveSystem: Failed to delete %s" % save_path)
	return false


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


static func _serialize_world(world_grid: Node, height_offset: float = 0.0, flip_vertical: bool = false) -> Dictionary:
	var grid_size = world_grid.grid_size
	var terrain_data: Array = []
	var height_data: Array = []
	for x in range(grid_size):
		var terrain_row: Array = []
		var height_row: Array = []
		for y in range(grid_size):
			var y_src: int = grid_size - 1 - y if flip_vertical else y
			var pos = Vector2i(x, y_src)
			terrain_row.append(world_grid.get_terrain_at(pos))
			var h: float = world_grid.get_height_at(pos) - height_offset
			height_row.append(h)
		terrain_data.append(terrain_row)
		height_data.append(height_row)
	var settlements: Array = []
	if world_grid is WorldGrid:
		for s in world_grid.settlement_tiles:
			var y_src: int = grid_size - 1 - s.y if flip_vertical else s.y
			settlements.append([s.x, y_src])
	return {
		"seed": world_grid.world_seed,
		"grid_size": grid_size,
		"tile_size": world_grid.TILE_SIZE,
		"terrain": terrain_data,
		"heights": height_data,
		"settlements": settlements,
		# When true, save flipped N-S; load must apply inverse. Canonical format uses false.
		"flip_vertical": flip_vertical
	}


static func apply_game_state(data: Dictionary) -> void:
	if data.has("game_state"):
		GameState.apply_loaded_state(data.game_state)


static func apply_world_data(world_grid: Node, data: Dictionary) -> void:
	if not data.has("world"):
		return
	
	var world = data.world
	var grid_size = world.get("grid_size", WorldGrid.DEFAULT_GRID_SIZE)
	# Legacy saves from heightmap tool used flip_vertical=true; apply inverse when loading.
	var flip_vertical: bool = world.get("flip_vertical", true)
	
	# Initialize grid to saved size first (GameEngine state)
	world_grid.set_grid_size(grid_size)
	world_grid.world_seed = world.get("seed", 0)
	
	var terrain_data = world.get("terrain", [])
	var height_data = world.get("heights", [])
	for x in range(min(grid_size, terrain_data.size())):
		for y in range(min(grid_size, terrain_data[x].size())):
			# Inverse flip: saved row y (from flipped save) = grid (x, grid_size-1-y)
			var grid_y: int = grid_size - 1 - y if flip_vertical else y
			var pos = Vector2i(x, grid_y)
			if x < terrain_data.size() and y < terrain_data[x].size():
				world_grid.set_terrain_at(pos, terrain_data[x][y])
			if x < height_data.size() and y < height_data[x].size():
				world_grid.set_height_at(pos, height_data[x][y])
	var settlements = world.get("settlements", [])
	if world_grid is WorldGrid and settlements.size() > 0:
		world_grid.settlement_tiles.clear()
		for s in settlements:
			if s is Array and s.size() >= 2:
				var sx: int = int(s[0])
				var sy: int = grid_size - 1 - int(s[1]) if flip_vertical else int(s[1])
				world_grid.settlement_tiles.append(Vector2i(sx, sy))
		GameSession.setup_for_custom_world(world_grid, 0)
