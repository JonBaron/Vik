extends RefCounted
class_name Resources
## Static registry of resource types. Aligned with langhus slots (SlotLumber → lumber, etc.).
## Raw: lumber, crops, fish, wool, bog_iron. Produced: planks, cloth, iron, ship_parts, sail.
## Honor is collective prestige from voyages, not a produced or traded good.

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
	list.append(ResourceType.new(I.LUMBER, "Tømmer", C.WOOD, "Tømmer fra skogen. Grunnlag for planker og skip.", S.FOREST, G.LOGGING))
	list.append(ResourceType.new(I.CROPS, "Avling", C.TEXTILE, "Lin og korn fra gård. Brukes til tau og mat.", S.FARMING, G.HARVESTING))
	list.append(ResourceType.new(I.FISH, "Fisk", C.FOOD, "Fisk fra havet, fanget av fiskeskip. Mat.", S.SEA, G.FISHING))
	list.append(ResourceType.new(I.WOOL, "Rå ull", C.TEXTILE, "Ull fra sau. Spinnes og veves til stoff.", S.SHEEP, G.SHEARING))
	list.append(ResourceType.new(I.BOG_IRON, "Myrmalm", C.METAL, "Jernoksid fra myr. Smeltes til jern i smie.", S.BOG_IRON_PIT, G.EXTRACTION))

	# Produced (from slot activity)
	list.append(ResourceType.new(I.HONOR, "Ære", C.PRESTIGE, "Kollektiv anseelse opptjent gjennom sjøferder. Kan ikke handles.", "", "", "", "", "", "sjøferder → honor"))
	list.append(ResourceType.new(I.SILVER, "Sølv", C.CURRENCY, "Betalingsmiddel hos eieren. Ikke last, ikke produksjon, ikke byttevare.", "", "", "", "", "", ""))
	list.append(ResourceType.new(I.PLANKS, "Planker", C.WOOD, "Planker til skipsskrog.", "", "", "", I.LUMBER, B.CARPENTER, "2 lumber → 2 planks"))
	list.append(ResourceType.new(I.CLOTH, "Vevd stoff", C.TEXTILE, "Stoff til seil og klær.", "", "", "", I.WOOL, B.WEAVER, "2 wool → 2 cloth"))
	list.append(ResourceType.new(I.SAIL, "Seil", C.TEXTILE, "Seilenhet sydd av stoff. Monteres på skip senere.", "", "", "", I.CLOTH, B.SAILMAKER, "2 cloth → 1 sail"))
	list.append(ResourceType.new(I.IRON, "Jern", C.METAL, "Smeltet jern. Til nagler og verktøy.", "", "", "", I.BOG_IRON, B.SMITH, "2 bog_iron → 2 iron"))
	list.append(ResourceType.new(I.SHIP_PARTS, "Skipsdeler", C.SHIP_PARTS, "Nagler, årer og tau til skip.", "", "", "", I.LUMBER, B.SHIPBUILDER, "2 lumber → 2 ship_parts"))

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
