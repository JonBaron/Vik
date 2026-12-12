extends Node
## Autoload: per-player session logs plus a short global diagnostic buffer.
##
## Player lines go to that player's ring buffer and, in debug builds outside the web
## export, to user://logs/spill_<tid>_<unik_id>/player_N.txt. Godot maps user:// to
## the app data folder. On Linux that is ~/.local/share/godot/app_userdata/Vik/logs/.
## A new game starts a new folder. Loading a save starts a new folder and records
## the save path in the header. Release and web builds keep the memory buffer and
## write no text files. The folder name does not use the game RNG.
##
## ObserverLog.log() stays the global diagnostic channel (turn banners, tile map).
## ObserverLog.log_player() / log_players() attribute a line by stable player id.
## message_logged and get_all() still feed the existing panel and the simulator.
## recent() and player_message_logged are the per-player read contract. Rendering
## reads memory, not the text files.

## Emitted for every new log line. The in-game panel and the simulator listen to this.
signal message_logged(text: String)
## Emitted for a line that belongs to one player. text includes the year and turn.
signal player_message_logged(player_id: String, text: String)

## Last N lines kept in memory, globally and per player.
const MAX_LINES: int = 200

var _lines: Array[String] = []
var _player_lines: Dictionary = {}
var _player_files: Dictionary = {}
var _debug_file: FileAccess = null
var _session_dir: String = ""
var _pending_load: String = ""
var _load_note: String = ""
var _files_enabled: bool = false
var _session_serial: int = 0


## True only when this run may create text files.
func _can_write() -> bool:
	return _files_enabled and OS.get_name() != "Web"


func _ready() -> void:
	_files_enabled = OS.is_debug_build() and OS.get_name() != "Web"


## Debug builds write files. Tests use this to force either side. Web never writes.
func set_file_writing(enabled: bool) -> void:
	if OS.get_name() == "Web":
		_files_enabled = false
		return
	_files_enabled = enabled


## The next begin_session records this save path and does not continue the old folder.
func expect_loaded_save(path: String) -> void:
	_pending_load = path


## user:// path of the current session folder, or "" before the first session.
func session_directory() -> String:
	return _session_dir


## user:// path of this player's text file in the current session.
func player_log_path(player_id: String) -> String:
	if _session_dir.is_empty() or player_id.is_empty():
		return ""
	return "%s/%s" % [_session_dir, _file_name(player_id)]


## Last lines for one player, newest at the end. Empty when the id is unknown.
func recent(player_id: String, limit: int = 50) -> Array[String]:
	var stored: Array = _player_lines.get(player_id, [])
	var out: Array[String] = []
	var start := maxi(0, stored.size() - maxi(0, limit))
	for i in range(start, stored.size()):
		out.append(str(stored[i]))
	return out


## Close the previous session and open a new folder. Does not delete old folders.
func begin_session() -> void:
	_close_files()
	_lines.clear()
	_player_lines.clear()
	_load_note = _pending_load
	_pending_load = ""
	_session_serial += 1
	_session_dir = "user://logs/%s" % _unique_folder()
	if not _can_write():
		return
	DirAccess.make_dir_recursive_absolute(_session_dir)
	_open_debug()
	ensure_player_files()


## Create a header-only file for every current player. Later lines append.
func ensure_player_files() -> void:
	if not _can_write() or _session_dir.is_empty() or not is_instance_valid(GameSession):
		return
	for p in GameSession.players:
		if p and not str(p.id).is_empty():
			_open_player(str(p.id))


## Global diagnostic line. It is not copied into a player file.
func log(msg: String) -> void:
	_ensure_session()
	_append_log(msg)


## One society's line. An empty id falls back to the global channel.
func log_player(player_id: String, msg: String) -> void:
	if player_id.is_empty():
		self.log(msg)
		return
	_ensure_session()
	var line := _stamp(msg)
	_push_player(player_id, line)
	_write_player(player_id, line)
	player_message_logged.emit(player_id, line)
	_append_log(msg)


## The same line on every named society, and once on the global channel.
func log_players(player_ids: Array, msg: String) -> void:
	var unique: Array[String] = []
	for raw in player_ids:
		var pid := str(raw)
		if pid.is_empty() or unique.has(pid):
			continue
		unique.append(pid)
	if unique.is_empty():
		self.log(msg)
		return
	_ensure_session()
	var line := _stamp(msg)
	for pid in unique:
		_push_player(pid, line)
		_write_player(pid, line)
		player_message_logged.emit(pid, line)
	_append_log(msg)


