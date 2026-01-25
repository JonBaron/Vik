extends RefCounted
class_name ShipNameGenerator
## Generates unique Norse ship names from a predefined list

static var _names: Array = []
static var _used_names: Array = []
static var _loaded: bool = false


static func _load_names() -> void:
	if _loaded:
		return
	
	# Try multiple paths since GameData is outside the Godot project folder
	var paths = [
		"res://../GameData/ship_names.json",
		"res://GameData/ship_names.json"
	]
	
	var file: FileAccess = null
	for path in paths:
		file = FileAccess.open(path, FileAccess.READ)
		if file:
			break
	
	if not file:
		push_warning("ShipNameGenerator: Could not load ship_names.json")
		_names = ["Skip", "Båt", "Fartøy"]  # Fallback
		_loaded = true
		return
	
	var json = JSON.new()
	var error = json.parse(file.get_as_text())
	file.close()
	
	if error != OK:
		push_warning("ShipNameGenerator: Failed to parse ship_names.json")
		_names = ["Skip", "Båt", "Fartøy"]
		_loaded = true
		return
	
	var data = json.data
	var ship_names = data.get("ship_names", [])
	
	for entry in ship_names:
		if entry is Dictionary and entry.has("name"):
			_names.append(entry.name)
		elif entry is String:
			_names.append(entry)
	
	print("ShipNameGenerator: Loaded %d ship names" % _names.size())
	_loaded = true


## Get a random unique ship name
static func get_unique_name() -> String:
	_load_names()
	
	# If all names are used, reset
	if _used_names.size() >= _names.size():
		print("ShipNameGenerator: All names used, resetting list")
		_used_names.clear()
	
	# Find an unused name
	var available_names: Array = []
	for n in _names:
		if n not in _used_names:
			available_names.append(n)
	
	if available_names.is_empty():
		return "Skip_%d" % randi()
	
	# Pick a random name
	var name = available_names[randi() % available_names.size()]
	_used_names.append(name)
	
	return name


## Reset the used names list (e.g., for a new game)
static func reset() -> void:
	_used_names.clear()


## Get the number of available names
static func get_available_count() -> int:
	_load_names()
	return _names.size() - _used_names.size()
