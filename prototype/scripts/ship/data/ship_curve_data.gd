class_name ShipCurveData
extends RefCounted
## Calculated curve data from design parameters
## This is the SINGLE SOURCE OF TRUTH for all ship geometry
##
## NEW ARCHITECTURE: Single continuous spine curve (no flat keel section)
## The spine is a smooth arc from stern_top through keel_center to bow_top

# === SPINE CURVE (single continuous arc) ===
# Two cubic Bezier segments meeting at keel_center:
#   Segment 1: stern_top → keel_center (aft half)
#   Segment 2: keel_center → bow_top (fore half)

var stern_top: Vector3      # Start point (high, aft)
var keel_center: Vector3    # Lowest point (center of ship)
var bow_top: Vector3        # End point (high, fore)

# Control points for stern segment (stern_top → keel_center)
var stern_ctrl1: Vector3    # Controls curve leaving stern_top
var stern_ctrl2: Vector3    # Controls curve arriving at keel_center

# Control points for bow segment (keel_center → bow_top)
var bow_ctrl1: Vector3      # Controls curve leaving keel_center
var bow_ctrl2: Vector3      # Controls curve arriving at bow_top

# === GUNWALE (top edge of hull) ===
var gunwale_y_center: float    # Gunwale height at ship center
var half_beam_max: float       # Half of max beam width

# === DERIVED VALUES ===
var length: float
var beam: float
var keel_depth: float          # How deep the keel goes below waterline
var stem_height_stern: float   # How high stern rises above keel
var stem_height_bow: float     # How high bow rises above keel

# === RIB DISTRIBUTION ===
var rib_start_t: float = 0.05  # Start ribs slightly in from stern
var rib_end_t: float = 0.95    # End ribs slightly before bow


## Calculate all curve data from design parameters
static func calculate(design: ShipDesignParams) -> ShipCurveData:
	var data = ShipCurveData.new()
	
	data.length = design.length
	data.beam = design.beam
	
	# Keel depth - how far down the center goes
	data.keel_depth = design.beam * design.keel_depth_ratio
	
	# Stem heights - scale with ship size
	var min_ribs = 5.0
	var max_ribs = 25.0
	var size_t = clamp((float(design.rib_count) - min_ribs) / (max_ribs - min_ribs), 0.0, 1.0)
	var base_stem_height = lerp(design.stem_height_min, design.stem_height_max, size_t)
	
	# For simple boats, stems are lower and more subtle
	data.stem_height_stern = base_stem_height
	data.stem_height_bow = base_stem_height
	
	# === KEY SPINE POINTS ===
	var half_length = design.length / 2.0
	
	# Keel center - lowest point of the ship (at x=0)
	data.keel_center = Vector3(0, -data.keel_depth, 0)
	
	# Stern top - back of ship, raised
	# X position is back from center, Y is above keel
	data.stern_top = Vector3(
		-half_length * 0.95,
		-data.keel_depth + data.stem_height_stern,
		0
	)
	
	# Bow top - front of ship, raised
	data.bow_top = Vector3(
		half_length * 0.95,
		-data.keel_depth + data.stem_height_bow,
		0
	)
	
	# === CONTROL POINTS FOR U-SHAPED CURVE ===
	# Goal: smooth U from stern_top → keel_center → bow_top
	#
	#   STERN_TOP                           BOW_TOP
	#       │                                  │
	#       ↓ ctrl1                    ctrl2 ↓
	#        ╲                              ╱
	#         ╲_____ KEEL_CENTER _________╱
	#              ↑ ctrl2      ctrl1 ↑
	#              (horizontal at bottom)
	
	# Stern segment: stern_top → keel_center
	# ctrl1: directly below stern_top (pulls curve straight down)
	data.stern_ctrl1 = Vector3(
		data.stern_top.x,
		data.stern_top.y - data.stem_height_stern * 0.6,
		0
	)
	# ctrl2: to the LEFT of keel (stern side), at keel height (horizontal entry)
	data.stern_ctrl2 = Vector3(
		data.keel_center.x - half_length * 0.3,
		data.keel_center.y,
		0
	)
	
	# Bow segment: keel_center → bow_top
	# ctrl1: to the RIGHT of keel (bow side), at keel height (horizontal exit)
	data.bow_ctrl1 = Vector3(
		data.keel_center.x + half_length * 0.3,
		data.keel_center.y,
		0
	)
	# ctrl2: directly below bow_top (pulls curve straight up)
	data.bow_ctrl2 = Vector3(
		data.bow_top.x,
		data.bow_top.y - data.stem_height_bow * 0.6,
		0
	)
	
	# === GUNWALE ===
	# Gunwale is the top edge of the HULL, well BELOW the stem tops
	# It should be roughly 40-50% of the way from keel to stem_top
	var avg_stem_height = (data.stem_height_stern + data.stem_height_bow) / 2.0
	data.gunwale_y_center = data.keel_center.y + avg_stem_height * 0.45
	data.half_beam_max = design.beam * 0.5
	
	return data


## Get a point on the spine curve at parameter t (0.0 = stern, 1.0 = bow)
func get_spine_point(t: float) -> Vector3:
	t = clamp(t, 0.0, 1.0)
	
	if t <= 0.5:
		# Stern segment: stern_top → keel_center
		# Map t from [0, 0.5] to [0, 1]
		var seg_t = t * 2.0
		return BezierUtils.point(stern_top, stern_ctrl1, stern_ctrl2, keel_center, seg_t)
	else:
		# Bow segment: keel_center → bow_top
		# Map t from [0.5, 1] to [0, 1]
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


## Get gunwale (top edge) position at parameter t
## Returns {y: height, z: half-width}
func get_gunwale_at_t(t: float) -> Dictionary:
	var center_dist = abs(t - 0.5) * 2.0  # 0 at center, 1 at ends
	
	# Gunwale height - slight rise toward ends (sheer line)
	# But must stay BELOW the spine at the ends
	var sheer_factor = 1.0 + center_dist * 0.2  # Rises 20% toward ends
	var gunwale_height = gunwale_y_center * sheer_factor
	
	# Make sure gunwale doesn't exceed stem tops
	var spine_at_t = get_spine_point(t)
	gunwale_height = min(gunwale_height, spine_at_t.y - 0.1)  # Stay below spine
	
	# Width is maximum at center, tapers toward ends
	var width_factor = 1.0 - pow(center_dist, 1.8) * 0.92  # Smooth taper
	var half_width = half_beam_max * width_factor
	
	# Ensure minimum width at ends
	half_width = max(half_width, half_beam_max * 0.05)
	
	return {"y": gunwale_height, "z": half_width}


## Legacy compatibility - get spine Y at X position
func get_spine_y(x: float) -> float:
	# Convert X to t parameter
	var t = _x_to_t(x)
	return get_spine_point(t).y


## Legacy compatibility - get gunwale at X position
func get_gunwale_at_x(x: float) -> Dictionary:
	var t = _x_to_t(x)
	return get_gunwale_at_t(t)


## Convert X position to curve parameter t
func _x_to_t(x: float) -> float:
	# Simple linear mapping from X range to t
	var x_min = stern_top.x
	var x_max = bow_top.x
	return clamp((x - x_min) / (x_max - x_min), 0.0, 1.0)
