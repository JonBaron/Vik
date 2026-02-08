extends Node
## Autoload: Loads all JSON game data at startup

# Loaded data (terrain from Tiles domain, no duplicate cache)
var terrain_config: Dictionary = {}
var resources: Dictionary = {}
var ships: Dictionary = {}
var generation_config: Dictionary = {}

# Path to GameData folder (relative to project root)
const DATA_PATH = "res://data/"


func _load_json(filename: String) -> Variant:
	var path = DATA_PATH + filename
	if not FileAccess.file_exists(path):
		push_warning("GameData: File not found: " + path)
		return null
	
	var file = FileAccess.open(path, FileAccess.READ)
	if not file:
		push_error("GameData: Could not open: " + path)
		return null
	
	var json = JSON.new()
	var error = json.parse(file.get_as_text())
	file.close()
	
	if error != OK:
		push_error("GameData: JSON parse error in %s: %s" % [filename, json.get_error_message()])
		return null
	
	return json.data


# Helper functions to get data
func get_terrain(terrain_id: String) -> Dictionary:
	var t = Tiles.get_by_id(terrain_id)
	return t.to_dict() if t else {}


func get_resource(resource_id: String) -> Dictionary:
	return resources.get(resource_id, {})


func get_terrain_height_range(terrain_id: String) -> Vector2:
	var terrain = get_terrain(terrain_id)
	return Vector2(
		terrain.get("height_min", 0),
		terrain.get("height_max", 10)
	)


