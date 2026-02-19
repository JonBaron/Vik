extends RefCounted
class_name Resources
## Static namespace for all resources (raw materials, refined materials, components).
## Flat list structure; everything is a resource.
## Use ResourceConstants for IDs, categories, and building/source/gather constants.

const ResourceType = preload("res://scripts/game_engine/economy/resource_type.gd")
const ResourceConstants = preload("res://scripts/game_engine/economy/resource_constants.gd")

static var _by_id: Dictionary = {}
static var _all: Array = []


static func _static_init() -> void:
	if _by_id.size() > 0:
		return
	var list: Array = []
	var C = ResourceConstants.Category
	var I = ResourceConstants.Id
	var S = ResourceConstants.Source
	var G = ResourceConstants.GatherMethod
	var B = ResourceConstants.Building
	var Sea = ResourceConstants.Seasonal
	# Raw materials
	list.append(ResourceType.new(
		I.HARD_WOOD_LOG,
		"Eiketømmer",
		C.WOOD,
		"Tømmer fra eik. Må tørkes før bruk. Grunnlag for planker til skip.",
		S.FOREST,
		G.LOGGING,
		""
	))
	list.append(ResourceType.new(
		I.HARD_WOOD_ROOTS,
		"Eikekroker",
		C.WOOD,
		"Naturlig buede trestykker fra røtter eller grener. Brukes til spant og knær i skipskonstruksjon. Må finnes, kan ikke lages.",
		S.FOREST,
		G.FORAGING,
		""
	))
	list.append(ResourceType.new(
		I.BOG_IRON,
		"Myrmalm",
		C.METAL,
		"Jernoksid hentet fra myrer. Må smeltes i blesterovn for å bli brukbart jern.",
		S.BOG_IRON_PIT,
		G.EXTRACTION,
		""
	))
	list.append(ResourceType.new(
		I.WOOL_RAW,
		"Rå ull",
		C.TEXTILE,
		"Ubehandlet ull fra sau. Må vaskes, kardes og spinnes før veving.",
		S.SHEEP,
		G.SHEARING,
		Sea.SUMMER
	))
	list.append(ResourceType.new(
		I.FLAX,
		"Lin",
		C.TEXTILE,
		"Linplante for produksjon av tau og stoff.",
		S.FARMING,
		G.HARVESTING,
		""
	))
	list.append(ResourceType.new(
		I.SOFT_WOOD_LOG,
		"Furutømmer",
		C.WOOD,
		"Tømmer fra furu eller gran. Brukes til tjæreproduksjon og generell konstruksjon.",
		S.FOREST,
		G.LOGGING,
		""
	))
	# Refined materials
	list.append(ResourceType.new(
		I.IRON,
		"Jern",
		C.METAL,
		"Smeltet jern fra myrmalm. Klart for smiing til nagler og verktøy.",
		"",
		"",
		"",
		I.BOG_IRON,
		B.FURNACE,
		"1 bog_iron → 1 iron"
	))
	list.append(ResourceType.new(
		I.HARD_WOOD_PLANKS,
		"Eikplanker",
		C.WOOD,
		"Planker kløyvd fra eiketømmer. Hovedmateriale i skipsskrog.",
		"",
		"",
		"",
		I.HARD_WOOD_LOG,
		B.SAWPIT,
		"1 hard_wood_log → 4 hard_wood_planks"
	))
	list.append(ResourceType.new(
		I.WOOL_YARN,
		"Ullgarn",
		C.TEXTILE,
		"Spunnet ull. Svært tidkrevende å produsere.",
		"",
		"",
		"",
		I.WOOL_RAW,
		B.SPINNING_HUT,
		"1 wool_raw → 1 wool_yarn"
	))
	list.append(ResourceType.new(
		I.WOVEN_CLOTH,
		"Vevd stoff",
		C.TEXTILE,
		"Vevd ullstoff. Brukes til klær og seil.",
		"",
		"",
		"",
		I.WOOL_YARN,
		B.WEAVING_HUT,
		"2 wool_yarn → 1 woven_cloth"
	))
	list.append(ResourceType.new(
		I.TAR,
		"Tjære",
		C.CHEMICAL,
		"Tjære for impregnering av skip og tau. Lages ved å brenne furu uten luft.",
		"",
		"",
		"",
		I.SOFT_WOOD_LOG,
		B.TAR_KILN,
		"10 soft_wood_log → 1 tar"
	))
	list.append(ResourceType.new(
		I.ROPE,
		"Tau",
		C.TEXTILE,
		"Tau for rigging og fortøyning.",
		"",
		"",
		"",
		I.FLAX,
		B.ROPEWALK,
		"2 flax → 1 rope"
	))
	# Components
	list.append(ResourceType.new(
		I.IRON_NAILS,
		"Jernnagler",
		C.SHIP_PARTS,
		"Smidde jernnagler for klinkbygging. Skuldelev 3 krever 1500 nagler.",
		"",
		"",
		"",
		I.IRON,
		B.SMITHY,
		"1 iron → 100 iron_nails"
	))
	list.append(ResourceType.new(
		I.OARS,
		"Årer",
		C.SHIP_PARTS,
		"Årer for robåter og skip. Lages av ask eller eik.",
		"",
		"",
		"",
		I.HARD_WOOD_LOG,
		B.CARPENTRY,
		"1 hard_wood_log → 2 oars"
	))
	list.append(ResourceType.new(
		I.SAIL,
		"Seil",
		C.SHIP_PARTS,
		"Ullseil (45 m² for Skuldelev 3). Ekstremt arbeidskrevende.",
		"",
		"",
		"",
		I.WOVEN_CLOTH,
		B.SAILMAKER,
		"40 woven_cloth → 1 sail"
	))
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
