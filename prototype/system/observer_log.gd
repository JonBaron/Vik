extends Node
## Autoload: shared log buffer for in-game observer log UI.
## Call ObserverLog.log(msg) anywhere — it both prints to Godot output AND
## emits message_logged so the in-game log panel can update.
## In debug builds on non-web platforms, also writes to C:/Source/JonTech/Vik-code/ai-logg/<timestamp>.log
## Screenshots per turn are saved to a subfolder with the same name as the log file.

## Emitted for every new log line. World.gd connects this to update the UI panel.
signal message_logged(text: String)

## Last N lines kept in memory for initial panel population.
const MAX_LINES: int = 200

## Absolute path to log directory (debug builds only).
const LOG_DIR: String = "C:/Source/JonTech/Vik-code/ai-logg"

var _lines: Array[String] = []
var _file_path: String = ""
var _file: FileAccess = null
## Subfolder for turn screenshots — same name as log file without extension.
var _screenshot_dir: String = ""


## True only when file I/O is safe: debug build AND not running in a browser.
func _can_write_files() -> bool:
	return OS.is_debug_build() and OS.get_name() != "Web"


func _ready() -> void:
	if _can_write_files():
		_open_log_file()


## Log a message: print to Godot output, emit signal for in-game UI,
## and write to file in debug builds.
func log(msg: String) -> void:
	print(msg)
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
	_screenshot_dir = "%s/%s" % [LOG_DIR, stem]
	_file = FileAccess.open(_file_path, FileAccess.WRITE)
	if _file:
		_file.store_line("# AI Observer Log — %s" % Time.get_datetime_string_from_system())
		_file.store_line("# -----------------------------------------------")
		_file.flush()
		print("ObserverLog: writing to %s" % _file_path)
	else:
		push_warning("ObserverLog: could not open log file at %s" % _file_path)


## Save a screenshot to the turn-screenshot subfolder. Call each turn in observer mode.
## tick: the current turn number (used for filename). Must be awaited by caller or called as fire-and-forget coroutine.
func take_turn_screenshot(tick: int) -> void:
	if not _can_write_files() or _screenshot_dir.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(_screenshot_dir)
	await RenderingServer.frame_post_draw
	var vp := get_viewport()
	if not vp:
		return
	var img := vp.get_texture().get_image()
	var path := "%s/turn_%04d.png" % [_screenshot_dir, tick]
	var err := img.save_png(path)
	if err != OK:
		push_warning("ObserverLog: screenshot failed for turn %d (err %d)" % [tick, err])


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _file:
		_file.close()
		_file = null
