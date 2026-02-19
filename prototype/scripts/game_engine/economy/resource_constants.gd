extends RefCounted
class_name ResourceConstants
## String constants for resources – avoids magic strings. Use these instead of raw strings.
## Values are snake_case for JSON/data compatibility.

# --- Category (resource type group) ---
class Category:
	const WOOD := "wood"
	const METAL := "metal"
	const TEXTILE := "textile"
	const CHEMICAL := "chemical"
	const SHIP_PARTS := "ship_parts"

# --- Resource IDs (all resources in flat list) ---
class Id:
	# Raw
	const HARD_WOOD_LOG := "hard_wood_log"
	const HARD_WOOD_ROOTS := "hard_wood_roots"
	const BOG_IRON := "bog_iron"
	const WOOL_RAW := "wool_raw"
	const FLAX := "flax"
	const SOFT_WOOD_LOG := "soft_wood_log"
	# Refined
	const IRON := "iron"
	const HARD_WOOD_PLANKS := "hard_wood_planks"
	const WOOL_YARN := "wool_yarn"
	const WOVEN_CLOTH := "woven_cloth"
	const TAR := "tar"
	const ROPE := "rope"
	# Components
	const IRON_NAILS := "iron_nails"
	const OARS := "oars"
	const SAIL := "sail"

# --- Gather method (how raw materials are obtained) ---
class GatherMethod:
	const LOGGING := "logging"
	const FORAGING := "foraging"
	const EXTRACTION := "extraction"
	const SHEARING := "shearing"
	const HARVESTING := "harvesting"

# --- Source (where raw materials come from) ---
class Source:
	const FOREST := "forest"
	const BOG_IRON_PIT := "bog_iron_pit"
	const SHEEP := "sheep"
	const FARMING := "farming"

# --- Building ID (produced_in) ---
class Building:
	const FURNACE := "furnace"
	const SAWPIT := "sawpit"
	const SPINNING_HUT := "spinning_hut"
	const WEAVING_HUT := "weaving_hut"
	const TAR_KILN := "tar_kiln"
	const ROPEWALK := "ropewalk"
	const SMITHY := "smithy"
	const CARPENTRY := "carpentry"
	const SAILMAKER := "sailmaker"

# --- Seasonal (optional, for raw materials) ---
class Seasonal:
	const SUMMER := "summer"
