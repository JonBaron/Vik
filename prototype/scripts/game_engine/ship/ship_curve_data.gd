class_name ShipCurveData
extends RefCounted
## Calculated curve data from design parameters
## This is the SINGLE SOURCE OF TRUTH for all ship geometry
##
## SHIP ORIENTATION (local space): Bow = +X (forut), Stern = -X (akter).
## Use this for movement direction, wake, and rotation (e.g. bow faces movement).
##
## To align ship with world direction (dx, 0, dz): Godot uses +Z = back, so rotation.y
## gives local +X = (cos θ, 0, -sin θ). Use: rotation.y = atan2(-direction.z, direction.x).
##
## ARCHITECTURE: U-shaped spine with flat keel section
## Gunwale follows same Y-profile as spine, offset upward

# === SPINE CURVE ===
var stern_top: Vector3      # Start point (high, aft) — negative X
var keel_center: Vector3    # Lowest point (center of ship)
var bow_top: Vector3        # End point (high, fore) — positive X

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

# === STEM POINT CURVE (from stem top down to stem point, ~1/3 of ship height) ===
var stern_stem_point: Vector3  # Bottom of stern stem curve (~1/3 height from stern_top)
var bow_stem_point: Vector3    # Bottom of bow stem curve (~1/3 height from bow_top)

# Control points for stern stem curve (stern_top → stern_stem_point)
var stern_stem_ctrl1: Vector3  # Controls curve leaving stern_top
var stern_stem_ctrl2: Vector3  # Controls curve arriving at stern_stem_point

# Control points for bow stem curve (bow_top → bow_stem_point)
var bow_stem_ctrl1: Vector3    # Controls curve leaving bow_top
var bow_stem_ctrl2: Vector3    # Controls curve arriving at bow_stem_point

# === STAVN PYNT (stem tip) - curve from base UP to decorative tip ===
var stern_pynt_base: Vector3   # Base (slightly below stern_top, meets bordgang)
var bow_pynt_base: Vector3     # Base (slightly below bow_top, meets bordgang)
var stern_pynt_tip: Vector3    # Tip of stern stem (above base)
var bow_pynt_tip: Vector3      # Tip of bow stem (above base)
var stern_pynt_ctrl1: Vector3
var stern_pynt_ctrl2: Vector3
var bow_pynt_ctrl1: Vector3
var bow_pynt_ctrl2: Vector3

var half_beam_max: float    # Half of max beam width

# === Z-WIDTH CURVE (beam width along the ship) ===
# Controls how wide the ship is at each point along its length
# Uses same t parameter as spine/gunwale (0=stern, 1=bow)
var width_stern: float      # Width at stern (narrow)
var width_center: float     # Width at center (max)
var width_bow: float        # Width at bow (narrow)
# Control values for flat section in the middle
var width_stern_ctrl1: float  # Near stern
var width_stern_ctrl2: float  # Approaching center (= width_center for flat section)
var width_bow_ctrl1: float    # Leaving center (= width_center for flat section)
var width_bow_ctrl2: float    # Near bow

# === DERIVED VALUES ===
var length: float
var beam: float
var keel_depth: float
var stem_height_stern: float
var stem_height_bow: float
var flat_keel_ratio: float  # How much of the keel is flat (0.0-1.0)

