extends RefCounted
class_name TileType
## Domain model for a single terrain/tile type. Replaces terrain_types entries from terrain.json.

var Id: String
var Name: String
var NameEn: String
var Category: String
var HeightMin: float
var HeightMax: float
var Traversable: bool
var Buildable: bool
var Resources: Array
var AllowedBuildings: Array
var TextureId: String
var Description: String
var Foliage: Array
var FoliageDensity: float
var Steep: bool


func _init(
	p_id: String,
	p_name: String,
	p_name_en: String,
	p_category: String,
	p_height_min: float,
	p_height_max: float,
	p_traversable: bool,
	p_buildable: bool,
	p_resources: Array,
	p_allowed_buildings: Array,
	p_texture: String,
	p_description: String,
	p_foliage: Array = [],
	p_foliage_density: float = 0.0,
	p_steep: bool = false
) -> void:
	Id = p_id
	Name = p_name
	NameEn = p_name_en
	Category = p_category
	HeightMin = p_height_min
	HeightMax = p_height_max
	Traversable = p_traversable
	Buildable = p_buildable
	Resources = p_resources.duplicate()
	AllowedBuildings = p_allowed_buildings.duplicate()
	TextureId = p_texture
	Description = p_description
	Foliage = p_foliage.duplicate()
	FoliageDensity = p_foliage_density
	Steep = p_steep


func to_dict() -> Dictionary:
	var d: Dictionary = {
		"id": Id,
		"name": Name,
		"name_en": NameEn,
		"category": Category,
		"height_min": HeightMin,
		"height_max": HeightMax,
		"traversable": Traversable,
		"buildable": Buildable,
		"resources": Resources.duplicate(),
		"allowed_buildings": AllowedBuildings.duplicate(),
		"texture": TextureId,
		"description": Description,
		"foliage": Foliage.duplicate(),
		"foliage_density": FoliageDensity
	}
	if Steep:
		d["steep"] = true
	return d
