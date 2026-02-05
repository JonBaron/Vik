class_name HullFrameData
extends RefCounted
## Hull frame data - skeleton structure for planking
## Contains all spant (ribs) and stem endpoints


## A single rib (spant) with breakpoints for each strake
class SpantData:
	var x_position: float = 0.0              # X position along ship
	var strake_points_s: Array = []          # Starboard breakpoints (keel to gunwale)
	var strake_points_p: Array = []          # Port breakpoints (keel to gunwale)
	var keel_point: Vector3 = Vector3.ZERO   # Bottom center point on keel


# All ribs from stern to bow
var spant_list: Array = []

# Stem breakpoints (same count as strakes)
var stern_strake_points: Array = []
var bow_strake_points: Array = []


## Generate complete hull frame with all spant breakpoints
## Each spant has strake_count+1 breakpoints (from keel to gunwale)
static func generate(design: ShipDesignParams, cd: ShipCurveData) -> HullFrameData:
	var frame = HullFrameData.new()
	frame.spant_list = []
	frame.stern_strake_points = []
	frame.bow_strake_points = []
	
	var rib_count = design.rib_count
	var strake_count = design.strake_count
	
	# Generate stern stem breakpoints
	for s in range(strake_count + 1):
		var t = float(s) / float(strake_count)
		var point = BezierUtils.point(cd.stern_s_p0, cd.stern_s_p1, cd.stern_s_p2, cd.stern_s_p3, t)
		frame.stern_strake_points.append(point)
	
	# Generate each spant with breakpoints
	for i in range(rib_count):
		var spant = SpantData.new()
		
		# Position along ship
		var rib_t = float(i) / float(max(1, rib_count - 1))
		spant.x_position = lerp(cd.rib_start_x, cd.rib_end_x, rib_t)
		var x = spant.x_position
		
		# Get hull shape at this position
		var spine_y = cd.get_spine_y(x)
		var gunwale = cd.get_gunwale_at_x(x)
		var top_y = gunwale.y
		var top_z = gunwale.z
		
		spant.keel_point = Vector3(x, spine_y, 0)
		spant.strake_points_s = []
		spant.strake_points_p = []
		
		# Generate breakpoints from keel to gunwale for each strake
		# Using same Bezier curve as hull mesh generation
		var rib_bottom = Vector3(x, spine_y, 0)
		var rib_top_s = Vector3(x, top_y, top_z)   # styrbord = +Z
		var rib_top_p = Vector3(x, top_y, -top_z)  # babord = -Z
		var rib_height = top_y - spine_y
		
		# Bezier control points for rib curve (same as hull mesh)
		var rib_p1_s = rib_bottom + Vector3(0, rib_height * 0.5, top_z * 0.5)
		var rib_p2_s = rib_top_s + Vector3(0, -rib_height * 0.3, 0)
		var rib_p1_p = rib_bottom + Vector3(0, rib_height * 0.5, -top_z * 0.5)
		var rib_p2_p = rib_top_p + Vector3(0, -rib_height * 0.3, 0)
		
		for s in range(strake_count + 1):
			var strake_t = float(s) / float(strake_count)
			var point_s = BezierUtils.point(rib_bottom, rib_p1_s, rib_p2_s, rib_top_s, strake_t)
			var point_p = BezierUtils.point(rib_bottom, rib_p1_p, rib_p2_p, rib_top_p, strake_t)
			spant.strake_points_s.append(point_s)
			spant.strake_points_p.append(point_p)
		
		frame.spant_list.append(spant)
	
	# Generate bow stem breakpoints
	for s in range(strake_count + 1):
		var t = float(s) / float(strake_count)
		var point = BezierUtils.point(cd.bow_s_p0, cd.bow_s_p1, cd.bow_s_p2, cd.bow_s_p3, t)
		frame.bow_strake_points.append(point)
	
	return frame
