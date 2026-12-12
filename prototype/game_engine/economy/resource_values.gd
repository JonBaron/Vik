extends RefCounted
class_name ResourceValues
## Public base prices in silver. Local barter still uses the ratio between them.
## Raw materials: 2. Refined: 4. A sail is two cloth, so 8.

const ResourceConstants = preload("res://game_engine/economy/resource_constants.gd")
const Resources = preload("res://game_engine/economy/resources.gd")

# Raw materials: lumber, crops, fish, wool, bog_iron
const BASE_VALUE_RAW := 2
# Refined: cloth, planks, iron, ship_parts. A sail is two cloth.
const BASE_VALUE_REFINED := 4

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


## Returns base relative value for a resource. 0 if unknown.
static func get_base_silver_value(resource_id: String) -> int:
	if resource_id == ResourceConstants.Id.SAIL:
		return BASE_VALUE_REFINED * ResourceConstants.SAIL_CLOTH_PER_UNIT
	if resource_id in RAW_IDS:
		return BASE_VALUE_RAW
	if resource_id in REFINED_IDS:
		return BASE_VALUE_REFINED
	return 0


## Physical non-food goods eligible for barter.
static func get_tradeable_resources() -> Array:
	var out: Array = []
	for rt in Resources.get_all():
		if is_tradeable(rt.id):
			out.append(rt.id)
	return out


## Returns true if the resource is valid for local trade (has a base value, and is not food).
static func is_tradeable(resource_id: String) -> bool:
	return resource_id not in ResourceConstants.FOOD_IDS and get_base_silver_value(resource_id) > 0


## Honor and silver are balances. They are not loaded, raided or stored as cargo.
static func is_cargo(resource_id: String) -> bool:
	return resource_id != ResourceConstants.Id.HONOR and resource_id != ResourceConstants.Id.SILVER
