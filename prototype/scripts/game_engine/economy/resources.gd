extends RefCounted
class_name Resources
## Static registry of resource types. Aligned with langhus slots (SlotLumber → lumber, etc.).
## Raw: lumber, crops, wool, bog_iron. Produced: honor, planks, cloth, iron, ship_parts.

const ResourceType = preload("res://scripts/game_engine/economy/resource_type.gd")
const ResourceConstants = preload("res://scripts/game_engine/economy/resource_constants.gd")

static var _by_id: Dictionary = {}
static var _all: Array = []


static func _static_init() -> void:
	if _by_id.size() > 0:
		return
	var C = ResourceConstants.Category
	var I = ResourceConstants.Id
	var S = ResourceConstants.Source
	var G = ResourceConstants.GatherMethod
	var B = ResourceConstants.Building

	# Raw (gathered) – match langhus slots
	var list: Array = []
	list.append(ResourceType.new(I.LUMBER, "Tømmer", C.WOOD, "Eik tømmer og kroker fra skog. Grunnlag for planker og skip.", S.FOREST, G.LOGGING))
	list.append(ResourceType.new(I.CROPS, "Avling", C.TEXTILE, "Lin og korn fra gård. Brukes til tau og mat.", S.FARMING, G.HARVESTING))
	list.append(ResourceType.new(I.WOOL, "Rå ull", C.TEXTILE, "Ull fra sau. Spinnes og veves til stoff.", S.SHEEP, G.SHEARING))
	list.append(ResourceType.new(I.BOG_IRON, "Myrmalm", C.METAL, "Jernoksid fra myr. Smeltes til jern i smie.", S.BOG_IRON_PIT, G.EXTRACTION))

	# Produced (from slot activity)
	list.append(ResourceType.new(I.HONOR, "Ære", C.PRESTIGE, "Ære og anseelse. Kommer av jarlens ledelse og handlinger.", "", "", "", "", B.JARL, "jarl → honor"))
	list.append(ResourceType.new(I.PLANKS, "Eikplanker", C.WOOD, "Planker til skipsskrog.", "", "", "", I.LUMBER, B.CARPENTER, "1 lumber → 4 planks"))
	list.append(ResourceType.new(I.CLOTH, "Vevd stoff", C.TEXTILE, "Stoff til seil og klær.", "", "", "", I.WOOL, B.WEAVER, "2 wool → 1 cloth"))
	list.append(ResourceType.new(I.IRON, "Jern", C.METAL, "Smeltet jern. Til nagler og verktøy.", "", "", "", I.BOG_IRON, B.SMITH, "1 bog_iron → 1 iron"))
	list.append(ResourceType.new(I.SHIP_PARTS, "Skipsdeler", C.SHIP_PARTS, "Nagler, årer, seil, tau til skip.", "", "", "", I.PLANKS, B.SHIPBUILDER, "planks + iron + cloth → ship_parts"))

	_all.clear()
	for r in list:
		_all.append(r)
		_by_id[r.id] = r


static func get_by_id(id: String):
	_static_init()
	return _by_id.get(id, null)


static func get_all() -> Array:
	_static_init()
	return _all.duplicate()


static func get_resource_id_for_slot_name(slot_name: String) -> String:
	_static_init()
	return ResourceConstants.SLOT_TO_RESOURCE_ID.get(slot_name, "")
