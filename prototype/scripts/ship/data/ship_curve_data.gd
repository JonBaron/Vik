class_name ShipCurveData
extends RefCounted
## Calculated curve data from design parameters
## This is the SINGLE SOURCE OF TRUTH for all ship geometry

# Key spine points
var stern_keel: Vector3
var bow_keel: Vector3
var stern_top: Vector3
var bow_top: Vector3

# Stem Bezier control points
var stern_s_p0: Vector3  # = stern_keel
var stern_s_p1: Vector3  # Lower control
var stern_s_p2: Vector3  # Upper control
var stern_s_p3: Vector3  # = stern_top

var bow_s_p0: Vector3    # = bow_keel
var bow_s_p1: Vector3    # Lower control
var bow_s_p2: Vector3    # Upper control
var bow_s_p3: Vector3    # = bow_top

# Gunwale points
var gunwale_y: float
var half_beam_max: float
var flat_start_x: float
var flat_end_x: float
var gun_stern: Vector3
var gun_bow: Vector3
var gun_flat_start: Vector3
var gun_flat_end: Vector3
var gun_stern_p: Vector3  # Port side
var gun_bow_p: Vector3
var gun_flat_start_p: Vector3
var gun_flat_end_p: Vector3
var height_diff: float
var height_diff_bow: float

# Rib distribution range
var rib_start_x: float
var rib_end_x: float

# Derived values
var keel_y: float
var keel_length: float
var stem_height: float


## Calculate all curve data from design parameters
static func calculate(design: ShipDesignParams) -> ShipCurveData:
	var data = ShipCurveData.new()
	
	var length = design.length
	var beam = design.beam
	var rib_count = design.rib_count
	
	# Basic dimensions
	data.keel_length = length * design.keel_ratio
	data.keel_y = -beam * design.keel_depth_ratio
	
	# Stem height scales with ship size
	var min_ribs = 5.0
	var max_ribs = 25.0
	var size_t = clamp((float(rib_count) - min_ribs) / (max_ribs - min_ribs), 0.0, 1.0)
	data.stem_height = lerp(design.stem_height_min, design.stem_height_max, size_t)
	
	var stern_height = data.stem_height
	var bow_height = data.stem_height
	
	# Key spine points
	data.stern_keel = Vector3(-data.keel_length / 2, data.keel_y, 0)
	data.bow_keel = Vector3(data.keel_length / 2, data.keel_y, 0)
	data.stern_top = Vector3(-length / 2 * 0.85, data.keel_y + stern_height, 0)
	data.bow_top = Vector3(length / 2 * 0.85, data.keel_y + bow_height, 0)
	
	# Stem Bezier control points - Gokstad-style bowing OUTWARD
	var curve_out = design.stem_curve_outward
	
	data.stern_s_p0 = data.stern_keel
	# S1/B1: Control points at ~35% of stem height (raised from 25% for higher freeboard)
	data.stern_s_p1 = Vector3(data.stern_top.x - stern_height * curve_out, data.stern_keel.y + stern_height * 0.35, 0)
	# S2/B2: Control points near top of stem
	data.stern_s_p2 = Vector3(data.stern_top.x - stern_height * curve_out * 0.5, data.stern_top.y - stern_height * 0.15, 0)
	data.stern_s_p3 = data.stern_top
	
	data.bow_s_p0 = data.bow_keel
	data.bow_s_p1 = Vector3(data.bow_top.x + bow_height * curve_out, data.bow_keel.y + bow_height * 0.35, 0)
	data.bow_s_p2 = Vector3(data.bow_top.x + bow_height * curve_out * 0.5, data.bow_top.y - bow_height * 0.15, 0)
	data.bow_s_p3 = data.bow_top
	
	# Rib distribution range - keep ribs on the flat keel, not on stems
	# Historically, Viking ships had ribs only along the keel, not on the stem posts
	var keel_margin = data.keel_length * 0.05  # Small margin from keel ends
	data.rib_start_x = data.stern_keel.x + keel_margin
	data.rib_end_x = data.bow_keel.x - keel_margin
	
	# Gunwale parameters
	data.gunwale_y = data.stern_s_p1.y * design.gunwale_height_ratio
	data.half_beam_max = beam * 0.5
	data.flat_start_x = data.stern_keel.x * 0.65
	data.flat_end_x = data.bow_keel.x * 0.65
	
	# Gunwale corner points (starboard - negative Z)
	data.gun_stern = data.stern_s_p2 + Vector3(0, 0, -data.half_beam_max * 0.1)
	data.gun_flat_start = Vector3(data.flat_start_x, data.gunwale_y, -data.half_beam_max)
	data.gun_flat_end = Vector3(data.flat_end_x, data.gunwale_y, -data.half_beam_max)
	data.gun_bow = data.bow_s_p2 + Vector3(0, 0, -data.half_beam_max * 0.1)
	
	# Gunwale corner points (port - positive Z)
	data.gun_stern_p = data.stern_s_p2 + Vector3(0, 0, data.half_beam_max * 0.1)
	data.gun_flat_start_p = Vector3(data.flat_start_x, data.gunwale_y, data.half_beam_max)
	data.gun_flat_end_p = Vector3(data.flat_end_x, data.gunwale_y, data.half_beam_max)
	data.gun_bow_p = data.bow_s_p2 + Vector3(0, 0, data.half_beam_max * 0.1)
	
	data.height_diff = data.gun_stern.y - data.gunwale_y
	data.height_diff_bow = data.gun_bow.y - data.gunwale_y
	
	return data


