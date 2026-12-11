extends Node
class_name SaveSystem
## Handles saving and loading game state to disk. Supports multiple save files.

const SAVE_DIR = "user://saves/"
## Version 2: one turn is one month (12 per year); version 1 saves had 8 turns per year.
const SAVE_VERSION := 2
const V1_TICKS_PER_YEAR := 8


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
static func save_game(world_grid: Node, custom_filename: String = "", height_offset: float = 0.0) -> bool:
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
		"version": SAVE_VERSION,
		"timestamp": Time.get_datetime_string_from_system(),
		"game_state": _serialize_game_state(),
		"world": _serialize_world(world_grid, height_offset)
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
	var data: Dictionary = migrate(json.data)
	var gs: Dictionary = data.get("game_state", {})
	var world: Dictionary = data.get("world", {})
	var tick: int = int(gs.get("tick_count", 0))
	return {
		"timestamp": data.get("timestamp", "?"),
		"tick_count": tick,
		"season": TurnClock.season_at(tick),
		"season_display": TurnClock.display_name_at(tick),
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
	return migrate(json.data)


## Bring older save data up to SAVE_VERSION. Version 1 counted 8 turns per year: every tick and turn
## count is scaled to months, so ages, ship ages and timers keep their length in years.
static func migrate(data: Dictionary) -> Dictionary:
	if int(data.get("version", 1)) >= SAVE_VERSION:
		return data
	var out := data.duplicate(true)
	if out.has("game_state"):
		out["game_state"] = _scale_ticks(out["game_state"])
	out["version"] = SAVE_VERSION
	return out


static func _scale_ticks(value: Variant, key: String = "") -> Variant:
	if value is Dictionary:
		var out := {}
		for k in value:
			out[k] = _scale_ticks(value[k], str(k))
		return out
	if value is Array:
		return (value as Array).map(func(v): return _scale_ticks(v, key))
	var is_time := key == "tick" or key == "tick_count" or key.ends_with("_tick") or key.ends_with("_turns")
	if is_time and (value is int or value is float) and value >= 0:
		return roundi(float(value) * TurnClock.TICKS_PER_YEAR / V1_TICKS_PER_YEAR)
	return value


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
	var player: Player = GameState.get_local_player()
	var data := {
		"tick_count": GameState.tick_count,
		"season": GameState.season,
		"resources": {},
		"langhus_population": 0,
		"active_langhus_slots": [],
		"ship_colors": {},
		"fleet": GameState.serialize_fleet(),
		"exploration": GameState.serialize_exploration(),
	}
	var family_states := {}
	for pid in GameState.players.ids():
		var owner: Player = GameState.get_player(pid)
		owner.sync_families()
		family_states[pid] = {"population": owner.langhus_population,
			"slots": owner.active_langhus_slots.duplicate(),
			"families": owner.families_to_array(), "serial": owner.family_serial,
			"departed": owner.departed_people_to_array()}
	data["family_states"] = family_states
	if player:
		data.resources = player.resources.duplicate()
		data.langhus_population = player.langhus_population
		data.active_langhus_slots = player.active_langhus_slots.keys()
		player.sync_families()
		data.families = player.families_to_array()
		data.family_serial = player.family_serial
		data.ship_colors = {
			"sail_1": player.sail_color_1,
			"sail_2": player.sail_color_2,
			"top_strake": player.top_strake_color,
			"stem_ornament": player.stem_ornament_color,
			"preferred_wood_type": player.preferred_wood_type,
		}
	return data


static func _serialize_world(world_grid: Node, height_offset: float = 0.0) -> Dictionary:
	var grid_size = world_grid.grid_size
	var terrain_data: Array = []
	var height_data: Array = []
	for x in range(grid_size):
		var terrain_row: Array = []
		var height_row: Array = []
		for y in range(grid_size):
			var pos = Vector2i(x, y)
			terrain_row.append(world_grid.get_terrain_at(pos))
			var h: float = world_grid.get_height_at(pos) - height_offset
			height_row.append(h)
		terrain_data.append(terrain_row)
		height_data.append(height_row)
	var settlements: Array = []
	if world_grid is WorldGrid:
		for s in world_grid.settlement_tiles:
			settlements.append([s.x, s.y])
	return {
		"seed": world_grid.world_seed,
		"grid_size": grid_size,
		"tile_size": world_grid.TILE_SIZE,
		"terrain": terrain_data,
		"heights": height_data,
		"settlements": settlements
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
	var settlements = world.get("settlements", [])
	if world_grid is WorldGrid and settlements.size() > 0:
		world_grid.settlement_tiles.clear()
		for s in settlements:
			if s is Array and s.size() >= 2:
				world_grid.settlement_tiles.append(Vector2i(int(s[0]), int(s[1])))
		var human_idx: int = -1 if GameSession.pending_load_ai_observation else 0
		GameSession.setup_for_custom_world(world_grid, human_idx)
