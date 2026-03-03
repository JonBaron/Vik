extends Node
## Autoload: shared log buffer for in-game observer log UI.
## Call ObserverLog.log(msg) anywhere — it both prints to Godot output AND
## emits message_logged so the in-game log panel can update.

## Emitted for every new log line. World.gd connects this to update the UI panel.
signal message_logged(text: String)

## Last N lines kept in memory for initial panel population.
const MAX_LINES: int = 200

var _lines: Array[String] = []


## Log a message: print to Godot output AND emit signal for in-game UI.
func log(msg: String) -> void:
	print(msg)
	_lines.append(msg)
	if _lines.size() > MAX_LINES:
		_lines = _lines.slice(_lines.size() - MAX_LINES)
	message_logged.emit(msg)


## Return all buffered lines joined as a single string (for initial panel fill).
func get_all() -> String:
	return "\n".join(_lines)


## Clear buffer.
func clear() -> void:
	_lines.clear()