## Get spine Y coordinate at a given X position
func get_spine_y(x: float) -> float:
	if x < stern_keel.x:
		# On stern stem
		var t = (x - stern_s_p3.x) / (stern_s_p0.x - stern_s_p3.x)
		t = clamp(t, 0.0, 1.0)
		return BezierUtils.point(stern_s_p3, stern_s_p2, stern_s_p1, stern_s_p0, t).y
	elif x > bow_keel.x:
		# On bow stem
		var t = (x - bow_s_p0.x) / (bow_s_p3.x - bow_s_p0.x)
		t = clamp(t, 0.0, 1.0)
		return BezierUtils.point(bow_s_p0, bow_s_p1, bow_s_p2, bow_s_p3, t).y
	else:
		# On flat keel
		return keel_y


## Get gunwale position at a given X position
func get_gunwale_at_x(x: float) -> Dictionary:
	var rib_top_y: float
	var rib_top_z: float
	
	if x < flat_start_x:
		var seg_t = (x - gun_stern.x) / (flat_start_x - gun_stern.x)
		seg_t = clamp(seg_t, 0.0, 1.0)
		var p0 = gun_stern
		var p1 = Vector3(gun_stern.x + (flat_start_x - gun_stern.x) * 0.3, 
						  gunwale_y + height_diff * 0.3, 
						  gun_stern.z - half_beam_max * 0.2)
		var p2 = Vector3(flat_start_x + (gun_stern.x - flat_start_x) * 0.5, 
						  gunwale_y, gun_flat_start.z)
		var p3 = gun_flat_start
		var point = BezierUtils.point(p0, p1, p2, p3, seg_t)
		rib_top_y = point.y
		rib_top_z = abs(point.z)
	elif x > flat_end_x:
		var seg_t = (x - flat_end_x) / (gun_bow.x - flat_end_x)
		seg_t = clamp(seg_t, 0.0, 1.0)
		var p0 = gun_flat_end
		var p1 = Vector3(flat_end_x + (gun_bow.x - flat_end_x) * 0.5, 
						  gunwale_y, gun_flat_end.z)
		var p2 = Vector3(gun_bow.x + (flat_end_x - gun_bow.x) * 0.3, 
						  gunwale_y + height_diff_bow * 0.3, 
						  gun_bow.z - half_beam_max * 0.2)
		var p3 = gun_bow
		var point = BezierUtils.point(p0, p1, p2, p3, seg_t)
		rib_top_y = point.y
		rib_top_z = abs(point.z)
	else:
		# Middle flat section
		rib_top_y = gunwale_y
		rib_top_z = half_beam_max
	
	return {"y": rib_top_y, "z": rib_top_z}
