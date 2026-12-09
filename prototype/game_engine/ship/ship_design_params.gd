class_name ShipDesignParams
extends RefCounted
## Ship design parameters - adjustable values for ship generation
##
## CALIBRATION REFERENCE: Osebergskipet (ca. 820 e.Kr.)
## - Lengde: 21.5m
## - Bredde: 5.0m (ratio: 23.3%)
## - 15 årepar
## - Fullt utviklet seilføring
## - Type: Karv
##
## Other historical references:
## - Gokstad (karv): 23.8m x 5.2m, 16 årepar, ratio 21.8%
## - Skuldelev 2 (langskip): 29.4m x 3.8m, 30 årepar, ratio 12.9%
##
## Generator calibration:
## - Karver (allsidige skip): ~23% bredde/lengde ratio
## - 1 rom = 2 spant (ribs). Minimum 1 rom. 1 rom = 1 lasterom.
## - Rom (rooms) ≠ årepar (oar pairs) - ca 1 årepar per 1.4m lengde

# Base dimensions
var length: float = 10.0
var beam: float = 2.5
## Number of "rom" (rooms). 1 rom = 2 spant. Minimum 1. Ship is built by spant internally.
var rom: int = 4
## Derived: number of ribs (spant) used for mesh generation. Do not set; use rom.
var rib_count: int:
	get: return rom * 2
var strake_count: int = 8
var depth: float = 1.5

# Keel and stem proportions (0.0 - 1.0)
var keel_ratio: float = 0.6          # How much of length is flat keel (vs curved stems)
var keel_depth_ratio: float = 0.20   # Keel depth as ratio of beam (reduced from 0.3 for higher freeboard)

# Stem curve parameters
# Stems should rise WELL ABOVE gunwale (like Gokstad drawing)
var stem_curve_outward: float = 0.05  # How much stems bow outward
var stem_height_min: float = 2.3      # Min stem height (small boats) - +15% from 2.0
var stem_height_max: float = 6.9      # Max stem height (larger boats) - +15% from 6.0
# Reference: Gokstad stems rise ~3m above gunwale

# Stem ornaments (stavnpynt) on top of each stem: 0 = short straight spike, ~0.3 = hook,
# 1 = tight spiral of almost two turns (Oseberg). Negative = pick from ship size (stem_curl_auto).
var stem_curl_bow: float = -1.0
var stem_curl_stern: float = -1.0
## Non-negative: bow and stern ornaments are random variants drawn from this seed (overrides stem_curl_*).
var stem_ornament_seed: int = -1

# Planking texture (ShipWoodTextureGenerator): seed for this ship's planks, and the finish
# 0 = light varnished pine … 1 = black tar; negative = drawn from the seed.
var wood_seed: int = 0
## ShipLook wood type (0 light varnish … 8 black tar).
var wood_type: int = 4

# Rib distribution
var rib_spread: float = 0.5           # How far onto stems ribs extend (0=keel only, 1=full stem)

# Gunwale / Freeboard
var gunwale_height_ratio: float = 1.0  # Gunwale Y as ratio of stem S1 height (raised from 0.85)
# Reference: Oseberg fribord 0.78m, Skuldelev 2 midtskips 1.8m


func _init(params: Dictionary = {}):
	if params.has("length"): length = params.length
	if params.has("beam"): beam = params.beam
	if params.has("rom"):
		rom = max(1, params.rom)
	elif params.has("rib_count"):
		rom = max(1, params.rib_count / 2)
	if params.has("strake_count"): strake_count = params.get("strake_count", 8)
	if params.has("depth"): depth = params.depth
	# Design params can be overridden
	if params.has("keel_ratio"): keel_ratio = params.keel_ratio
	if params.has("keel_depth_ratio"): keel_depth_ratio = params.keel_depth_ratio
	if params.has("stem_curve_outward"): stem_curve_outward = params.stem_curve_outward
	if params.has("rib_spread"): rib_spread = params.rib_spread
	if params.has("stem_curl"):
		stem_curl_bow = params.stem_curl
		stem_curl_stern = params.stem_curl
	if params.has("stem_curl_bow"): stem_curl_bow = params.stem_curl_bow
	if params.has("stem_curl_stern"): stem_curl_stern = params.stem_curl_stern
	if params.has("stem_ornament_seed"): stem_ornament_seed = params.stem_ornament_seed
	if params.has("wood_seed"): wood_seed = params.wood_seed
	if params.has("wood_type"): wood_type = params.wood_type


