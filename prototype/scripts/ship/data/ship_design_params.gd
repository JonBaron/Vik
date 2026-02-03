class_name ShipDesignParams
extends RefCounted
## Ship design parameters - adjustable values for ship generation
##
## Historical reference data:
## - Oseberg (karv): 21.5m x 5.0m, bredde/lengde = 0.233
## - Gokstad (karv): 23.8m x 5.2m, bredde/lengde = 0.218
## - Skuldelev 2 (langskip): 29.4m x 3.8m, bredde/lengde = 0.129
##
## Generator target: Gjennomsnittlig vikingskip
## - Karver er brede (~22%), langskip er smale (~13%)
## - Gjennomsnitt: ~18% bredde/lengde ratio
## - Spant (ribs) ≠ årepar (oar pairs)

# Base dimensions
var length: float = 10.0
var beam: float = 2.5
var rib_count: int = 8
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

# Rib distribution
var rib_spread: float = 0.5           # How far onto stems ribs extend (0=keel only, 1=full stem)

# Gunwale / Freeboard
var gunwale_height_ratio: float = 1.0  # Gunwale Y as ratio of stem S1 height (raised from 0.85)
# Reference: Oseberg fribord 0.78m, Skuldelev 2 midtskips 1.8m


func _init(params: Dictionary = {}):
	if params.has("length"): length = params.length
	if params.has("beam"): beam = params.beam
	if params.has("rib_count"): rib_count = params.rib_count
	if params.has("strake_count"): strake_count = params.get("strake_count", 8)
	if params.has("depth"): depth = params.depth
	# Design params can be overridden
	if params.has("keel_ratio"): keel_ratio = params.keel_ratio
	if params.has("keel_depth_ratio"): keel_depth_ratio = params.keel_depth_ratio
	if params.has("stem_curve_outward"): stem_curve_outward = params.stem_curve_outward
	if params.has("rib_spread"): rib_spread = params.rib_spread


## Calculate historically accurate length and beam from rib count (spant)
## Based on average of Oseberg, Gokstad, and Skuldelev 2
## Note: spant (ribs) ≠ årepar (oar pairs) - a ship has more ribs than oar positions
static func calculate_dimensions(p_rib_count: int) -> Dictionary:
	# Historical data points:
	# Oseberg (karv): 21.5m x 5.0m, 15 årepar (1.43m/årepar)
	# Gokstad (karv): 23.8m x 5.2m, 16 årepar (1.49m/årepar)
	# Skuldelev 2 (langskip): 29.4m x 3.8m, 30 årepar (0.98m/årepar)
	# Roskilde 6 (skeide): 36m x 3.5m, 39 årepar (0.92m/årepar)
	#
	# Generator target: Average Viking ship
	# - Small boats: wider ratio (~25%) for stability
	# - Medium/large ships: ~18% (between karv and langskip)
	
	var ship_length: float
	var ship_beam: float
	
	if p_rib_count <= 5:
		# Småbåter (færing, pram)
		# 2 spant: ~4m, 5 spant: ~8m
		# +10% length adjustment
		ship_length = (2.5 + p_rib_count * 1.1) * 1.1
		# Wider ratio for small boats (stability)
		ship_beam = ship_length * 0.25
	else:
		# Medium to large ships
		# Linear scaling: roughly 1.4m per spant
		# 6 spant: ~10m, 15 spant: ~23m, 30 spant: ~44m
		# +10% length adjustment
		ship_length = (2.0 + p_rib_count * 1.4) * 1.1
		# Average beam ratio ~18% (between karv 22% and langskip 13%)
		ship_beam = ship_length * 0.18
	
	# Clamp to reasonable values
	ship_length = clamp(ship_length, 3.0, 50.0)
	ship_beam = clamp(ship_beam, 1.0, 5.5)  # Max ~5.5m (Gokstad was 5.2m)
	
	# ============================================
	# OAR PAIRS - calculated from ship length
	# Historical: Oseberg 21.5m/15åp=1.43, Gokstad 23.8m/16åp=1.49
	# Using ~1.5m per oar pair for karv-type ships
	# ============================================
	var oar_pairs: int
	if ship_length < 10:
		# Small boats: 2-4 oar pairs, ~2.5m spacing
		oar_pairs = max(2, int(ship_length / 2.5))
	elif ship_length < 25:
		# Medium ships (karv-type): ~1.5m per oar pair (matches Oseberg/Gokstad)
		oar_pairs = int(ship_length / 1.5)
	else:
		# Large ships (langskip/skeide): ~1.2m per oar pair
		oar_pairs = int(ship_length / 1.2)
	
	oar_pairs = clamp(oar_pairs, 2, 40)
	
	# ============================================
	# CREW - Linear scaling from smallest to largest
	# 2 spant = 2 crew (minimum: 1 årepar, styrmann+jarl stand together)
	# 30 spant = 100 crew
	# Linear interpolation between these points
	# ============================================
	# Total crew = 2 + (p_rib_count - 2) * (100 - 2) / (30 - 2)
	#            = 2 + (p_rib_count - 2) * 3.5
	var total_crew: int = int(2 + (p_rib_count - 2) * 3.5)
	total_crew = clamp(total_crew, 2, 150)
	
	# Officers: Styrmann + Jarl (always 2)
	var officers = 2
	
	# Rowers: 1 per oar (2 sides = oar_pairs * 2)
	var rowers = oar_pairs * 2
	
	# Deck crew: remaining crew after rowers and officers
	var deck_crew = max(0, total_crew - rowers - officers)
	
	return {
		"length": ship_length,
		"beam": ship_beam,
		"rib_count": p_rib_count,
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
