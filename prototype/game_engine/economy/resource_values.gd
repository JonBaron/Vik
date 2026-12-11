extends RefCounted
class_name ResourceValues
## Base silver (ære) values for resources. Honor = currency.
## Raw materials: 1, refined: 2.

const ResourceConstants = preload("res://game_engine/economy/resource_constants.gd")
const Resources = preload("res://game_engine/economy/resources.gd")

# Raw materials: lumber, crops, fish, wool, bog_iron
const BASE_VALUE_RAW := 1
# Refined: cloth, planks, iron, ship_parts
const BASE_VALUE_REFINED := 2
# Honor (ære/sølv) = currency, value 1 per unit
const BASE_VALUE_HONOR := 1

# Raw resource IDs
const RAW_IDS: Array[String] = [
	ResourceConstants.Id.LUMBER,
	ResourceConstants.Id.CROPS,
	ResourceConstants.Id.FISH,
	ResourceConstants.Id.WOOL,
	ResourceConstants.Id.BOG_IRON,
]

# Refined resource IDs
const REFINED_IDS: Array[String] = [
	ResourceConstants.Id.CLOTH,
	ResourceConstants.Id.PLANKS,
	ResourceConstants.Id.IRON,
	ResourceConstants.Id.SHIP_PARTS,
]


## Returns base silver value for a resource. 0 if unknown.
static func get_base_silver_value(resource_id: String) -> int:
	if resource_id == ResourceConstants.Id.HONOR:
		return BASE_VALUE_HONOR
	if resource_id in RAW_IDS:
		return BASE_VALUE_RAW
	if resource_id in REFINED_IDS:
		return BASE_VALUE_REFINED
	return 0


## Returns resource IDs that can be traded (excludes honor as currency).
## Honor is used to buy these; these are sold for honor.
static func get_tradeable_resources() -> Array:
	var out: Array = []
	for rt in Resources.get_all():
		if rt.id != ResourceConstants.Id.HONOR:
			out.append(rt.id)
	return out


## Returns true if the resource is valid for trade (has a base value).
static func is_tradeable(resource_id: String) -> bool:
	return get_base_silver_value(resource_id) > 0