# === RIB DISTRIBUTION ===
# Ribs should be more evenly spaced, not too close to stems
# t=0.0 is stern, t=1.0 is bow
var rib_start_t: float = 0.12  # Start further from stern (was 0.05)
var rib_end_t: float = 0.88    # End further from bow (was 0.95)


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
	# Increased multiplier for longer flat section
	var flat_extend = data.flat_keel_ratio * 0.65
	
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
	
	# Beam width +32% at center (+20% original + 10% adjustment)
	data.half_beam_max = design.beam * 0.5 * 1.32  # +32% wider for ripa
	
	# === Z-WIDTH CURVE (flat section in middle, tapers at ends) ===
	# Similar structure to keel: quarter-circle taper at ends, flat in middle
	data.width_center = data.half_beam_max
	data.width_stern = data.half_beam_max * 0.05  # Very narrow at stern
	data.width_bow = data.half_beam_max * 0.05    # Very narrow at bow
	
	# Stern side: taper quickly then go flat
	data.width_stern_ctrl1 = data.width_center  # At max width already (quarter-circle)
	data.width_stern_ctrl2 = data.width_center  # Stay at max (flat section starts here)
	
	# Bow side: flat then taper quickly
	data.width_bow_ctrl1 = data.width_center    # Stay at max (flat section ends here)
	data.width_bow_ctrl2 = data.width_center    # At max width still (quarter-circle)
	
	# === STEM POINT CURVE (from stem top down to stem point, ~1/3 of ship height) ===
	# Calculate ship height (from keel_center to stem_top)
	var ship_height_stern = data.stern_top.y - data.keel_center.y
	var ship_height_bow = data.bow_top.y - data.keel_center.y
	
	# Stem points are ~1/3 of height down from stem tops
	var stem_point_height_ratio = 1.0 / 3.0
	var stern_stem_y = data.stern_top.y - ship_height_stern * stem_point_height_ratio
	var bow_stem_y = data.bow_top.y - ship_height_bow * stem_point_height_ratio
	
	# Stem points are at same X as stem tops, but lower Y
	data.stern_stem_point = Vector3(
		data.stern_top.x,
		stern_stem_y,
		0
	)
	data.bow_stem_point = Vector3(
		data.bow_top.x,
		bow_stem_y,
		0
	)
	
	# Control points for stern stem curve (stern_top → stern_stem_point)
	# Create a smooth curve downward, slightly curved inward
	var stern_stem_height = data.stern_top.y - stern_stem_y
	data.stern_stem_ctrl1 = Vector3(
		data.stern_top.x * 0.98,  # Slightly inward
		data.stern_top.y - stern_stem_height * 0.3,  # 30% down
		0
	)
	data.stern_stem_ctrl2 = Vector3(
		data.stern_stem_point.x * 0.98,  # Slightly inward
		data.stern_stem_point.y + stern_stem_height * 0.2,  # 20% up from bottom
		0
	)
	
	# Control points for bow stem curve (bow_top → bow_stem_point)
	var bow_stem_height = data.bow_top.y - bow_stem_y
	data.bow_stem_ctrl1 = Vector3(
		data.bow_top.x * 0.98,  # Slightly inward
		data.bow_top.y - bow_stem_height * 0.3,  # 30% down
		0
	)
	data.bow_stem_ctrl2 = Vector3(
		data.bow_stem_point.x * 0.98,  # Slightly inward
		data.bow_stem_point.y + bow_stem_height * 0.2,  # 20% up from bottom
		0
	)
	
	# === STAVN PYNT (curve from base UP to tip) - base slightly below stem top, meets bordgang ===
	var pynt_drop = data.beam * 0.025
	data.stern_pynt_base = Vector3(data.stern_top.x, data.stern_top.y - pynt_drop, 0)
	data.bow_pynt_base = Vector3(data.bow_top.x, data.bow_top.y - pynt_drop, 0)
	var pynt_height = data.beam * 0.35
	data.stern_pynt_tip = Vector3(data.stern_top.x, data.stern_pynt_base.y + pynt_height, 0)
	data.bow_pynt_tip = Vector3(data.bow_top.x, data.bow_pynt_base.y + pynt_height, 0)
	var pynt_rise = pynt_height * 0.35
	data.stern_pynt_ctrl1 = Vector3(data.stern_top.x * 0.99, data.stern_pynt_base.y + pynt_rise, 0)
	data.stern_pynt_ctrl2 = Vector3(data.stern_pynt_tip.x * 0.99, data.stern_pynt_tip.y - pynt_rise * 0.4, 0)
	data.bow_pynt_ctrl1 = Vector3(data.bow_top.x * 0.99, data.bow_pynt_base.y + pynt_rise, 0)
	data.bow_pynt_ctrl2 = Vector3(data.bow_pynt_tip.x * 0.99, data.bow_pynt_tip.y - pynt_rise * 0.4, 0)
	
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


## Get a point on the stern stem curve at parameter t (0.0 = stern_top, 1.0 = stern_stem_point)
func get_stern_stem_point(t: float) -> Vector3:
	t = clamp(t, 0.0, 1.0)
	return BezierUtils.point(stern_top, stern_stem_ctrl1, stern_stem_ctrl2, stern_stem_point, t)


## Get a point on the bow stem curve at parameter t (0.0 = bow_top, 1.0 = bow_stem_point)
func get_bow_stem_point(t: float) -> Vector3:
	t = clamp(t, 0.0, 1.0)
	return BezierUtils.point(bow_top, bow_stem_ctrl1, bow_stem_ctrl2, bow_stem_point, t)


## Get gunwale position at parameter t (legacy compatible)
## Returns {y: height, z: half-width}
func get_gunwale_at_t(t: float) -> Dictionary:
	var gunwale_pt = get_gunwale_point(t)
	var half_width = get_width_at_t(t)
	return {"y": gunwale_pt.y, "z": half_width}


## Get the ship width (Z) at parameter t using Bezier curve
## This creates a flat section in the middle, tapering at ends
func get_width_at_t(t: float) -> float:
	t = clamp(t, 0.0, 1.0)
	
	# Use 1D Bezier interpolation for width
	# Treat width values as Y-coordinates of a Bezier curve
	if t <= 0.5:
		var seg_t = t * 2.0
		# Bezier from stern → center
		return _bezier_1d(width_stern, width_stern_ctrl1, width_stern_ctrl2, width_center, seg_t)
	else:
		var seg_t = (t - 0.5) * 2.0
		# Bezier from center → bow
		return _bezier_1d(width_center, width_bow_ctrl1, width_bow_ctrl2, width_bow, seg_t)


## 1D cubic Bezier interpolation
func _bezier_1d(p0: float, p1: float, p2: float, p3: float, t: float) -> float:
	var u = 1.0 - t
	return u*u*u*p0 + 3.0*u*u*t*p1 + 3.0*u*t*t*p2 + t*t*t*p3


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
