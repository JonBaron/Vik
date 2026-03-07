extends RefCounted
class_name TileType
## Domain model for a single terrain/tile type. Replaces terrain_types entries from terrain.json.

var Id: String
var Name: String
var NameEn: String
var Category: String
var Traversable: bool
var Buildable: bool
var resource_ids: Array  # Resource IDs available on this tile type (avoids shadowing Resources class)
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
	Traversable = p_traversable
	Buildable = p_buildable
	resource_ids = p_resources.duplicate()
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
		"traversable": Traversable,
		"buildable": Buildable,
		"resources": resource_ids.duplicate(),
		"allowed_buildings": AllowedBuildings.duplicate(),
		"texture": TextureId,
		"description": Description,
		"foliage": Foliage.duplicate(),
		"foliage_density": FoliageDensity
	}
	if Steep:
		d["steep"] = true
	return d
