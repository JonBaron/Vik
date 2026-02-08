extends RefCounted
class_name Tiles
## Static namespace for all tile/terrain types. Replaces terrain_types from terrain.json.

# Water
static var DeepSea: TileType
static var Coast: TileType
static var River: TileType

# Shore
static var Beach: TileType
static var FjordShore: TileType
static var RiverBank: TileType

# Forest
static var HardWoodForest: TileType
static var SoftWoodForest: TileType
static var MixedForest: TileType

# Open / wetland / elevated
static var Bog: TileType
static var Meadow: TileType
static var Farmland: TileType
static var Mountain: TileType
static var Clearing: TileType

static var _by_id: Dictionary = {}
static var _all: Array[TileType] = []


static func _static_init() -> void:
	if _by_id.size() > 0:
		return
	DeepSea = TileType.new(
		"deep_sea", "Dyphav", "Deep Sea", "water",
		-50.0, -15.0, false, false,
		["fish"], [],
		"water_deep",
		"Dypt hav. Kan ikke bygges på, men gir tilgang til fiske med båt."
	)
	Coast = TileType.new(
		"coast", "Kystfarvann", "Coastal Waters", "water",
		-15.0, -2.0, false, false,
		["fish"], [],
		"water_shallow",
		"Grunt kystvann. Fiske uten båt mulig."
	)
	Beach = TileType.new(
		"beach", "Strand", "Beach", "shore",
		-1.0, 2.0, true, true,
		[], ["shipyard", "fishing_hut", "dock"],
		"sand",
		"Sandstrand ved vannet. Perfekt for skipsbygging og landing."
	)
	FjordShore = TileType.new(
		"fjord_shore", "Fjordbredd", "Fjord Shore", "shore",
		0.0, 5.0, true, true,
		[], ["shipyard", "fishing_hut", "dock", "boathouse"],
		"rock_grass",
		"Bratt fjordside med dypt vann nær land. Ideelt for skip.",
		[], 0.0, true
	)
	HardWoodForest = TileType.new(
		"hard_wood_forest", "Eikeskog", "Oak Forest", "forest",
		8.0, 60.0, true, true,
		["hard_wood_log", "hard_wood_roots"], ["forest_camp", "foraging_ground", "charcoal_kiln"],
		"grass_forest",
		"Tett skog med eik og ask. Gir eiketømmer og naturlige kroker til spant.",
		["oak_tree", "ash_tree", "undergrowth"], 0.7
	)
	SoftWoodForest = TileType.new(
		"soft_wood_forest", "Barskog", "Pine Forest", "forest",
		20.0, 100.0, true, true,
		["soft_wood_log"], ["forest_camp", "tar_kiln", "charcoal_kiln"],
		"grass_pine",
		"Skog med furu og gran. Gir tømmer til brensel, tjære og generell konstruksjon.",
		["pine_tree", "spruce_tree"], 0.8
	)
	MixedForest = TileType.new(
		"mixed_forest", "Blandingsskog", "Mixed Forest", "forest",
		10.0, 70.0, true, true,
		["soft_wood_log", "hard_wood_log"], ["forest_camp", "foraging_ground", "tar_kiln", "charcoal_kiln"],
		"grass_forest",
		"Skog med både bartre og løvtre.",
		["oak_tree", "pine_tree", "birch_tree"], 0.6
	)
	Bog = TileType.new(
		"bog", "Myr", "Bog", "wetland",
		1.0, 8.0, true, true,
		["bog_iron"], ["bog_iron_pit"],
		"mud_wet",
		"Våtmark med myrmalm. Eneste kilde til jernproduksjon.",
		["reeds", "dead_tree"], 0.3
	)
	Meadow = TileType.new(
		"meadow", "Eng", "Meadow", "open",
		2.0, 20.0, true, true,
		["flax", "wool_raw"], ["sheep_pasture", "flax_field", "longhouse", "village"],
		"grass_meadow",
		"Åpen eng. Perfekt for beite og dyrking av lin.",
		["flowers", "grass_tufts"], 0.2
	)
	Farmland = TileType.new(
		"farmland", "Åkerland", "Farmland", "open",
		2.0, 15.0, true, true,
		["grain", "flax"], ["farm", "flax_field", "grain_field", "barn"],
		"dirt_farmland",
		"Fruktbar jord egnet for jordbruk."
	)
	Mountain = TileType.new(
		"mountain", "Fjell", "Mountain", "elevated",
		65.0, 130.0, false, false,
		["stone", "ore"], [],
		"rock_mountain",
		"Bratte vestlandsfjell. Kan ikke bygges på eller krysses.",
		["rocks", "snow_patches"], 0.2
	)
	River = TileType.new(
		"river", "Elv", "River", "water",
		-3.0, 0.0, false, false,
		["fish"], [],
		"water_river",
		"Ferskvannselv med fisk."
	)
	RiverBank = TileType.new(
		"river_bank", "Elvebredd", "River Bank", "shore",
		0.0, 5.0, true, true,
		[], ["fishing_hut", "mill", "dock"],
		"grass_riverbank",
		"Land langs elven. Tilgang til ferskvann og fiske."
	)
	Clearing = TileType.new(
		"clearing", "Lysning", "Clearing", "open",
		5.0, 30.0, true, true,
		[], ["all_village_buildings"],
		"grass_clearing",
		"Åpen plass i skogen. Kan bygge de fleste bygninger.",
		["stumps", "grass_tufts"], 0.1
	)
	_all.clear()
	for t in [DeepSea, Coast, Beach, FjordShore, HardWoodForest, SoftWoodForest, MixedForest, Bog, Meadow, Farmland, Mountain, River, RiverBank, Clearing]:
		_all.append(t)
	for t in _all:
		_by_id[t.Id] = t


static func get_by_id(id: String) -> TileType:
	_static_init()
	return _by_id.get(id, null)


static func get_all() -> Array[TileType]:
	_static_init()
	return _all.duplicate()
