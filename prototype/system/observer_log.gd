extends Node
## Autoload: shared log buffer for in-game observer log UI.
## Call ObserverLog.log(msg) anywhere — emits message_logged for the in-game log panel,
## and writes to file in debug builds. Does NOT print to Godot output.
## In debug builds on non-web platforms, also writes to C:/Source/JonTech/Vik-code/ai-logg/<timestamp>.log
## At session start: dumps ASCII tile map. Events/ships reference (x,y) tile coords.

## Emitted for every new log line. World.gd connects this to update the UI panel.
signal message_logged(text: String)

## Last N lines kept in memory for initial panel population.
const MAX_LINES: int = 200

## Absolute path to log directory (debug builds only).
const LOG_DIR: String = "C:/Source/JonTech/Vik-code/ai-logg"

var _lines: Array[String] = []
var _file_path: String = ""
var _file: FileAccess = null


## True only when file I/O is safe: debug build AND not running in a browser.
func _can_write_files() -> bool:
	return OS.is_debug_build() and OS.get_name() != "Web"


func _ready() -> void:
	if _can_write_files():
		_open_log_file()


## Log a message: emit signal for in-game UI and write to file in debug builds.
## Does NOT print to Godot output (to avoid cluttering the editor console).
func log(msg: String) -> void:
	_append_log(msg)


func _append_log(msg: String) -> void:
	_lines.append(msg)
	if _lines.size() > MAX_LINES:
		_lines = _lines.slice(_lines.size() - MAX_LINES)
	message_logged.emit(msg)
	if _file:
		_file.store_line(msg)
		_file.flush()


## Return all buffered lines joined as a single string (for initial panel fill).
func get_all() -> String:
	return "\n".join(_lines)


## Clear in-memory buffer (does not affect the log file).
func clear() -> void:
	_lines.clear()


func _open_log_file() -> void:
	DirAccess.make_dir_recursive_absolute(LOG_DIR)
	var timestamp := Time.get_datetime_string_from_system().replace(":", "-").replace(" ", "_")
	var stem := "ai_%s" % timestamp
	_file_path = "%s/%s.log" % [LOG_DIR, stem]
	_file = FileAccess.open(_file_path, FileAccess.WRITE)
	if _file:
		_file.store_line("# AI Observer Log — %s" % Time.get_datetime_string_from_system())
		_file.store_line("# -----------------------------------------------")
		_file.flush()
	else:
		push_warning("ObserverLog: could not open log file at %s" % _file_path)


## Dump ASCII + JSON tile map at session start. Call when observer mode starts (after terrain generated).
## Events and ships reference (x,y) tile coords — use this map to locate them.
func log_tile_map(world_grid: Node) -> void:
	if not world_grid or not world_grid is WorldGrid:
		return
	var wg: WorldGrid = world_grid as WorldGrid
	var gs: int = wg.grid_size
	var terrain: Array = wg.terrain
	var settlement_tiles: Array = wg.settlement_tiles
	var settlement_by_pos: Dictionary = {}
	for i in settlement_tiles.size():
		settlement_by_pos[settlement_tiles[i]] = i

	# ASCII: one char per tile. D=deep_sea, C=coast, H=hard_wood, S=soft_wood, B=bog, M=meadow, F=farmland, R=rocks
	# Settlement centers: 0-9 for player index
	var terrain_char: Dictionary = {
		"deep_sea": "D", "coast": "C", "hard_wood_forest": "H", "soft_wood_forest": "S",
		"bog": "B", "meadow": "M", "farmland": "F", "rocks": "R"
	}
	var lines: Array[String] = []
	lines.append("")
	lines.append("=== Tile map (x,y) — hendelser/skip refererer til disse koordinater ===")
	lines.append("  D=dyphav C=kyst H=eikeskog S=barskog B=myr M=eng F=åkergard R=skjær 0-9=langhus (spiller)")
	lines.append("     x→ 0..%d" % (gs - 1))
	for y in range(gs):
		var row := ""
		for x in range(gs):
			var p := Vector2i(x, y)
			if p in settlement_by_pos:
				row += str(settlement_by_pos[p] % 10)
			else:
				var t: String = terrain[x][y] if x < terrain.size() and y < terrain[x].size() else "?"
				row += terrain_char.get(t, "?")
		lines.append("y%02d %s" % [y, row])
	lines.append("")
	for line in lines:
		_append_log(line)
	_append_log("")


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _file:
		_file.close()
		_file = null