func _append_log(msg: String) -> void:
	_lines.append(msg)
	if _lines.size() > MAX_LINES:
		_lines = _lines.slice(_lines.size() - MAX_LINES)
	message_logged.emit(msg)
	if _debug_file:
		_debug_file.store_line(msg)
		_debug_file.flush()


## Return all buffered global lines joined as a single string (for initial panel fill).
func get_all() -> String:
	return "\n".join(_lines)


## Clear the in-memory global buffer. Player buffers and files stay.
func clear() -> void:
	_lines.clear()


## Dump ASCII tile map at session start. Events and ships reference (x,y) tile coords.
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
	if what == NOTIFICATION_PREDELETE:
		_close_files()


func _ensure_session() -> void:
	if _session_dir.is_empty():
		begin_session()


func _stamp(msg: String) -> String:
	if not is_instance_valid(GameState):
		return msg
	return "år %d tur %d · %s" % [GameState.get_year(), GameState.tick_count, msg]


func _push_player(player_id: String, line: String) -> void:
	var buf: Array = _player_lines.get(player_id, [])
	buf.append(line)
	if buf.size() > MAX_LINES:
		buf = buf.slice(buf.size() - MAX_LINES)
	_player_lines[player_id] = buf


func _seed() -> int:
	if is_instance_valid(GameState) and GameState.world_grid != null:
		return int(GameState.world_grid.world_seed)
	return 0


func _player_name(player_id: String) -> String:
	if is_instance_valid(GameSession):
		for p in GameSession.players:
			if p and str(p.id) == player_id:
				return str(p.display_name)
	if is_instance_valid(GameState):
		return GameState.get_player_display_name(player_id)
	return player_id


func _file_name(player_id: String) -> String:
	if is_instance_valid(GameSession):
		for i in GameSession.players.size():
			var p = GameSession.players[i]
			if p and str(p.id) == player_id:
				return "player_%d.txt" % (i + 1)
	return "player_%s.txt" % player_id.replace("/", "_")


func _unique_folder() -> String:
	var stamp := Time.get_datetime_string_from_system().replace(":", "").replace("-", "").replace(" ", "T")
	var base := "spill_%s_%d" % [stamp, Time.get_ticks_msec()]
	var candidate := base
	var extra := 0
	while DirAccess.dir_exists_absolute("user://logs/%s" % candidate):
		extra += 1
		candidate = "%s_%d_%d" % [base, _session_serial, extra]
	return candidate


func _open_debug() -> void:
	_debug_file = FileAccess.open("%s/debug.txt" % _session_dir, FileAccess.WRITE)
	if _debug_file == null:
		push_warning("ObserverLog: could not open %s/debug.txt" % _session_dir)
		return
	_debug_file.store_line("# Debuglogg (global diagnostikk)")
	_debug_file.store_line("# seed: %d" % _seed())
	_debug_file.store_line("# økt: %s" % _session_dir.get_file())
	_debug_file.store_line("# mappe: %s" % _session_dir)
	if not _load_note.is_empty():
		_debug_file.store_line("# lastet fra: %s" % _load_note)
	_debug_file.store_line("# -----------------------------------------------")
	_debug_file.flush()


func _open_player(player_id: String) -> FileAccess:
	if _player_files.has(player_id) and _player_files[player_id] != null:
		return _player_files[player_id]
	if not _can_write() or _session_dir.is_empty():
		return null
	var path := player_log_path(player_id)
	var exists := FileAccess.file_exists(path)
	var handle := FileAccess.open(path, FileAccess.READ_WRITE if exists else FileAccess.WRITE)
	if handle == null:
		push_warning("ObserverLog: could not open %s" % path)
		return null
	if exists:
		handle.seek_end()
	else:
		handle.store_line("# Spillerlogg")
		handle.store_line("# seed: %d" % _seed())
		handle.store_line("# player_id: %s" % player_id)
		handle.store_line("# name: %s" % _player_name(player_id))
		handle.store_line("# fil: %s" % path.get_file())
		handle.store_line("# økt: %s" % _session_dir.get_file())
		if not _load_note.is_empty():
			handle.store_line("# lastet fra: %s" % _load_note)
		handle.store_line("# -----------------------------------------------")
		handle.flush()
	_player_files[player_id] = handle
	return handle


func _write_player(player_id: String, line: String) -> void:
	var handle := _open_player(player_id)
	if handle == null:
		return
	handle.store_line(line)
	handle.flush()


func _close_files() -> void:
	if _debug_file:
		_debug_file.close()
		_debug_file = null
	for key in _player_files.keys():
		var handle = _player_files[key]
		if handle:
			handle.close()
	_player_files.clear()