## Ornament curl for one stem: the explicit value, or by size (small boats a spike, large ships a full spiral).
func get_stem_curl(is_bow: bool) -> float:
	var curl := stem_curl_bow if is_bow else stem_curl_stern
	if curl >= 0.0:
		return clampf(curl, 0.0, 1.0)
	return clampf((float(rib_count) - 6.0) / 30.0, 0.0, 1.0)


## Calculate historically accurate length and beam from rib count (spant).
## Pass rib_count = rom * 2 when using rom as the design unit.
## CALIBRATED TO OSEBERGSKIPET: 13 spant (6.5 rom) → 21.5m x 5.0m, 15 årepar
static func calculate_dimensions(p_rib_count: int) -> Dictionary:
	# ============================================
	# LENGTH CALCULATION
	# Calibration: Oseberg had ~13 visible ribs, 21.5m length
	# Formula: length = 3.0 + rib_count * 1.42
	# Check: 3.0 + 13 * 1.42 = 21.46m ≈ 21.5m ✓
	# ============================================
	var ship_length: float
	var ship_beam: float
	
	if p_rib_count <= 4:
		# Småbåter (færing, pram): 3-7m
		ship_length = 2.0 + p_rib_count * 1.25
		# Wider ratio for small boats (stability): 25-28%
		ship_beam = ship_length * 0.27
	else:
		# Medium to large ships (karv-type)
		# Calibrated to Oseberg: 13 ribs = 21.5m
		ship_length = 3.0 + p_rib_count * 1.42
		# Karv ratio: 23.3% (Oseberg: 5.0/21.5 = 0.233)
		ship_beam = ship_length * 0.233
	
	# Clamp to reasonable historical values. Max supports 25 rom (50 ribs) ≈ 74m length.
	ship_length = clamp(ship_length, 3.0, 80.0)
	ship_beam = clamp(ship_beam, 1.0, 18.0)  # Gokstad 5.2m; large ships scale with length
	
	# ============================================
	# OAR PAIRS - calibrated to Oseberg
	# Oseberg: 21.5m / 15 årepar = 1.43m per årepar
	# Formula: oar_pairs = length / 1.43
	# Check: 21.5 / 1.43 = 15.0 ✓
	# ============================================
	var oar_pairs: int
	if ship_length < 8:
		# Small boats: fewer oars, wider spacing
		oar_pairs = max(2, int(ship_length / 2.0))
	else:
		# Medium/large ships: ~1.43m per oar pair (Oseberg calibration)
		oar_pairs = int(ship_length / 1.43)
	
	oar_pairs = clamp(oar_pairs, 2, 60)  # 25 rom ≈ 74m → ~51 årepar
	
	# ============================================
	# CREW - based on oar pairs + deck crew
	# Rowers: 2 per oar pair (one per side)
	# Officers: Styrmann + Jarl (always 2)
	# Deck crew: scales with ship size
	# Oseberg estimate: 30-35 crew with 15 oar pairs
	# ============================================
	var rowers = oar_pairs * 2
	var officers = 2
	# Deck crew: roughly 1 per 3 oar pairs for larger ships
	var deck_crew = max(0, int(oar_pairs / 3.0))
	var total_crew = rowers + officers + deck_crew
	total_crew = clamp(total_crew, 2, 200)  # 51 årepar → ~120 mannskap
	
	return {
		"length": ship_length,
		"beam": ship_beam,
		"rib_count": p_rib_count,
		"rom": p_rib_count / 2,
		"lasterom": p_rib_count / 2,
		"oar_pairs": oar_pairs,
		"rowers": rowers,
		"deck_crew": deck_crew,
		"total_crew": total_crew
	}


## Calculate strake count based on ship size (rib count)
static func calculate_strake_count(p_rib_count: int) -> int:
	var result: int
	if p_rib_count <= 3:
		result = max(2, p_rib_count)  # 2-3 strakes
	elif p_rib_count <= 8:
		result = 2 + int((p_rib_count - 3) * 0.3)  # 2-4 strakes
	elif p_rib_count <= 15:
		result = 3 + int((p_rib_count - 8) * 0.25)  # 3-5 strakes
	else:
		result = 5 + int((p_rib_count - 15) * 0.2)  # 5-8 strakes
	return clamp(result, 2, 8)
