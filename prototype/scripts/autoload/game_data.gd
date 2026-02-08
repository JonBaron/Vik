extends Node
## Autoload: Loads all JSON game data at startup

# Loaded data dictionaries
var terrain_types: Dictionary = {}
var terrain_config: Dictionary = {}
var buildings: Dictionary = {}
var resources: Dictionary = {}
var ships: Dictionary = {}
var generation_config: Dictionary = {}

# Path to GameData folder (relative to project root)
const DATA_PATH = "res://data/"


func _ready() -> void:
	_load_all_data()
	print("GameData: Loaded %d terrain types, %d buildings, %d resources" % [
		terrain_types.size(),
		buildings.size(),
		resources.size()
	])


func _load_all_data() -> void:
	# Terrain types from domain model (Tiles), not from JSON
	for t in Tiles.get_all():
		terrain_types[t.Id] = t.to_dict()
	# Load terrain.json for config only (rendering, procedural_generation, etc.)
	var terrain_data = _load_json("terrain.json")
	if terrain_data:
		terrain_config = terrain_data
		generation_config = terrain_data.get("procedural_generation", {})
	
	# Load buildings.json
	var buildings_data = _load_json("buildings.json")
	if buildings_data:
		for building in buildings_data.get("buildings", []):
			buildings[building.id] = building
	
	# Load resources.json
	var resources_data = _load_json("resources.json")
	if resources_data:
		for category in ["raw_materials", "refined_materials", "components"]:
			for resource in resources_data.get(category, []):
				resources[resource.id] = resource
	
	# Ships are now generated procedurally by ShipDesignParams
	# No ships.json needed - calibrated to Osebergskipet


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
	return terrain_types.get(terrain_id, {})


func get_building(building_id: String) -> Dictionary:
	return buildings.get(building_id, {})


func get_resource(resource_id: String) -> Dictionary:
	return resources.get(resource_id, {})


func get_terrain_height_range(terrain_id: String) -> Vector2:
	var terrain = get_terrain(terrain_id)
	return Vector2(
		terrain.get("height_min", 0),
		terrain.get("height_max", 10)
	)


func get_allowed_buildings(terrain_id: String) -> Array:
	var terrain = get_terrain(terrain_id)
	return terrain.get("allowed_buildings", [])


func can_build_on_terrain(building_id: String, terrain_id: String) -> bool:
	var allowed = get_allowed_buildings(terrain_id)
	if "all_village_buildings" in allowed:
		return true
	return building_id in allowed
