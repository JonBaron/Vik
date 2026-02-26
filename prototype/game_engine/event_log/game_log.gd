extends RefCounted
class_name GameLog
## Game log: records all player actions as JSON (like chess notation).
## One JSON file per session. Used for replay, debugging, and analysis.

var _file_path: String = ""
var _moves: Array = []


## Open a new log session. Creates user://logs/ and a timestamped JSON file.
func open_session() -> void:
	var timestamp = Time.get_datetime_string_from_system().replace(":", "-").replace(" ", "_")
	DirAccess.make_dir_recursive_absolute("user://logs")
	_file_path = "user://logs/game_%s.json" % timestamp
	_moves.clear()
	_write_file()


## Log a move (player action). Call from perform_action.
func log_move(player_id: String, action: String, data: Dictionary = {}) -> void:
	var move := {
		"tick": GameState.tick_count if GameState else 0,
		"season": _season_name(GameState.season if GameState else 0),
		"player_id": player_id,
		"action": action,
		"data": data,
		"timestamp": Time.get_datetime_string_from_system()
	}
	_moves.append(move)
	_write_file()


func _season_name(season: int) -> String:
	const names: Array[String] = ["winter", "spring", "summer", "autumn"]
	return names[clampi(season, 0, 3)]


func _write_file() -> void:
	if _file_path.is_empty():
		return
	var file = FileAccess.open(_file_path, FileAccess.WRITE)
	if not file:
		push_error("GameLog: Could not open log file at %s" % _file_path)
		return
	file.store_string(JSON.stringify(_moves, "\t"))
	file.close()


## Close the session. Keeps file; stops logging.
func close_session() -> void:
	_file_path = ""
	_moves.clear()
