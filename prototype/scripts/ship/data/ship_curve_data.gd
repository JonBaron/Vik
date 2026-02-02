class_name ShipCurveData
extends RefCounted
## Calculated curve data from design parameters
## This is the SINGLE SOURCE OF TRUTH for all ship geometry
##
## ARCHITECTURE: U-shaped spine with flat keel section
## Gunwale follows same Y-profile as spine, offset upward

# === SPINE CURVE ===
var stern_top: Vector3      # Start point (high, aft)
var keel_center: Vector3    # Lowest point (center of ship)
var bow_top: Vector3        # End point (high, fore)

# Control points for stern segment (stern_top → keel_center)
var stern_ctrl1: Vector3    # Controls curve leaving stern_top
var stern_ctrl2: Vector3    # Controls curve arriving at keel_center

# Control points for bow segment (keel_center → bow_top)
var bow_ctrl1: Vector3      # Controls curve leaving keel_center
var bow_ctrl2: Vector3      # Controls curve arriving at bow_top

# === GUNWALE CURVE (follows same shape as spine, higher up) ===
var gunwale_stern: Vector3  # Gunwale at stern (same X as stern_top)
var gunwale_bow: Vector3    # Gunwale at bow (same X as bow_top)
var gunwale_center: Vector3 # Gunwale at center

# Gunwale control points (mirror spine controls, but higher)
var gunwale_stern_ctrl1: Vector3
var gunwale_stern_ctrl2: Vector3
var gunwale_bow_ctrl1: Vector3
var gunwale_bow_ctrl2: Vector3

var half_beam_max: float    # Half of max beam width

# === DERIVED VALUES ===
var length: float
var beam: float
var keel_depth: float
var stem_height_stern: float
var stem_height_bow: float
var flat_keel_ratio: float  # How much of the keel is flat (0.0-1.0)

# === RIB DISTRIBUTION ===
var rib_start_t: float = 0.05
var rib_end_t: float = 0.95


## Calculate all curve data from design parameters
static func calculate(design: ShipDesignParams) -> ShipCurveData:
	var data = ShipCurveData.new()
	
	data.length = design.length
	data.beam = design.beam
	data.flat_keel_ratio = design.keel_ratio  # Use existing param for flat keel amount
	
	# Keel depth
	data.keel_depth = design.beam * design.keel_depth_ratio
	
	# Stem heights - scale with ship size
	var min_ribs = 5.0
	var max_ribs = 25.0
	var size_t = clamp((float(design.rib_count) - min_ribs) / (max_ribs - min_ribs), 0.0, 1.0)
	var base_stem_height = lerp(design.stem_height_min, design.stem_height_max, size_t)
	
	data.stem_height_stern = base_stem_height
	data.stem_height_bow = base_stem_height
	
	# === KEY SPINE POINTS ===
	var half_length = design.length / 2.0
	
	# Keel center - lowest point
	data.keel_center = Vector3(0, -data.keel_depth, 0)
	
	# Stem tops
	data.stern_top = Vector3(
		-half_length * 0.95,
		-data.keel_depth + data.stem_height_stern,
		0
	)
	data.bow_top = Vector3(
		half_length * 0.95,
		-data.keel_depth + data.stem_height_bow,
		0
	)
	
	# === CONTROL POINTS FOR FLAT KEEL + QUARTER-CIRCLE STEMS ===
	# Goal: Flat horizontal section in middle, tight quarter-circle curves at stems
	#
	#   STAVN_TOPP                           STAVN_TOPP
	#       │                                    │
	#       ○ ctrl1 (close to stavn, pulls DOWN) ○
	#       │                                    │
	#       └─○ ctrl2 ════════════════ ctrl1 ○──┘
	#              (FLAT SECTION AT KEEL)
	
	# flat_keel_ratio: 0.6 = 60% of length is flat keel
	var flat_extend = data.flat_keel_ratio * 0.45
	
	# Stern segment: stern_top → keel_center
	# ctrl1: CLOSE to stern_top X, but at keel Y (creates tight quarter-circle)
	data.stern_ctrl1 = Vector3(
		data.stern_top.x * 0.95,  # Almost at stern X
		data.keel_center.y,       # But at keel height!
		0
	)
	# ctrl2: Extends toward stern to create flat section
	data.stern_ctrl2 = Vector3(
		data.keel_center.x - half_length * flat_extend,
		data.keel_center.y,
		0
	)
	
	# Bow segment: keel_center → bow_top  
	# ctrl1: Extends toward bow to create flat section
	data.bow_ctrl1 = Vector3(
		data.keel_center.x + half_length * flat_extend,
		data.keel_center.y,
		0
	)
	# ctrl2: CLOSE to bow_top X, but at keel Y (creates tight quarter-circle)
	data.bow_ctrl2 = Vector3(
		data.bow_top.x * 0.95,  # Almost at bow X
		data.keel_center.y,    # But at keel height!
		0
	)
	
	# === RIPE (top strake / sheerstrake) CURVE ===
	# Ripe follows the SAME SHAPE as the keel curve, but:
	# - Starts at stem tops (high)
	# - Dips less than keel (shallower curve)
	# Control points mirror keel structure for consistent shape
	
	var ripe_height_at_ends = data.stern_top.y  # Same as stem tops
	# Ripe dips to roughly 60% up from keel to stem_top (less dip than keel)
	var ripe_height_at_center = lerp(data.keel_center.y, data.stern_top.y, 0.6)
	
	data.gunwale_stern = Vector3(data.stern_top.x, ripe_height_at_ends, 0)
	data.gunwale_bow = Vector3(data.bow_top.x, ripe_height_at_ends, 0)
	data.gunwale_center = Vector3(0, ripe_height_at_center, 0)
	
	# Ripe control points - MIRROR keel control points structure
	# ctrl1: Near stem X, at ripe center height (quarter-circle like keel)
	data.gunwale_stern_ctrl1 = Vector3(
		data.stern_top.x * 0.95,  # Same X-ratio as keel ctrl1
		ripe_height_at_center,    # At center height (creates quarter-circle)
		0
	)
	# ctrl2: Extends toward center to create flat section
	data.gunwale_stern_ctrl2 = Vector3(
		data.stern_ctrl2.x,       # Same X as keel ctrl2
		ripe_height_at_center,
		0
	)
	data.gunwale_bow_ctrl1 = Vector3(
		data.bow_ctrl1.x,         # Same X as keel ctrl1
		ripe_height_at_center,
		0
	)
	data.gunwale_bow_ctrl2 = Vector3(
		data.bow_top.x * 0.95,    # Same X-ratio as keel ctrl2
		ripe_height_at_center,    # At center height (creates quarter-circle)
		0
	)
	
	# Beam width +20% at center
	data.half_beam_max = design.beam * 0.5 * 1.2  # +20% wider
	
	return data


