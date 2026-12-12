extends RefCounted
class_name ResourceConstants
## String constants for resources. Aligned with langhus slots (SlotLumber → lumber, etc.).
## Values are snake_case for JSON/data compatibility.

# --- Category ---
class Category:
	const WOOD := "wood"
	const METAL := "metal"
	const TEXTILE := "textile"
	const SHIP_PARTS := "ship_parts"
	const PRESTIGE := "prestige"
	const FOOD := "food"
	const CURRENCY := "currency"

# --- Resource IDs (match langhus slot outputs: SlotLumber → lumber, SlotSmith → iron, ...) ---
class Id:
	const LUMBER := "lumber"         # SlotLumber (tømmer)
	const CROPS := "crops"           # SlotFarmer (lin/korn)
	const FISH := "fish"             # Fishing ships (ShipUnit.TASK_FISH)
	const CLOTH := "cloth"           # SlotWeaver (vevd stoff)
	const SAIL := "sail"             # SlotSailmaker (seilenheter)
	const HONOR := "honor"           # Kollektiv anseelse fra sjøferder, ikke en arbeidsplass
	const SILVER := "silver"         # Betalingsmiddel. Ikke last, produksjon eller byttevare
	const PLANKS := "planks"         # SlotCarpenter (planker)
	const WOOL := "wool"             # SlotHearder (rå ull)
	const BOG_IRON := "bog_iron"     # SlotBogiron (myrmalm)
	const IRON := "iron"             # SlotSmith (smeltet jern)
	const SHIP_PARTS := "ship_parts" # SlotShipbuilder (nagler, årer, tau)

## Resources families eat, in the order they are eaten (fish first, it keeps worst). Food is not traded.
const FOOD_IDS: Array[String] = [Id.FISH, Id.CROPS]

# --- Gather method (raw materials) ---
class GatherMethod:
	const LOGGING := "logging"
	const HARVESTING := "harvesting"
	const SHEARING := "shearing"
	const EXTRACTION := "extraction"
	const FISHING := "fishing"

# --- Source (where raw comes from) ---
class Source:
	const FOREST := "forest"
	const FARMING := "farming"
	const SHEEP := "sheep"
	const BOG_IRON_PIT := "bog_iron_pit"
	const SEA := "sea"

# --- Building / slot (produced_in) ---
class Building:
	const LUMBER := "lumber"
	const FARMER := "farmer"
	const WEAVER := "weaver"
	const SAILMAKER := "sailmaker"
	const CARPENTER := "carpenter"
	const HEARDER := "hearder"
	const BOG_IRON := "bog_iron"
	const SMITH := "smith"
	const SHIPBUILDER := "shipbuilder"

# --- Langhus slot name (node name) → resource id ---
const SLOT_TO_RESOURCE_ID: Dictionary = {
	"SlotLumber": Id.LUMBER,
	"SlotLumber2": Id.LUMBER,
	"SlotFarmer": Id.CROPS,
	"SlotFarmer2": Id.CROPS,
	"SlotFarmer3": Id.CROPS,
	"SlotFarmer4": Id.CROPS,
	"SlotFarmer5": Id.CROPS,
	"SlotFarmer6": Id.CROPS,
	"SlotFarmer7": Id.CROPS,
	"SlotFarmer8": Id.CROPS,
	"SlotWeaver": Id.CLOTH,
	"SlotSailmaker": Id.SAIL,
	"SlotCarpenter": Id.PLANKS,
	"SlotHearder": Id.WOOL,
	"SlotBogiron": Id.BOG_IRON,
	"SlotSmith": Id.IRON,
	"SlotShipbuilder": Id.SHIP_PARTS,
}

## Farms in the order they open; SettlementEconomy.farmer_slots() gives the ones open for a population.
## The langhus UI shows the first three.
const FARMER_SLOTS: Array[String] = ["SlotFarmer", "SlotFarmer2", "SlotFarmer3", "SlotFarmer4", "SlotFarmer5",
	"SlotFarmer6", "SlotFarmer7", "SlotFarmer8"]

# --- Production chain: slot → {input_resource_id: amount_per_turn}, one input per unit produced
# (SettlementEconomy.RESOURCES_PER_SLOT_PER_TURN). Empty = no input (raw gathering).
## Cloth spent for one sail unit, and the most units one sailmaker makes in a month.
const SAIL_CLOTH_PER_UNIT := 2
const SAIL_UNITS_PER_TURN := 2

const SLOT_INPUT: Dictionary = {
	"SlotCarpenter": {Id.LUMBER: 2},
	"SlotShipbuilder": {Id.LUMBER: 2},
	"SlotWeaver": {Id.WOOL: 2},
	"SlotSmith": {Id.BOG_IRON: 2},
	"SlotSailmaker": {Id.CLOTH: SAIL_CLOTH_PER_UNIT},
}

# --- Refined resource → input needed. AI uses this to produce raw materials first.
const REFINED_TO_INPUT: Dictionary = {
	"planks": "lumber",
	"ship_parts": "lumber",
	"cloth": "wool",
	"sail": "cloth",
	"iron": "bog_iron",
}