## Get a point on the spine curve at parameter t (0.0 = stern, 1.0 = bow)
func get_spine_point(t: float) -> Vector3:
	t = clamp(t, 0.0, 1.0)
	
	if t <= 0.5:
		var seg_t = t * 2.0
		return BezierUtils.point(stern_top, stern_ctrl1, stern_ctrl2, keel_center, seg_t)
	else:
		var seg_t = (t - 0.5) * 2.0
		return BezierUtils.point(keel_center, bow_ctrl1, bow_ctrl2, bow_top, seg_t)


## Get the tangent direction at parameter t
func get_spine_tangent(t: float) -> Vector3:
	t = clamp(t, 0.0, 1.0)
	
	if t <= 0.5:
		var seg_t = t * 2.0
		return BezierUtils.tangent(stern_top, stern_ctrl1, stern_ctrl2, keel_center, seg_t).normalized()
	else:
		var seg_t = (t - 0.5) * 2.0
		return BezierUtils.tangent(keel_center, bow_ctrl1, bow_ctrl2, bow_top, seg_t).normalized()


## Get a point on the gunwale curve at parameter t
func get_gunwale_point(t: float) -> Vector3:
	t = clamp(t, 0.0, 1.0)
	
	if t <= 0.5:
		var seg_t = t * 2.0
		return BezierUtils.point(gunwale_stern, gunwale_stern_ctrl1, gunwale_stern_ctrl2, gunwale_center, seg_t)
	else:
		var seg_t = (t - 0.5) * 2.0
		return BezierUtils.point(gunwale_center, gunwale_bow_ctrl1, gunwale_bow_ctrl2, gunwale_bow, seg_t)


## Get gunwale position at parameter t (legacy compatible)
## Returns {y: height, z: half-width}
func get_gunwale_at_t(t: float) -> Dictionary:
	var gunwale_pt = get_gunwale_point(t)
	var center_dist = abs(t - 0.5) * 2.0  # 0 at center, 1 at ends
	
	# Width tapers toward ends
	var width_factor = 1.0 - pow(center_dist, 1.5) * 0.90
	var half_width = half_beam_max * width_factor
	half_width = max(half_width, half_beam_max * 0.05)
	
	return {"y": gunwale_pt.y, "z": half_width}


## Legacy compatibility
func get_spine_y(x: float) -> float:
	var t = _x_to_t(x)
	return get_spine_point(t).y


func get_gunwale_at_x(x: float) -> Dictionary:
	var t = _x_to_t(x)
	return get_gunwale_at_t(t)


func _x_to_t(x: float) -> float:
	var x_min = stern_top.x
	var x_max = bow_top.x
	return clamp((x - x_min) / (x_max - x_min), 0.0, 1.0)


# Legacy compatibility properties
var gunwale_y_center: float:
	get:
		return gunwale_center.y
