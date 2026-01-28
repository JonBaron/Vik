extends RefCounted
class_name BezierShipGenerator
## Generates detailed viking ship meshes using Bezier curves
## Based on historical ship designs (Gokstad, Oseberg, etc.)
## 
## Structure:
## - Keel (kjøl): Main spine, defined by longitudinal Bezier
## - Strakes (bordganger): Hull planks, each a Bezier curve following hull shape
## - Stems (stavner): Bow and stern posts, curved Bezier splines
## - Ribs (spant): Internal frame structure


## Create a wood plank material with procedural texture
static func _create_wood_material(base_color: Color, darker: bool = false) -> StandardMaterial3D:
	var mat = StandardMaterial3D.new()
	
	# Create noise texture for wood grain
	var noise = FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_PERLIN
	noise.frequency = 0.1 if darker else 0.05
	noise.fractal_octaves = 3
	
	var noise_tex = NoiseTexture2D.new()
	noise_tex.noise = noise
	noise_tex.width = 256
	noise_tex.height = 64  # Elongated for plank look
	noise_tex.seamless = true
	
	# Base wood color with slight variation
	mat.albedo_color = base_color
	mat.albedo_texture = noise_tex
	
	# Wood properties
	mat.roughness = 0.75
	mat.metallic = 0.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	
	# Add normal map for depth
	var normal_noise = FastNoiseLite.new()
	normal_noise.noise_type = FastNoiseLite.TYPE_PERLIN
	normal_noise.frequency = 0.2
	
	var normal_tex = NoiseTexture2D.new()
	normal_tex.noise = normal_noise
	normal_tex.width = 256
	normal_tex.height = 64
	normal_tex.seamless = true
	normal_tex.as_normal_map = true
	normal_tex.bump_strength = 2.0
	
	mat.normal_texture = normal_tex
	mat.normal_scale = 0.3
	
	# UV scaling for planks
	mat.uv1_scale = Vector3(4.0, 1.0, 1.0)
	
	return mat


## Create a complete ship with Bezier-based hull
## show_debug_curves: If true, draws the Bezier curves as visible lines
## curves_only: If true, ONLY shows curves (no 3D meshes) for curve design
## strakes_only: If true, ONLY shows strakes (orange lines)
static func create_ship(length: float, beam: float, rib_count: int, show_debug_curves: bool = false, curves_only: bool = true, strakes_only: bool = false) -> Node3D:
	var ship = Node3D.new()
	ship.name = "BezierShip"
	
	# Calculate strake count based on ship size (rib count)
	# Halved for cleaner visualization
	var strake_count: int
	if rib_count <= 3:
		strake_count = max(2, rib_count)  # 2-3 strakes
	elif rib_count <= 8:
		strake_count = 2 + int((rib_count - 3) * 0.3)  # 2-4 strakes
	elif rib_count <= 15:
		strake_count = 3 + int((rib_count - 8) * 0.25)  # 3-5 strakes
	else:
		strake_count = 5 + int((rib_count - 15) * 0.2)  # 5-8 strakes
	strake_count = clamp(strake_count, 2, 8)
	
	# Hull parameters
	var params = {
		"length": length,
		"beam": beam,
		"rib_count": rib_count,
		"depth": beam * 0.45,           # Hull depth (more V-shape)
		"strake_count": strake_count,   # Dynamic based on ship size
		"keel_thickness": 0.08,
		"plank_thickness": 0.025,
		"stem_height": beam * 0.8,      # How high stems rise
		"stem_curve": 0.7,              # Curvature of stems
	}
	
	# Curves only mode - just show the Bezier curves for design
	if curves_only:
		var curves = _create_design_curves(params, strakes_only)
		ship.add_child(curves)
		return ship
	
	# Build NEW hull mesh from Bezier curves
	var hull_mesh = _create_bezier_hull_mesh(params)
	ship.add_child(hull_mesh)
	
	# Add debug curves overlay if requested
	if show_debug_curves:
		var curves = _create_design_curves(params, false)
		ship.add_child(curves)
	
	# Add accessories for larger ships
	if rib_count >= 4:
		var oars = _create_oars(params)
		ship.add_child(oars)
		
		var shields = _create_shields(params)
		ship.add_child(shields)
	
	# Mast for larger ships
	if rib_count >= 6:
		var mast = _create_mast(params)
		ship.add_child(mast)
	
	# Add crew reference figures (scale reference)
	var crew = _create_crew_figures(params)
	ship.add_child(crew)
	
	# Old debug curves disabled
	#if show_debug_curves:
	#	var debug_curves = _create_debug_curves(params)
	#	ship.add_child(debug_curves)
	
	return ship


## Create clean design curves for hull shape design
## SIMPLIFIED: Just the essential curves with labeled control points
static func _create_design_curves(params: Dictionary, strakes_only: bool = false) -> Node3D:
	var curves = Node3D.new()
	curves.name = "DesignCurves"
	
	var length = params.length
	var beam = params.beam
	var rib_count = params.rib_count
	
	# ============================================
	# SYMMETRIC SHIP SPINE
	# 
	#   STERN_TOP                    BOW_TOP (same height)
	#       *                            *
	#        \                          /
	#         \                        /
	#          \                      /
	#   STERN_KEEL *--------------* BOW_KEEL
	#
	# ============================================
	
	# Basic dimensions
	# Gokstad-style: balanced keel and stem proportions
	var keel_length = length * 0.6  # Keel covers 60% of length, stems 20% each side
	var keel_y = -beam * 0.3         # Keel depth
	
	# Stem height scales with ship size (rib_count)
	# Smallest ship (5 ribs) = 0.5m, Largest (25 ribs) = 5.0m
	var min_ribs = 5.0
	var max_ribs = 25.0
	var min_stem_height = 1.0
	var max_stem_height = 5.0
	var size_t = clamp((float(rib_count) - min_ribs) / (max_ribs - min_ribs), 0.0, 1.0)
	var stem_height = lerp(min_stem_height, max_stem_height, size_t)
	
	# Both stems same height
	var stern_height = stem_height
	var bow_height = stem_height
	
	# The 4 key points (symmetric height)
	# Gokstad-style: stern/bow_keel closer to center, tops extend outward
	var stern_keel = Vector3(-keel_length / 2, keel_y, 0)
	var bow_keel = Vector3(keel_length / 2, keel_y, 0)
	# Stem tops extend beyond keel ends (Gokstad has elegant outward curve)
	var stern_top = Vector3(-length / 2 * 0.85, keel_y + stern_height, 0)
	var bow_top = Vector3(length / 2 * 0.85, keel_y + bow_height, 0)
	
	# ============================================
	# KEEL: Simple straight line
	# ============================================
	var keel_p0 = stern_keel
	var keel_p1 = stern_keel.lerp(bow_keel, 0.33)
	var keel_p2 = stern_keel.lerp(bow_keel, 0.66)
	var keel_p3 = bow_keel
	
	# ============================================
	# STERN STEM: Gokstad-style smooth curve from keel to top
	# Curve should bow OUTWARD (away from ship center)
	# S1 controls lower curve, S2 controls upper curve
	# ============================================
	var stern_s_p0 = stern_keel
	# S1: Must be to the LEFT of the direct line (more negative X) to bow outward
	# At low height, pull outward (more negative X)
	var stern_s_p1 = Vector3(stern_top.x - stern_height * 0.15, stern_keel.y + stern_height * 0.25, 0)
	# S2: Near top, slightly outward from top
	var stern_s_p2 = Vector3(stern_top.x - stern_height * 0.08, stern_top.y - stern_height * 0.15, 0)
	var stern_s_p3 = stern_top
	
	# ============================================
	# BOW STEM: Gokstad-style smooth curve from keel to top
	# Curve should bow OUTWARD (away from ship center)
	# B1 controls lower curve, B2 controls upper curve
	# ============================================
	var bow_s_p0 = bow_keel
	# B1: Must be to the RIGHT of the direct line (more positive X) to bow outward
	# At low height, pull outward (more positive X)
	var bow_s_p1 = Vector3(bow_top.x + bow_height * 0.15, bow_keel.y + bow_height * 0.25, 0)
	# B2: Near top, slightly outward from top
	var bow_s_p2 = Vector3(bow_top.x + bow_height * 0.08, bow_top.y - bow_height * 0.15, 0)
	var bow_s_p3 = bow_top
	
	# ============================================
	# DRAW CURVES
	# ============================================
	curves.add_child(_draw_curve(keel_p0, keel_p1, keel_p2, keel_p3, Color.RED, 0.05))
	curves.add_child(_draw_curve(stern_s_p0, stern_s_p1, stern_s_p2, stern_s_p3, Color.RED, 0.05))
	curves.add_child(_draw_curve(bow_s_p0, bow_s_p1, bow_s_p2, bow_s_p3, Color.RED, 0.05))
	
	# ============================================
	# LABELED CONTROL POINTS with meter measurements
	# X=0 is ship center (mast), Y is relative to keel bottom
	# ============================================
	var keel_bottom_y = keel_y  # Reference point for Y measurements
	
	curves.add_child(_create_labeled_point_with_meters(stern_keel, "STERN_KEEL", Color.YELLOW, keel_bottom_y))
	curves.add_child(_create_labeled_point_with_meters(bow_keel, "BOW_KEEL", Color.YELLOW, keel_bottom_y))
	curves.add_child(_create_labeled_point_with_meters(stern_top, "STERN_TOP", Color.MAGENTA, keel_bottom_y))
	curves.add_child(_create_labeled_point_with_meters(bow_top, "BOW_TOP", Color.MAGENTA, keel_bottom_y))
	
	# Control points (smaller, with labels and measurements)
	curves.add_child(_create_labeled_point_with_meters(stern_s_p1, "S1", Color.ORANGE, keel_bottom_y, 0.06))
	curves.add_child(_create_labeled_point_with_meters(stern_s_p2, "S2", Color.ORANGE, keel_bottom_y, 0.06))
	curves.add_child(_create_labeled_point_with_meters(bow_s_p1, "B1", Color.CYAN, keel_bottom_y, 0.06))
	curves.add_child(_create_labeled_point_with_meters(bow_s_p2, "B2", Color.CYAN, keel_bottom_y, 0.06))
	
	# ============================================
	# GUNWALE (REKKE) - Top edge of hull (WHITE)
	# Goes from S2, curves down to flat section at S1/B1 height,
	# flat from -50% to +50%, then curves up to B2
	# ============================================
	var gunwale_y = stern_s_p1.y * 0.85  # Height at S1/B1 level, reduced 15%
	var half_beam_max = beam * 0.5  # Max width at midship
	
	# Key points for gunwale
	var flat_start_x = stern_keel.x * 0.65  # 15% further out from center
	var flat_end_x = bow_keel.x * 0.65      # 15% further out from center
	
	# Gunwale points (starboard side, Z = negative)
	var gun_stern = stern_s_p2 + Vector3(0, 0, -half_beam_max * 0.1)  # Near S2
	var gun_flat_start = Vector3(flat_start_x, gunwale_y, -half_beam_max)
	var gun_flat_end = Vector3(flat_end_x, gunwale_y, -half_beam_max)
	var gun_bow = bow_s_p2 + Vector3(0, 0, -half_beam_max * 0.1)  # Near B2
	
	# Starboard gunwale: S2 → flat start (curve DOWN with smooth transition at GS)
	var height_diff = gun_stern.y - gunwale_y
	curves.add_child(_draw_curve(gun_stern,
		Vector3(gun_stern.x + (flat_start_x - gun_stern.x) * 0.3, gunwale_y + height_diff * 0.3, gun_stern.z - half_beam_max * 0.2),
		Vector3(flat_start_x + (gun_stern.x - flat_start_x) * 0.5, gunwale_y, gun_flat_start.z),  # P2 horizontal for smooth transition
		gun_flat_start, Color.WHITE, 0.03))
	
	# Starboard gunwale: flat section (with smooth entry/exit)
	curves.add_child(_draw_curve(gun_flat_start,
		gun_flat_start + Vector3((flat_end_x - flat_start_x) * 0.4, 0, 0),  # Longer control arm
		gun_flat_end + Vector3((flat_start_x - flat_end_x) * 0.4, 0, 0),
		gun_flat_end, Color.WHITE, 0.03))
	
	# Starboard gunwale: flat end → B2 (curve UP with smooth transition from GE)
	var height_diff_bow = gun_bow.y - gunwale_y
	curves.add_child(_draw_curve(gun_flat_end,
		Vector3(flat_end_x + (gun_bow.x - flat_end_x) * 0.5, gunwale_y, gun_flat_end.z),  # P1 horizontal for smooth transition
		Vector3(gun_bow.x + (flat_end_x - gun_bow.x) * 0.3, gunwale_y + height_diff_bow * 0.3, gun_bow.z - half_beam_max * 0.2),
		gun_bow, Color.WHITE, 0.03))
	
	# Port gunwale (mirror, Z = positive)
	var gun_stern_p = stern_s_p2 + Vector3(0, 0, half_beam_max * 0.1)
	var gun_flat_start_p = Vector3(flat_start_x, gunwale_y, half_beam_max)
	var gun_flat_end_p = Vector3(flat_end_x, gunwale_y, half_beam_max)
	var gun_bow_p = bow_s_p2 + Vector3(0, 0, half_beam_max * 0.1)
	
	# Port: S2 → flat start (curve DOWN with smooth transition)
	curves.add_child(_draw_curve(gun_stern_p,
		Vector3(gun_stern_p.x + (flat_start_x - gun_stern_p.x) * 0.3, gunwale_y + height_diff * 0.3, gun_stern_p.z + half_beam_max * 0.2),
		Vector3(flat_start_x + (gun_stern_p.x - flat_start_x) * 0.5, gunwale_y, gun_flat_start_p.z),
		gun_flat_start_p, Color.WHITE, 0.03))
	
	# Port: flat section (with smooth entry/exit)
	curves.add_child(_draw_curve(gun_flat_start_p,
		gun_flat_start_p + Vector3((flat_end_x - flat_start_x) * 0.4, 0, 0),
		gun_flat_end_p + Vector3((flat_start_x - flat_end_x) * 0.4, 0, 0),
		gun_flat_end_p, Color.WHITE, 0.03))
	
	# Port: flat end → B2 (curve UP with smooth transition)
	curves.add_child(_draw_curve(gun_flat_end_p,
		Vector3(flat_end_x + (gun_bow_p.x - flat_end_x) * 0.5, gunwale_y, gun_flat_end_p.z),
		Vector3(gun_bow_p.x + (flat_end_x - gun_bow_p.x) * 0.3, gunwale_y + height_diff_bow * 0.3, gun_bow_p.z + half_beam_max * 0.2),
		gun_bow_p, Color.WHITE, 0.03))
	
	# Mark gunwale key points with measurements
	curves.add_child(_create_labeled_point_with_meters(gun_flat_start, "GS", Color.WHITE, keel_bottom_y, 0.05))
	curves.add_child(_create_labeled_point_with_meters(gun_flat_end, "GE", Color.WHITE, keel_bottom_y, 0.05))
	
	# ============================================
	# RIBS (SPANT) - Distributed along the spine from stern_s_p1 to bow_s_p1
	# Ribs go from the spine (red curve) up to the gunwale (white curve)
	# We extend slightly onto the stems (where hull planking ends)
	# ============================================
	
	# Calculate rib distribution range
	# Ribs should cover from ~halfway up stern stem to ~halfway up bow stem
	# This means covering more of the red spine line
	var rib_start_x = stern_keel.x + (stern_s_p1.x - stern_keel.x) * 0.5  # Halfway onto stern stem
	var rib_end_x = bow_keel.x + (bow_s_p1.x - bow_keel.x) * 0.5  # Halfway onto bow stem
	
	for i in range(rib_count):
		# Distribute ribs evenly across the hull area (from stern stem to bow stem)
		var t = float(i) / float(max(1, rib_count - 1))
		var x = lerp(rib_start_x, rib_end_x, t)
		
		# Find spine Y at this X position (on the red curve)
		var spine_y: float
		if x < stern_keel.x:
			# On stern stem
			var seg_t = (x - stern_s_p1.x) / (stern_keel.x - stern_s_p1.x)
			seg_t = clamp(seg_t, 0.0, 1.0)
			# Approximate: lerp between stern_s_p1 and stern_keel heights
			spine_y = lerp(stern_s_p1.y, stern_keel.y, seg_t)
		elif x > bow_keel.x:
			# On bow stem  
			var seg_t = (x - bow_keel.x) / (bow_s_p1.x - bow_keel.x)
			seg_t = clamp(seg_t, 0.0, 1.0)
			spine_y = lerp(bow_keel.y, bow_s_p1.y, seg_t)
		else:
			# On keel (flat section)
			spine_y = keel_y
		
		# Find gunwale position at this X
		# The gunwale has 3 segments: stern curve, flat middle, bow curve
		var rib_top_y: float
		var rib_top_z: float
		
		if x < flat_start_x:
			# In stern curve section (S2 → GS)
			var seg_t = (x - gun_stern.x) / (flat_start_x - gun_stern.x)
			seg_t = clamp(seg_t, 0.0, 1.0)
			# Interpolate along the stern→GS bezier curve
			var p0 = gun_stern
			var p1 = Vector3(gun_stern.x + (flat_start_x - gun_stern.x) * 0.3, gunwale_y + height_diff * 0.3, gun_stern.z - half_beam_max * 0.2)
			var p2 = Vector3(flat_start_x + (gun_stern.x - flat_start_x) * 0.5, gunwale_y, gun_flat_start.z)
			var p3 = gun_flat_start
			var point = bezier_point(p0, p1, p2, p3, seg_t)
			rib_top_y = point.y
			rib_top_z = abs(point.z)
		elif x > flat_end_x:
			# In bow curve section (GE → B2)
			var seg_t = (x - flat_end_x) / (gun_bow.x - flat_end_x)
			seg_t = clamp(seg_t, 0.0, 1.0)
			var p0 = gun_flat_end
			var p1 = Vector3(flat_end_x + (gun_bow.x - flat_end_x) * 0.5, gunwale_y, gun_flat_end.z)
			var p2 = Vector3(gun_bow.x + (flat_end_x - gun_bow.x) * 0.3, gunwale_y + height_diff_bow * 0.3, gun_bow.z - half_beam_max * 0.2)
			var p3 = gun_bow
			var point = bezier_point(p0, p1, p2, p3, seg_t)
			rib_top_y = point.y
			rib_top_z = abs(point.z)
		else:
			# In flat section (GS → GE)
			rib_top_y = gunwale_y
			rib_top_z = half_beam_max
		
		# Rib bottom on spine (follows the red curve)
		var rib_bottom = Vector3(x, spine_y, 0)
		# Rib top on gunwale (starboard and port)
		var rib_top_s = Vector3(x, rib_top_y, -rib_top_z)
		var rib_top_p = Vector3(x, rib_top_y, rib_top_z)
		
		# Height from spine to gunwale
		var rib_height = rib_top_y - spine_y
		
		# Starboard rib - bezier curve with no X movement
		curves.add_child(_draw_curve(rib_bottom, 
			rib_bottom + Vector3(0, rib_height * 0.5, -rib_top_z * 0.5),
			rib_top_s + Vector3(0, -rib_height * 0.3, 0),
			rib_top_s, Color.CYAN, 0.02))
		# Port rib
		curves.add_child(_draw_curve(rib_bottom,
			rib_bottom + Vector3(0, rib_height * 0.5, rib_top_z * 0.5),
			rib_top_p + Vector3(0, -rib_height * 0.3, 0),
			rib_top_p, Color.CYAN, 0.02))
	
	# ============================================
	# STRAKES (BORDGANGER) - Follow the ribs from keel to gunwale
	# ============================================
	var strake_count = 5  # Number of strakes
	var strake_color = Color.ORANGE
	
	# For each strake level (from keel to gunwale)
	for s in range(1, strake_count + 1):
		var strake_t = float(s) / float(strake_count + 1)  # 0 = keel, 1 = gunwale
		
		# Collect points along this strake for all ribs
		var strake_points_s: Array[Vector3] = []  # Starboard
		var strake_points_p: Array[Vector3] = []  # Port
		
		# Start point on STERN stem (red curve) - at the strake height
		var stern_strake_point = bezier_point(stern_s_p0, stern_s_p1, stern_s_p2, stern_s_p3, strake_t)
		strake_points_s.append(stern_strake_point)
		strake_points_p.append(stern_strake_point)
		
		# Use same X distribution as ribs (from rib_start_x to rib_end_x)
		for i in range(rib_count):
			var t = float(i) / float(max(1, rib_count - 1))
			var x = lerp(rib_start_x, rib_end_x, t)
			
			# Find gunwale position at this X (same logic as ribs)
			var rib_top_y: float
			var rib_top_z: float
			
			if x < flat_start_x:
				var seg_t = (x - gun_stern.x) / (flat_start_x - gun_stern.x)
				seg_t = clamp(seg_t, 0.0, 1.0)
				var p0 = gun_stern
				var p1 = Vector3(gun_stern.x + (flat_start_x - gun_stern.x) * 0.3, gunwale_y + height_diff * 0.3, gun_stern.z - half_beam_max * 0.2)
				var p2 = Vector3(flat_start_x + (gun_stern.x - flat_start_x) * 0.5, gunwale_y, gun_flat_start.z)
				var p3 = gun_flat_start
				var point = bezier_point(p0, p1, p2, p3, seg_t)
				rib_top_y = point.y
				rib_top_z = abs(point.z)
			elif x > flat_end_x:
				var seg_t = (x - flat_end_x) / (gun_bow.x - flat_end_x)
				seg_t = clamp(seg_t, 0.0, 1.0)
				var p0 = gun_flat_end
				var p1 = Vector3(flat_end_x + (gun_bow.x - flat_end_x) * 0.5, gunwale_y, gun_flat_end.z)
				var p2 = Vector3(gun_bow.x + (flat_end_x - gun_bow.x) * 0.3, gunwale_y + height_diff_bow * 0.3, gun_bow.z - half_beam_max * 0.2)
				var p3 = gun_bow
				var point = bezier_point(p0, p1, p2, p3, seg_t)
				rib_top_y = point.y
				rib_top_z = abs(point.z)
			else:
				rib_top_y = gunwale_y
				rib_top_z = half_beam_max
			
			# Find spine Y at this X position (same logic as ribs)
			var strake_spine_y: float
			if x < stern_keel.x:
				var seg_t = (x - stern_s_p1.x) / (stern_keel.x - stern_s_p1.x)
				seg_t = clamp(seg_t, 0.0, 1.0)
				strake_spine_y = lerp(stern_s_p1.y, stern_keel.y, seg_t)
			elif x > bow_keel.x:
				var seg_t = (x - bow_keel.x) / (bow_s_p1.x - bow_keel.x)
				seg_t = clamp(seg_t, 0.0, 1.0)
				strake_spine_y = lerp(bow_keel.y, bow_s_p1.y, seg_t)
			else:
				strake_spine_y = keel_y
			
			# Interpolate along the rib from spine to gunwale
			var rib_bottom = Vector3(x, strake_spine_y, 0)
			var rib_top_s = Vector3(x, rib_top_y, -rib_top_z)
			var rib_top_p = Vector3(x, rib_top_y, rib_top_z)
			
			# Height from spine to gunwale
			var rib_height = rib_top_y - strake_spine_y
			
			# Point on rib at strake_t (using bezier for curved rib shape)
			var rib_p1_s = rib_bottom + Vector3(0, rib_height * 0.5, -rib_top_z * 0.5)
			var rib_p2_s = rib_top_s + Vector3(0, -rib_height * 0.3, 0)
			var strake_point_s = bezier_point(rib_bottom, rib_p1_s, rib_p2_s, rib_top_s, strake_t)
			strake_points_s.append(strake_point_s)
			
			var rib_p1_p = rib_bottom + Vector3(0, rib_height * 0.5, rib_top_z * 0.5)
			var rib_p2_p = rib_top_p + Vector3(0, -rib_height * 0.3, 0)
			var strake_point_p = bezier_point(rib_bottom, rib_p1_p, rib_p2_p, rib_top_p, strake_t)
			strake_points_p.append(strake_point_p)
		
		# End point on BOW stem (red curve)
		var bow_strake_point = bezier_point(bow_s_p0, bow_s_p1, bow_s_p2, bow_s_p3, strake_t)
		strake_points_s.append(bow_strake_point)
		strake_points_p.append(bow_strake_point)
		
		# Draw strake as connected bezier segments
		for i in range(strake_points_s.size() - 1):
			var p0_s = strake_points_s[i]
			var p3_s = strake_points_s[i + 1]
			var mid_s = (p0_s + p3_s) * 0.5
			curves.add_child(_draw_curve(p0_s, p0_s.lerp(mid_s, 0.5), mid_s.lerp(p3_s, 0.5), p3_s, strake_color, 0.015))
			
			var p0_p = strake_points_p[i]
			var p3_p = strake_points_p[i + 1]
			var mid_p = (p0_p + p3_p) * 0.5
			curves.add_child(_draw_curve(p0_p, p0_p.lerp(mid_p, 0.5), mid_p.lerp(p3_p, 0.5), p3_p, strake_color, 0.015))
	
	# ============================================
	# XYZ AXIS INDICATOR
	# ============================================
	var axis_length = beam * 0.5
	var axis_origin = Vector3(0, keel_y - beam * 0.3, 0)
	# X axis (RED) - length direction
	curves.add_child(_draw_curve(axis_origin, axis_origin + Vector3(axis_length * 0.33, 0, 0),
		axis_origin + Vector3(axis_length * 0.66, 0, 0), axis_origin + Vector3(axis_length, 0, 0), Color.RED, 0.02))
	curves.add_child(_create_labeled_point(axis_origin + Vector3(axis_length, 0, 0), "X", Color.RED, 0.04))
	# Y axis (GREEN) - up direction
	curves.add_child(_draw_curve(axis_origin, axis_origin + Vector3(0, axis_length * 0.33, 0),
		axis_origin + Vector3(0, axis_length * 0.66, 0), axis_origin + Vector3(0, axis_length, 0), Color.GREEN, 0.02))
	curves.add_child(_create_labeled_point(axis_origin + Vector3(0, axis_length, 0), "Y", Color.GREEN, 0.04))
	# Z axis (BLUE) - beam direction
	curves.add_child(_draw_curve(axis_origin, axis_origin + Vector3(0, 0, axis_length * 0.33),
		axis_origin + Vector3(0, 0, axis_length * 0.66), axis_origin + Vector3(0, 0, axis_length), Color.BLUE, 0.02))
	curves.add_child(_create_labeled_point(axis_origin + Vector3(0, 0, axis_length), "Z", Color.BLUE, 0.04))
	
	return curves


## Create 3D hull mesh from Bezier curves
static func _create_bezier_hull_mesh(params: Dictionary) -> Node3D:
	var hull = Node3D.new()
	hull.name = "BezierHull"
	
	var length = params.length
	var beam = params.beam
	var rib_count = params.rib_count
	
	# ============================================
	# MUST MATCH _create_design_curves EXACTLY
	# ============================================
	var keel_length = length * 0.6  # Gokstad-style: 60% keel
	var keel_y = -beam * 0.3
	
	var min_ribs = 5.0
	var max_ribs = 25.0
	var min_stem_height = 1.0
	var max_stem_height = 5.0
	var size_t = clamp((float(rib_count) - min_ribs) / (max_ribs - min_ribs), 0.0, 1.0)
	var stem_height = lerp(min_stem_height, max_stem_height, size_t)
	
	var stern_height = stem_height
	var bow_height = stem_height
	
	var stern_keel = Vector3(-keel_length / 2, keel_y, 0)
	var bow_keel = Vector3(keel_length / 2, keel_y, 0)
	# Stem tops extend beyond keel ends (Gokstad has elegant outward curve)
	var stern_top = Vector3(-length / 2 * 0.85, keel_y + stern_height, 0)
	var bow_top = Vector3(length / 2 * 0.85, keel_y + bow_height, 0)
	
	# Stem curves - Gokstad-style bowing OUTWARD
	var stern_s_p0 = stern_keel
	var stern_s_p1 = Vector3(stern_top.x - stern_height * 0.15, stern_keel.y + stern_height * 0.25, 0)
	var stern_s_p2 = Vector3(stern_top.x - stern_height * 0.08, stern_top.y - stern_height * 0.15, 0)
	var stern_s_p3 = stern_top
	
	var bow_s_p0 = bow_keel
	var bow_s_p1 = Vector3(bow_top.x + bow_height * 0.15, bow_keel.y + bow_height * 0.25, 0)
	var bow_s_p2 = Vector3(bow_top.x + bow_height * 0.08, bow_top.y - bow_height * 0.15, 0)
	var bow_s_p3 = bow_top
	
	# Calculate rib distribution range (same as design curves)
	var rib_start_x = stern_keel.x + (stern_s_p1.x - stern_keel.x) * 0.5
	var rib_end_x = bow_keel.x + (bow_s_p1.x - bow_keel.x) * 0.5
	
	# Gunwale parameters
	var gunwale_y = stern_s_p1.y * 0.85
	var half_beam_max = beam * 0.5
	var flat_start_x = stern_keel.x * 0.65
	var flat_end_x = bow_keel.x * 0.65
	
	var gun_stern = stern_s_p2 + Vector3(0, 0, -half_beam_max * 0.1)
	var gun_flat_start = Vector3(flat_start_x, gunwale_y, -half_beam_max)
	var gun_flat_end = Vector3(flat_end_x, gunwale_y, -half_beam_max)
	var gun_bow = bow_s_p2 + Vector3(0, 0, -half_beam_max * 0.1)
	var height_diff = gun_stern.y - gunwale_y
	var height_diff_bow = gun_bow.y - gunwale_y
	
	# Number of strakes for mesh
	var strake_count = 8
	var segments_per_section = rib_count + 2  # ribs plus stem endpoints
	
	# Build grid of points: rows = strakes (0=keel, strake_count=gunwale), cols = position along ship
	var grid_s: Array = []  # Starboard
	var grid_p: Array = []  # Port
	
	for s in range(strake_count + 1):
		var strake_t = float(s) / float(strake_count)
		var row_s: Array[Vector3] = []
		var row_p: Array[Vector3] = []
		
		# Stern stem point
		var stern_point = bezier_point(stern_s_p0, stern_s_p1, stern_s_p2, stern_s_p3, strake_t)
		row_s.append(stern_point)
		row_p.append(stern_point)
		
		# Points along ribs - use same X distribution as design curves
		for i in range(rib_count):
			var t = float(i) / float(max(1, rib_count - 1))
			var x = lerp(rib_start_x, rib_end_x, t)
			
			# Find spine Y at this X position
			var spine_y: float
			if x < stern_keel.x:
				var seg_t = (x - stern_s_p1.x) / (stern_keel.x - stern_s_p1.x)
				seg_t = clamp(seg_t, 0.0, 1.0)
				spine_y = lerp(stern_s_p1.y, stern_keel.y, seg_t)
			elif x > bow_keel.x:
				var seg_t = (x - bow_keel.x) / (bow_s_p1.x - bow_keel.x)
				seg_t = clamp(seg_t, 0.0, 1.0)
				spine_y = lerp(bow_keel.y, bow_s_p1.y, seg_t)
			else:
				spine_y = keel_y
			
			var rib_top_y: float
			var rib_top_z: float
			
			if x < flat_start_x:
				var seg_t = clamp((x - gun_stern.x) / (flat_start_x - gun_stern.x), 0.0, 1.0)
				var p0 = gun_stern
				var p1 = Vector3(gun_stern.x + (flat_start_x - gun_stern.x) * 0.3, gunwale_y + height_diff * 0.3, gun_stern.z - half_beam_max * 0.2)
				var p2 = Vector3(flat_start_x + (gun_stern.x - flat_start_x) * 0.5, gunwale_y, gun_flat_start.z)
				var p3 = gun_flat_start
				var point = bezier_point(p0, p1, p2, p3, seg_t)
				rib_top_y = point.y
				rib_top_z = abs(point.z)
			elif x > flat_end_x:
				var seg_t = clamp((x - flat_end_x) / (gun_bow.x - flat_end_x), 0.0, 1.0)
				var p0 = gun_flat_end
				var p1 = Vector3(flat_end_x + (gun_bow.x - flat_end_x) * 0.5, gunwale_y, gun_flat_end.z)
				var p2 = Vector3(gun_bow.x + (flat_end_x - gun_bow.x) * 0.3, gunwale_y + height_diff_bow * 0.3, gun_bow.z - half_beam_max * 0.2)
				var p3 = gun_bow
				var point = bezier_point(p0, p1, p2, p3, seg_t)
				rib_top_y = point.y
				rib_top_z = abs(point.z)
			else:
				rib_top_y = gunwale_y
				rib_top_z = half_beam_max
			
			# Rib bottom on spine (follows the red curve)
			var rib_bottom = Vector3(x, spine_y, 0)
			var rib_top_s = Vector3(x, rib_top_y, -rib_top_z)
			var rib_top_p = Vector3(x, rib_top_y, rib_top_z)
			
			# Height from spine to gunwale
			var rib_height = rib_top_y - spine_y
			
			var rib_p1_s = rib_bottom + Vector3(0, rib_height * 0.5, -rib_top_z * 0.5)
			var rib_p2_s = rib_top_s + Vector3(0, -rib_height * 0.3, 0)
			var strake_point_s = bezier_point(rib_bottom, rib_p1_s, rib_p2_s, rib_top_s, strake_t)
			row_s.append(strake_point_s)
			
			var rib_p1_p = rib_bottom + Vector3(0, rib_height * 0.5, rib_top_z * 0.5)
			var rib_p2_p = rib_top_p + Vector3(0, -rib_height * 0.3, 0)
			var strake_point_p = bezier_point(rib_bottom, rib_p1_p, rib_p2_p, rib_top_p, strake_t)
			row_p.append(strake_point_p)
		
		# Bow stem point
		var bow_point = bezier_point(bow_s_p0, bow_s_p1, bow_s_p2, bow_s_p3, strake_t)
		row_s.append(bow_point)
		row_p.append(bow_point)
		
		grid_s.append(row_s)
		grid_p.append(row_p)
	
	# Generate mesh from grid
	var vertices = PackedVector3Array()
	var normals = PackedVector3Array()
	var indices = PackedInt32Array()
	
	var cols = grid_s[0].size()
	var rows = grid_s.size()
	
	# Add vertices for starboard side
	for row in range(rows):
		for col in range(cols):
			vertices.append(grid_s[row][col])
	
	# Add vertices for port side
	var port_offset = rows * cols
	for row in range(rows):
		for col in range(cols):
			vertices.append(grid_p[row][col])
	
	# Generate triangles for starboard (reverse winding for inside view)
	for row in range(rows - 1):
		for col in range(cols - 1):
			var v0 = row * cols + col
			var v1 = row * cols + col + 1
			var v2 = (row + 1) * cols + col
			var v3 = (row + 1) * cols + col + 1
			# Two triangles per quad
			indices.append(v0)
			indices.append(v2)
			indices.append(v1)
			indices.append(v1)
			indices.append(v2)
			indices.append(v3)
	
	# Generate triangles for port
	for row in range(rows - 1):
		for col in range(cols - 1):
			var v0 = port_offset + row * cols + col
			var v1 = port_offset + row * cols + col + 1
			var v2 = port_offset + (row + 1) * cols + col
			var v3 = port_offset + (row + 1) * cols + col + 1
			# Two triangles per quad (opposite winding)
			indices.append(v0)
			indices.append(v1)
			indices.append(v2)
			indices.append(v1)
			indices.append(v3)
			indices.append(v2)
	
	# Calculate normals
	normals.resize(vertices.size())
	for i in range(0, indices.size(), 3):
		var i0 = indices[i]
		var i1 = indices[i + 1]
		var i2 = indices[i + 2]
		var v0 = vertices[i0]
		var v1 = vertices[i1]
		var v2 = vertices[i2]
		var normal = (v1 - v0).cross(v2 - v0).normalized()
		normals[i0] += normal
		normals[i1] += normal
		normals[i2] += normal
	for i in range(normals.size()):
		normals[i] = normals[i].normalized()
	
	# Create mesh
	var mesh = ArrayMesh.new()
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.mesh = mesh
	mesh_instance.name = "HullMesh"
	
	# Wood material with plank texture
	var mat = _create_wood_material(Color(0.55, 0.38, 0.22))  # Hull wood brown
	mesh_instance.material_override = mat
	
	hull.add_child(mesh_instance)
	
	# ============================================
	# KEEL AND STEMS MESH (the red spine)
	# ============================================
	var keel_thickness = beam * 0.04
	var keel_height = beam * 0.08
	
	# Keel material - darker wood with texture
	var keel_mat = _create_wood_material(Color(0.32, 0.2, 0.1), true)  # Dark oak
	
	# Create full spine mesh (stern stem → keel → bow stem) as one continuous curve
	var spine_mesh = _create_full_spine_mesh(
		stern_top, stern_keel,
		bow_keel, bow_top,
		stern_s_p1, stern_s_p2,
		bow_s_p1, bow_s_p2,
		keel_thickness, keel_height
	)
	spine_mesh.material_override = keel_mat
	hull.add_child(spine_mesh)
	
	# ============================================
	# DECK MESH - Flat surface inside the ship
	# Anchored at 2nd strake height at midship (X=0)
	# Follows the bordgang curve for width, flat in Y
	# ============================================
	
	# Calculate deck height from 2nd strake at midship (X=0)
	# strake_count is the number of strakes, 2nd strake is index 1
	# At midship, hull is at full beam
	var strake_index_for_deck = min(1, strake_count - 1)  # 2nd strake (0-indexed)
	var strake_height_ratio = float(strake_index_for_deck + 1) / float(strake_count)
	# Deck Y is at the 2nd strake level, relative to keel
	var deck_y = keel_y + (gunwale_y - keel_y) * strake_height_ratio
	
	# Collect deck edge points (follow hull shape for Z, flat for Y)
	var deck_points_s: Array[Vector3] = []  # Starboard edge
	var deck_points_p: Array[Vector3] = []  # Port edge
	
	# Stern point (where deck meets stern)
	var stern_deck = Vector3(stern_keel.x, deck_y, 0)
	deck_points_s.append(stern_deck)
	deck_points_p.append(stern_deck)
	
	# Points along the ship - width follows 2nd strake
	for i in range(rib_count):
		var t = float(i) / float(max(1, rib_count - 1))
		var x = lerp(stern_keel.x, bow_keel.x, t)
		
		# Calculate width at this X position using the rib curve logic
		# At midship (t=0.5), width should be full beam * strake ratio
		# At stems, width tapers to 0
		var rib_t: float
		if x < flat_start_x:
			rib_t = clamp((x - stern_keel.x) / (flat_start_x - stern_keel.x), 0.0, 1.0) * 0.5
		elif x > flat_end_x:
			rib_t = 0.5 + clamp((x - flat_end_x) / (bow_keel.x - flat_end_x), 0.0, 1.0) * 0.5
		else:
			rib_t = 0.5  # Midship - full width
		
		# Width factor (0 at stems, 1 at midship)
		var width_factor = sin(rib_t * PI)
		var deck_z = half_beam_max * width_factor * strake_height_ratio * 0.9  # Slightly inward
		
		deck_points_s.append(Vector3(x, deck_y, -deck_z))
		deck_points_p.append(Vector3(x, deck_y, deck_z))
	
	# Bow point (where deck meets bow)
	var bow_deck = Vector3(bow_keel.x, deck_y, 0)
	deck_points_s.append(bow_deck)
	deck_points_p.append(bow_deck)
	
	# Create deck mesh
	var deck_vertices = PackedVector3Array()
	var deck_normals = PackedVector3Array()
	var deck_indices = PackedInt32Array()
	
	# Add all points - starboard then port
	for p in deck_points_s:
		deck_vertices.append(p)
	for p in deck_points_p:
		deck_vertices.append(p)
	
	var num_points = deck_points_s.size()
	
	# Create triangles between starboard and port edges
	for i in range(num_points - 1):
		var s0 = i
		var s1 = i + 1
		var p0 = num_points + i
		var p1 = num_points + i + 1
		
		# Two triangles per quad
		deck_indices.append(s0)
		deck_indices.append(p0)
		deck_indices.append(s1)
		
		deck_indices.append(s1)
		deck_indices.append(p0)
		deck_indices.append(p1)
	
	# All normals point up
	for i in range(deck_vertices.size()):
		deck_normals.append(Vector3(0, 1, 0))
	
	var deck_mesh = ArrayMesh.new()
	var deck_arrays = []
	deck_arrays.resize(Mesh.ARRAY_MAX)
	deck_arrays[Mesh.ARRAY_VERTEX] = deck_vertices
	deck_arrays[Mesh.ARRAY_NORMAL] = deck_normals
	deck_arrays[Mesh.ARRAY_INDEX] = deck_indices
	deck_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, deck_arrays)
	
	var deck_instance = MeshInstance3D.new()
	deck_instance.mesh = deck_mesh
	deck_instance.name = "DeckMesh"
	
	# Deck material - lighter wood planks with texture
	var deck_mat = _create_wood_material(Color(0.65, 0.5, 0.32))  # Light pine
	deck_instance.material_override = deck_mat
	
	hull.add_child(deck_instance)
	
	return hull


## Create a straight plank mesh between two points
static func _create_spine_plank(p0: Vector3, p1: Vector3, thickness: float, height: float) -> MeshInstance3D:
	var mesh_instance = MeshInstance3D.new()
	var vertices = PackedVector3Array()
	var normals = PackedVector3Array()
	var indices = PackedInt32Array()
	
	var direction = (p1 - p0).normalized()
	var up = Vector3(0, 1, 0)
	var right = direction.cross(up).normalized()
	if right.length() < 0.01:
		right = Vector3(0, 0, 1)
	
	var half_t = thickness * 0.5
	var half_h = height * 0.5
	
	# 8 vertices for a box
	# Bottom face at p0
	vertices.append(p0 + right * half_t - up * half_h)  # 0
	vertices.append(p0 - right * half_t - up * half_h)  # 1
	vertices.append(p0 - right * half_t + up * half_h)  # 2
	vertices.append(p0 + right * half_t + up * half_h)  # 3
	# Top face at p1
	vertices.append(p1 + right * half_t - up * half_h)  # 4
	vertices.append(p1 - right * half_t - up * half_h)  # 5
	vertices.append(p1 - right * half_t + up * half_h)  # 6
	vertices.append(p1 + right * half_t + up * half_h)  # 7
	
	# 6 faces, 2 triangles each = 36 indices
	# Front (0,1,2,3)
	indices.append_array([0, 2, 1, 0, 3, 2])
	# Back (4,5,6,7)
	indices.append_array([4, 5, 6, 4, 6, 7])
	# Top (3,2,6,7)
	indices.append_array([3, 6, 2, 3, 7, 6])
	# Bottom (0,1,5,4)
	indices.append_array([0, 1, 5, 0, 5, 4])
	# Left (1,2,6,5)
	indices.append_array([1, 2, 6, 1, 6, 5])
	# Right (0,4,7,3)
	indices.append_array([0, 4, 7, 0, 7, 3])
	
	# Simple normals
	for i in range(8):
		normals.append(Vector3(0, 1, 0))
	
	var mesh = ArrayMesh.new()
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	
	mesh_instance.mesh = mesh
	return mesh_instance


## Create a curved plank mesh along a Bezier curve
static func _create_curved_spine_plank(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, thickness: float, height: float) -> MeshInstance3D:
	var mesh_instance = MeshInstance3D.new()
	var vertices = PackedVector3Array()
	var normals = PackedVector3Array()
	var indices = PackedInt32Array()
	
	var segments = 16
	var half_t = thickness * 0.5
	var half_h = height * 0.5
	
	# Track previous right vector to ensure consistent orientation
	var prev_right = Vector3.ZERO
	
	# Generate vertices along the curve
	for i in range(segments + 1):
		var t = float(i) / float(segments)
		var pos = bezier_point(p0, p1, p2, p3, t)
		var tangent = bezier_tangent(p0, p1, p2, p3, t).normalized()
		if tangent.length_squared() < 0.0001:
			tangent = (p3 - p0).normalized()
		
		# Use Z-axis as primary reference for "right" (ship goes along X)
		# This keeps the plank oriented consistently in the XY plane
		var right: Vector3
		var up: Vector3
		
		# For a stem that curves in XY plane, right should be along Z
		right = Vector3(0, 0, 1)
		up = right.cross(tangent).normalized()
		if up.length_squared() < 0.0001:
			up = Vector3(0, 1, 0)
		right = tangent.cross(up).normalized()
		if right.length_squared() < 0.0001:
			right = Vector3(0, 0, 1)
		
		# Ensure consistent orientation - don't flip
		if prev_right != Vector3.ZERO and right.dot(prev_right) < 0:
			right = -right
			up = -up
		prev_right = right
		
		# 4 vertices per segment (rectangle cross-section)
		vertices.append(pos + right * half_t - up * half_h)
		vertices.append(pos - right * half_t - up * half_h)
		vertices.append(pos - right * half_t + up * half_h)
		vertices.append(pos + right * half_t + up * half_h)
	
	# Generate indices for tube
	for i in range(segments):
		var base = i * 4
		var next = (i + 1) * 4
		
		# 4 faces per segment
		# Right face (0, 3, 7, 4)
		indices.append_array([base + 0, base + 3, next + 3, base + 0, next + 3, next + 0])
		# Left face (1, 5, 6, 2)
		indices.append_array([base + 1, next + 1, next + 2, base + 1, next + 2, base + 2])
		# Top face (2, 3, 7, 6)
		indices.append_array([base + 2, next + 2, next + 3, base + 2, next + 3, base + 3])
		# Bottom face (0, 4, 5, 1)
		indices.append_array([base + 0, next + 0, next + 1, base + 0, next + 1, base + 1])
	
	# Calculate normals
	normals.resize(vertices.size())
	for i in range(normals.size()):
		normals[i] = Vector3(0, 0, 0)
	
	for i in range(0, indices.size(), 3):
		var i0 = indices[i]
		var i1 = indices[i + 1]
		var i2 = indices[i + 2]
		var v0 = vertices[i0]
		var v1 = vertices[i1]
		var v2 = vertices[i2]
		var normal = (v1 - v0).cross(v2 - v0).normalized()
		normals[i0] += normal
		normals[i1] += normal
		normals[i2] += normal
	
	for i in range(normals.size()):
		if normals[i].length() > 0:
			normals[i] = normals[i].normalized()
		else:
			normals[i] = Vector3(0, 1, 0)
	
	var mesh = ArrayMesh.new()
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	
	mesh_instance.mesh = mesh
	return mesh_instance


## Create full spine mesh (stern stem → keel → bow stem) as one continuous curve
## This creates a smooth transition from stern through keel to bow
static func _create_full_spine_mesh(
	stern_top: Vector3, stern_keel: Vector3,
	bow_keel: Vector3, bow_top: Vector3,
	stern_s_p1: Vector3, stern_s_p2: Vector3,
	bow_s_p1: Vector3, bow_s_p2: Vector3,
	thickness: float, height: float
) -> MeshInstance3D:
	var mesh_instance = MeshInstance3D.new()
	var vertices = PackedVector3Array()
	var normals = PackedVector3Array()
	var indices = PackedInt32Array()
	
	var half_t = thickness * 0.5
	var half_h = height * 0.5
	
	# Segments per curve section
	var segments_per_section = 12
	
	# Collect all points along the spine in order:
	# 1. Stern stem (from stern_top down to stern_keel)
	# 2. Keel (from stern_keel to bow_keel)
	# 3. Bow stem (from bow_keel up to bow_top)
	var spine_points: Array[Vector3] = []
	
	# === STERN STEM (reverse order - top to bottom to match direction) ===
	# The Bezier for stern goes: stern_keel → stern_s_p1 → stern_s_p2 → stern_top
	# We need: stern_top → stern_keel (top to bottom)
	for i in range(segments_per_section + 1):
		var t = float(i) / float(segments_per_section)
		# Reverse: use (1-t) to go from stern_top to stern_keel
		var pos = bezier_point(stern_keel, stern_s_p1, stern_s_p2, stern_top, 1.0 - t)
		spine_points.append(pos)
	
	# === KEEL (straight section) ===
	# Skip first point (duplicate of last stern point)
	for i in range(1, segments_per_section + 1):
		var t = float(i) / float(segments_per_section)
		var pos = stern_keel.lerp(bow_keel, t)
		spine_points.append(pos)
	
	# === BOW STEM ===
	# Bezier goes: bow_keel → bow_s_p1 → bow_s_p2 → bow_top
	# Skip first point (duplicate of last keel point)
	for i in range(1, segments_per_section + 1):
		var t = float(i) / float(segments_per_section)
		var pos = bezier_point(bow_keel, bow_s_p1, bow_s_p2, bow_top, t)
		spine_points.append(pos)
	
	# Track previous right vector to ensure consistent orientation
	var prev_right = Vector3.ZERO
	
	# Generate vertices along the spine
	for i in range(spine_points.size()):
		var pos = spine_points[i]
		
		# Calculate tangent
		var tangent: Vector3
		if i == 0:
			tangent = (spine_points[1] - spine_points[0]).normalized()
		elif i == spine_points.size() - 1:
			tangent = (spine_points[i] - spine_points[i - 1]).normalized()
		else:
			tangent = (spine_points[i + 1] - spine_points[i - 1]).normalized()
		
		if tangent.length_squared() < 0.0001:
			tangent = Vector3(1, 0, 0)
		
		# Use Z-axis as primary reference for "right" (ship spine is in XY plane)
		var right = Vector3(0, 0, 1)
		var up = right.cross(tangent).normalized()
		if up.length_squared() < 0.0001:
			up = Vector3(0, 1, 0)
		right = tangent.cross(up).normalized()
		if right.length_squared() < 0.0001:
			right = Vector3(0, 0, 1)
		
		# Ensure consistent orientation - don't flip
		if prev_right != Vector3.ZERO and right.dot(prev_right) < 0:
			right = -right
			up = -up
		prev_right = right
		
		# 4 vertices per segment (rectangle cross-section)
		vertices.append(pos + right * half_t - up * half_h)
		vertices.append(pos - right * half_t - up * half_h)
		vertices.append(pos - right * half_t + up * half_h)
		vertices.append(pos + right * half_t + up * half_h)
	
	# Generate indices for tube
	var num_segments = spine_points.size() - 1
	for i in range(num_segments):
		var base = i * 4
		var next = (i + 1) * 4
		
		# 4 faces per segment
		# Right face
		indices.append_array([base + 0, base + 3, next + 3, base + 0, next + 3, next + 0])
		# Left face
		indices.append_array([base + 1, next + 1, next + 2, base + 1, next + 2, base + 2])
		# Top face
		indices.append_array([base + 2, next + 2, next + 3, base + 2, next + 3, base + 3])
		# Bottom face
		indices.append_array([base + 0, next + 0, next + 1, base + 0, next + 1, base + 1])
	
	# Add end caps
	# Start cap (at stern_top)
	var start_base = 0
	indices.append_array([start_base + 0, start_base + 1, start_base + 2, start_base + 0, start_base + 2, start_base + 3])
	
	# End cap (at bow_top)
	var end_base = (spine_points.size() - 1) * 4
	indices.append_array([end_base + 0, end_base + 2, end_base + 1, end_base + 0, end_base + 3, end_base + 2])
	
	# Calculate normals
	normals.resize(vertices.size())
	for i in range(normals.size()):
		normals[i] = Vector3(0, 0, 0)
	
	for i in range(0, indices.size(), 3):
		var i0 = indices[i]
		var i1 = indices[i + 1]
		var i2 = indices[i + 2]
		var v0 = vertices[i0]
		var v1 = vertices[i1]
		var v2 = vertices[i2]
		var normal = (v1 - v0).cross(v2 - v0).normalized()
		normals[i0] += normal
		normals[i1] += normal
		normals[i2] += normal
	
	for i in range(normals.size()):
		if normals[i].length() > 0:
			normals[i] = normals[i].normalized()
		else:
			normals[i] = Vector3(0, 1, 0)
	
	var mesh = ArrayMesh.new()
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	
	mesh_instance.mesh = mesh
	mesh_instance.name = "SpineMesh"
	return mesh_instance


## Simple curve drawing helper
static func _draw_curve(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, color: Color, thickness: float) -> MeshInstance3D:
	var curve_mesh = MeshInstance3D.new()
	var vertices = PackedVector3Array()
	var indices = PackedInt32Array()
	
	var segments = 24
	var radial = 6
	
	for i in range(segments + 1):
		var t = float(i) / float(segments)
		var pos = bezier_point(p0, p1, p2, p3, t)
		var tangent = bezier_tangent(p0, p1, p2, p3, t)
		if tangent.length() < 0.001:
			tangent = Vector3(0, 1, 0)
		tangent = tangent.normalized()
		
		var up = Vector3(0, 1, 0)
		var right = tangent.cross(up)
		if right.length() < 0.01:
			right = Vector3(1, 0, 0)
		right = right.normalized()
		var actual_up = right.cross(tangent).normalized()
		
		for j in range(radial):
			var angle = float(j) / float(radial) * TAU
			var offset = right * cos(angle) * thickness + actual_up * sin(angle) * thickness
			vertices.append(pos + offset)
	
	for i in range(segments):
		for j in range(radial):
			var v0 = i * radial + j
			var v1 = i * radial + ((j + 1) % radial)
			var v2 = (i + 1) * radial + j
			var v3 = (i + 1) * radial + ((j + 1) % radial)
			indices.append(v0)
			indices.append(v1)
			indices.append(v2)
			indices.append(v1)
			indices.append(v3)
			indices.append(v2)
	
	curve_mesh.mesh = _create_mesh_from_arrays(vertices, indices)
	
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	curve_mesh.material_override = mat
	
	return curve_mesh


## Create a point marker
static func _create_point(pos: Vector3, color: Color, size: float = 0.08) -> MeshInstance3D:
	var point = MeshInstance3D.new()
	var mesh = SphereMesh.new()
	mesh.radius = size
	mesh.height = size * 2
	mesh.radial_segments = 8
	mesh.rings = 4
	point.mesh = mesh
	point.position = pos
	
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	point.material_override = mat
	
	return point


## Create a labeled point marker with 3D text and meter measurements
## keel_bottom_y is the reference Y position (keel underside = 0m height)
static func _create_labeled_point_with_meters(pos: Vector3, label: String, color: Color, keel_bottom_y: float, size: float = 0.1) -> Node3D:
	var container = Node3D.new()
	container.name = label
	
	# Create the sphere
	var point = MeshInstance3D.new()
	var mesh = SphereMesh.new()
	mesh.radius = size
	mesh.height = size * 2
	mesh.radial_segments = 8
	mesh.rings = 4
	point.mesh = mesh
	point.position = pos
	
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	point.material_override = mat
	container.add_child(point)
	
	# Calculate meter values relative to center (X=0) and keel bottom (Y=0)
	var x_meters = pos.x  # X=0 is mast/center
	var y_meters = pos.y - keel_bottom_y  # Height above keel bottom
	var z_meters = pos.z  # Z=0 is centerline
	
	# Format label with measurements
	var x_sign = "+" if x_meters >= 0 else ""
	var meter_text = "%s\nX:%s%.1fm Y:%.1fm" % [label, x_sign, x_meters, y_meters]
	if abs(z_meters) > 0.1:
		meter_text += " Z:%.1fm" % z_meters
	
	# Create the label
	var label3d = Label3D.new()
	label3d.text = meter_text
	label3d.position = pos + Vector3(0, size * 3.0, 0)  # Above the point
	label3d.font_size = 24
	label3d.outline_size = 3
	label3d.modulate = color
	label3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label3d.no_depth_test = true  # Always visible
	container.add_child(label3d)
	
	return container


## Create a labeled point marker with 3D text (simple, no measurements)
static func _create_labeled_point(pos: Vector3, label: String, color: Color, size: float = 0.1) -> Node3D:
	var container = Node3D.new()
	container.name = label
	
	# Create the sphere
	var point = MeshInstance3D.new()
	var mesh = SphereMesh.new()
	mesh.radius = size
	mesh.height = size * 2
	mesh.radial_segments = 8
	mesh.rings = 4
	point.mesh = mesh
	point.position = pos
	
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	point.material_override = mat
	container.add_child(point)
	
	# Create the label
	var label3d = Label3D.new()
	label3d.text = label
	label3d.position = pos + Vector3(0, size * 2.5, 0)  # Above the point
	label3d.font_size = 32
	label3d.outline_size = 4
	label3d.modulate = color
	label3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label3d.no_depth_test = true  # Always visible
	container.add_child(label3d)
	
	return container


## Create debug visualization of all Bezier curves
static func _create_debug_curves(params: Dictionary) -> Node3D:
	var debug_root = Node3D.new()
	debug_root.name = "DebugCurves"
	
	var half_l = params.length * 0.5
	var half_b = params.beam * 0.5
	var depth = params.depth
	var stem_height = params.stem_height
	var strake_count = params.strake_count
	
	# Keel curve (RED)
	var keel_p0 = Vector3(-half_l, -depth * 0.3, 0)
	var keel_p1 = Vector3(-half_l * 0.3, -depth * 0.35, 0)
	var keel_p2 = Vector3(half_l * 0.3, -depth * 0.35, 0)
	var keel_p3 = Vector3(half_l, -depth * 0.3, 0)
	var keel_curve = _draw_bezier_curve(keel_p0, keel_p1, keel_p2, keel_p3, Color.RED, 0.03)
	keel_curve.name = "Keel_Curve"
	debug_root.add_child(keel_curve)
	
	# Control points for keel (small spheres)
	debug_root.add_child(_create_control_point(keel_p0, Color.RED))
	debug_root.add_child(_create_control_point(keel_p1, Color.ORANGE))
	debug_root.add_child(_create_control_point(keel_p2, Color.ORANGE))
	debug_root.add_child(_create_control_point(keel_p3, Color.RED))
	
	# Bow stem curve (GREEN)
	var bow_x = half_l * 0.95
	var bow_p0 = Vector3(bow_x, -depth * 0.3, 0)
	var bow_p1 = Vector3(bow_x + stem_height * 0.3, depth * 0.2, 0)
	var bow_p2 = Vector3(bow_x + stem_height * 0.4, depth * 0.6, 0)
	var bow_p3 = Vector3(bow_x + stem_height * 0.2, depth + stem_height, 0)
	var bow_curve = _draw_bezier_curve(bow_p0, bow_p1, bow_p2, bow_p3, Color.GREEN, 0.025)
	bow_curve.name = "BowStem_Curve"
	debug_root.add_child(bow_curve)
	
	# Stern stem curve (BLUE)
	var stern_x = -half_l * 0.95
	var stern_p0 = Vector3(stern_x, -depth * 0.3, 0)
	var stern_p1 = Vector3(stern_x - stem_height * 0.3, depth * 0.2, 0)
	var stern_p2 = Vector3(stern_x - stem_height * 0.4, depth * 0.6, 0)
	var stern_p3 = Vector3(stern_x - stem_height * 0.2, depth + stem_height, 0)
	var stern_curve = _draw_bezier_curve(stern_p0, stern_p1, stern_p2, stern_p3, Color.BLUE, 0.025)
	stern_curve.name = "SternPost_Curve"
	debug_root.add_child(stern_curve)
	
	# Strake curves (YELLOW shades)
	for strake_idx in range(strake_count):
		var strake_t = float(strake_idx) / float(strake_count - 1)
		var strake_y = -depth * 0.3 + strake_t * depth * 0.9
		var width_factor = pow(strake_t, 0.6)
		var strake_half_width = half_b * width_factor
		var end_taper = 0.1 + (float(strake_idx) / float(strake_count)) * 0.4
		
		# Starboard strake
		var s_p0 = Vector3(-half_l * 0.95, strake_y, -strake_half_width * end_taper)
		var s_p1 = Vector3(-half_l * 0.4, strake_y, -strake_half_width)
		var s_p2 = Vector3(half_l * 0.4, strake_y, -strake_half_width)
		var s_p3 = Vector3(half_l * 0.95, strake_y, -strake_half_width * end_taper)
		
		var strake_color = Color(1.0, 0.8 - strake_t * 0.3, 0.2)
		var strake_curve = _draw_bezier_curve(s_p0, s_p1, s_p2, s_p3, strake_color, 0.015)
		strake_curve.name = "Strake_%d_S" % strake_idx
		debug_root.add_child(strake_curve)
		
		# Port strake
		var p_p0 = Vector3(-half_l * 0.95, strake_y, strake_half_width * end_taper)
		var p_p1 = Vector3(-half_l * 0.4, strake_y, strake_half_width)
		var p_p2 = Vector3(half_l * 0.4, strake_y, strake_half_width)
		var p_p3 = Vector3(half_l * 0.95, strake_y, strake_half_width * end_taper)
		
		var port_curve = _draw_bezier_curve(p_p0, p_p1, p_p2, p_p3, strake_color, 0.015)
		port_curve.name = "Strake_%d_P" % strake_idx
		debug_root.add_child(port_curve)
	
	# Rib curves (CYAN)
	var rib_count = params.rib_count
	for i in range(rib_count):
		var t = 0.15 + (float(i) / float(max(1, rib_count - 1))) * 0.7
		var x = half_l * (1.0 - 2.0 * t)
		var width_factor = pow(sin(t * PI), 0.7)
		var local_half_beam = half_b * width_factor
		
		var r_p0 = Vector3(x, depth * 0.5, -local_half_beam)
		var r_p1 = Vector3(x, -depth * 0.2, -local_half_beam * 0.3)
		var r_p2 = Vector3(x, -depth * 0.2, local_half_beam * 0.3)
		var r_p3 = Vector3(x, depth * 0.5, local_half_beam)
		
		var rib_curve = _draw_bezier_curve(r_p0, r_p1, r_p2, r_p3, Color.CYAN, 0.012)
		rib_curve.name = "Rib_%d_Curve" % i
		debug_root.add_child(rib_curve)
	
	return debug_root


## Draw a Bezier curve as a visible line (tube mesh)
static func _draw_bezier_curve(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, color: Color, thickness: float) -> MeshInstance3D:
	var curve_mesh = MeshInstance3D.new()
	
	var vertices = PackedVector3Array()
	var indices = PackedInt32Array()
	
	var segments = 20
	var radial = 4
	
	# Generate tube along curve
	for i in range(segments + 1):
		var t = float(i) / float(segments)
		var pos = bezier_point(p0, p1, p2, p3, t)
		var tangent = bezier_tangent(p0, p1, p2, p3, t)
		if tangent.length() < 0.001:
			tangent = Vector3(0, 1, 0)
		tangent = tangent.normalized()
		
		var up = Vector3(0, 1, 0)
		var right = tangent.cross(up)
		if right.length() < 0.01:
			right = Vector3(1, 0, 0)
		right = right.normalized()
		var actual_up = right.cross(tangent).normalized()
		
		for j in range(radial):
			var angle = float(j) / float(radial) * TAU
			var offset = right * cos(angle) * thickness + actual_up * sin(angle) * thickness
			vertices.append(pos + offset)
	
	# Generate indices
	for i in range(segments):
		for j in range(radial):
			var v0 = i * radial + j
			var v1 = i * radial + ((j + 1) % radial)
			var v2 = (i + 1) * radial + j
			var v3 = (i + 1) * radial + ((j + 1) % radial)
			
			indices.append(v0)
			indices.append(v1)
			indices.append(v2)
			indices.append(v1)
			indices.append(v3)
			indices.append(v2)
	
	var mesh = _create_mesh_from_arrays(vertices, indices)
	curve_mesh.mesh = mesh
	
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	curve_mesh.material_override = mat
	
	return curve_mesh


## Create a small sphere to mark control points
static func _create_control_point(pos: Vector3, color: Color) -> MeshInstance3D:
	var sphere = MeshInstance3D.new()
	var mesh = SphereMesh.new()
	mesh.radius = 0.08
	mesh.height = 0.16
	mesh.radial_segments = 8
	mesh.rings = 4
	sphere.mesh = mesh
	sphere.position = pos
	
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sphere.material_override = mat
	
	return sphere


## Evaluate cubic Bezier curve at parameter t
static func bezier_point(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var u = 1.0 - t
	var tt = t * t
	var uu = u * u
	var uuu = uu * u
	var ttt = tt * t
	
	return uuu * p0 + 3.0 * uu * t * p1 + 3.0 * u * tt * p2 + ttt * p3


## Evaluate Bezier tangent at parameter t
static func bezier_tangent(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var u = 1.0 - t
	return 3.0 * u * u * (p1 - p0) + 6.0 * u * t * (p2 - p1) + 3.0 * t * t * (p3 - p2)


## Create the keel (kjøl) - the main spine of the ship
static func _create_keel(params: Dictionary) -> MeshInstance3D:
	var keel = MeshInstance3D.new()
	keel.name = "Keel"
	
	var half_l = params.length * 0.5
	var thickness = params.keel_thickness
	var depth = params.depth
	
	# Keel Bezier control points (slightly curved, deeper in middle)
	var p0 = Vector3(-half_l, -depth * 0.3, 0)           # Stern
	var p1 = Vector3(-half_l * 0.3, -depth * 0.35, 0)    # Control 1
	var p2 = Vector3(half_l * 0.3, -depth * 0.35, 0)     # Control 2
	var p3 = Vector3(half_l, -depth * 0.3, 0)            # Bow
	
	var vertices = PackedVector3Array()
	var indices = PackedInt32Array()
	
	var segments = 16
	var radial = 4  # Square-ish cross section
	
	# Generate tube along Bezier
	for i in range(segments + 1):
		var t = float(i) / float(segments)
		var pos = bezier_point(p0, p1, p2, p3, t)
		var tangent = bezier_tangent(p0, p1, p2, p3, t).normalized()
		
		# Create perpendicular vectors for cross-section
		var up = Vector3(0, 1, 0)
		var right = tangent.cross(up).normalized()
		var actual_up = right.cross(tangent).normalized()
		
		# Square-ish cross section
		for j in range(radial):
			var angle = float(j) / float(radial) * TAU
			var offset = right * cos(angle) * thickness + actual_up * sin(angle) * thickness
			vertices.append(pos + offset)
	
	# Generate indices
	for i in range(segments):
		for j in range(radial):
			var v0 = i * radial + j
			var v1 = i * radial + ((j + 1) % radial)
			var v2 = (i + 1) * radial + j
			var v3 = (i + 1) * radial + ((j + 1) % radial)
			
			indices.append(v0)
			indices.append(v1)
			indices.append(v2)
			indices.append(v1)
			indices.append(v3)
			indices.append(v2)
	
	var mesh = _create_mesh_from_arrays(vertices, indices)
	keel.mesh = mesh
	keel.material_override = _wood_material(Color(0.35, 0.25, 0.15))
	
	return keel


## Create straked hull (bordganger) - overlapping planks
static func _create_straked_hull(params: Dictionary) -> Node3D:
	var hull = Node3D.new()
	hull.name = "Hull"
	
	var half_l = params.length * 0.5
	var half_b = params.beam * 0.5
	var depth = params.depth
	var strake_count = params.strake_count
	var plank_thickness = params.plank_thickness
	
	# Create each strake (plank row)
	for strake_idx in range(strake_count):
		var strake_t = float(strake_idx) / float(strake_count - 1)  # 0 = bottom, 1 = top
		
		# Height of this strake
		var strake_y = -depth * 0.3 + strake_t * depth * 0.9
		
		# Width varies with height (V-hull shape)
		var width_factor = pow(strake_t, 0.6)  # Narrower at bottom
		var strake_half_width = half_b * width_factor
		
		# Slight overlap (clinker style)
		var overlap_offset = strake_idx * plank_thickness * 0.3
		
		# Create strake for both sides
		var starboard = _create_single_strake(params, strake_idx, strake_y, strake_half_width, overlap_offset, false)
		starboard.name = "Strake_S_%d" % strake_idx
		hull.add_child(starboard)
		
		var port = _create_single_strake(params, strake_idx, strake_y, strake_half_width, overlap_offset, true)
		port.name = "Strake_P_%d" % strake_idx
		hull.add_child(port)
	
	return hull


## Create a single strake (plank) using Bezier curve
static func _create_single_strake(params: Dictionary, strake_idx: int, y: float, half_width: float, overlap: float, is_port: bool) -> MeshInstance3D:
	var strake = MeshInstance3D.new()
	
	var half_l = params.length * 0.5
	var plank_thickness = params.plank_thickness
	var strake_count = params.strake_count
	
	# Strake Bezier - curves inward at bow and stern
	var z_sign = 1.0 if is_port else -1.0
	var z = z_sign * half_width
	
	# Taper at ends
	var end_taper = 0.1 + (float(strake_idx) / float(strake_count)) * 0.4
	
	var p0 = Vector3(-half_l * 0.95, y, z * end_taper)      # Stern
	var p1 = Vector3(-half_l * 0.4, y, z)                    # Control 1
	var p2 = Vector3(half_l * 0.4, y, z)                     # Control 2
	var p3 = Vector3(half_l * 0.95, y, z * end_taper)        # Bow
	
	var vertices = PackedVector3Array()
	var indices = PackedInt32Array()
	
	var length_segments = 20
	var height_segments = 2
	
	var plank_height = params.depth / float(params.strake_count) * 1.1
	
	# Generate plank surface
	for i in range(length_segments + 1):
		var t = float(i) / float(length_segments)
		var base_pos = bezier_point(p0, p1, p2, p3, t)
		
		for j in range(height_segments + 1):
			var h = float(j) / float(height_segments)
			var y_offset = (h - 0.5) * plank_height
			
			# Slight outward bulge in middle (plank shape)
			var bulge = sin(h * PI) * plank_thickness * 0.5
			var z_offset = z_sign * (overlap + bulge)
			
			vertices.append(base_pos + Vector3(0, y_offset, z_offset))
	
	# Generate indices
	for i in range(length_segments):
		for j in range(height_segments):
			var v0 = i * (height_segments + 1) + j
			var v1 = v0 + 1
			var v2 = v0 + (height_segments + 1)
			var v3 = v2 + 1
			
			if is_port:
				indices.append(v0)
				indices.append(v2)
				indices.append(v1)
				indices.append(v1)
				indices.append(v2)
				indices.append(v3)
			else:
				indices.append(v0)
				indices.append(v1)
				indices.append(v2)
				indices.append(v1)
				indices.append(v3)
				indices.append(v2)
	
	var mesh = _create_mesh_from_arrays(vertices, indices)
	strake.mesh = mesh
	
	# Alternate wood colors for visual variety
	var color_variation = 0.05 * sin(strake_idx * 1.5)
	strake.material_override = _wood_material(Color(0.5 + color_variation, 0.38 + color_variation, 0.25))
	
	return strake


## Create curved stem (stavn) at bow or stern
static func _create_stem(params: Dictionary, is_bow: bool) -> MeshInstance3D:
	var stem = MeshInstance3D.new()
	stem.name = "BowStem" if is_bow else "SternPost"
	
	var half_l = params.length * 0.5
	var depth = params.depth
	var stem_height = params.stem_height
	var thickness = params.keel_thickness * 0.8
	
	# Stem curves up from hull end
	var x_start = half_l * 0.95 if is_bow else -half_l * 0.95
	var x_dir = 1.0 if is_bow else -1.0
	
	# Bezier control points for elegant curve
	var p0 = Vector3(x_start, -depth * 0.3, 0)
	var p1 = Vector3(x_start + x_dir * stem_height * 0.3, depth * 0.2, 0)
	var p2 = Vector3(x_start + x_dir * stem_height * 0.4, depth * 0.6, 0)
	var p3 = Vector3(x_start + x_dir * stem_height * 0.2, depth + stem_height, 0)
	
	var vertices = PackedVector3Array()
	var indices = PackedInt32Array()
	
	var segments = 12
	var radial = 6
	
	for i in range(segments + 1):
		var t = float(i) / float(segments)
		var pos = bezier_point(p0, p1, p2, p3, t)
		var tangent = bezier_tangent(p0, p1, p2, p3, t).normalized()
		
		# Taper towards top
		var local_thickness = thickness * (1.0 - t * 0.5)
		
		var up = Vector3(0, 1, 0)
		var right = tangent.cross(up)
		if right.length() < 0.01:
			right = Vector3(0, 0, 1)
		right = right.normalized()
		var actual_up = right.cross(tangent).normalized()
		
		for j in range(radial):
			var angle = float(j) / float(radial) * TAU
			var offset = right * cos(angle) * local_thickness + actual_up * sin(angle) * local_thickness
			vertices.append(pos + offset)
	
	# Generate indices
	for i in range(segments):
		for j in range(radial):
			var v0 = i * radial + j
			var v1 = i * radial + ((j + 1) % radial)
			var v2 = (i + 1) * radial + j
			var v3 = (i + 1) * radial + ((j + 1) % radial)
			
			indices.append(v0)
			indices.append(v1)
			indices.append(v2)
			indices.append(v1)
			indices.append(v3)
			indices.append(v2)
	
	var mesh = _create_mesh_from_arrays(vertices, indices)
	stem.mesh = mesh
	stem.material_override = _wood_material(Color(0.4, 0.28, 0.18))
	
	return stem


## Create internal ribs (spant)
static func _create_ribs(params: Dictionary) -> Node3D:
	var ribs = Node3D.new()
	ribs.name = "Ribs"
	
	var half_l = params.length * 0.5
	var half_b = params.beam * 0.5
	var depth = params.depth
	var rib_count = params.rib_count
	var thickness = 0.04
	
	for i in range(rib_count):
		# Position along ship (avoid very ends)
		var t = 0.15 + (float(i) / float(max(1, rib_count - 1))) * 0.7
		var x = half_l * (1.0 - 2.0 * t)
		
		# Width at this position
		var width_factor = pow(sin(t * PI), 0.7)
		var local_half_beam = half_b * width_factor
		
		var rib = _create_single_rib(x, local_half_beam, depth, thickness)
		rib.name = "Rib_%d" % i
		ribs.add_child(rib)
	
	return ribs


## Create a single U-shaped rib
static func _create_single_rib(x: float, half_width: float, depth: float, thickness: float) -> MeshInstance3D:
	var rib = MeshInstance3D.new()
	
	# Rib follows U-shape from one gunwale down to keel and up to other gunwale
	var p0 = Vector3(x, depth * 0.5, -half_width)      # Starboard gunwale
	var p1 = Vector3(x, -depth * 0.2, -half_width * 0.3)  # Control down
	var p2 = Vector3(x, -depth * 0.2, half_width * 0.3)   # Control up
	var p3 = Vector3(x, depth * 0.5, half_width)       # Port gunwale
	
	var vertices = PackedVector3Array()
	var indices = PackedInt32Array()
	
	var segments = 10
	var radial = 4
	
	for i in range(segments + 1):
		var t = float(i) / float(segments)
		var pos = bezier_point(p0, p1, p2, p3, t)
		var tangent = bezier_tangent(p0, p1, p2, p3, t).normalized()
		
		var forward = Vector3(1, 0, 0)
		var up = tangent.cross(forward).normalized()
		
		for j in range(radial):
			var angle = float(j) / float(radial) * TAU
			var offset = forward * cos(angle) * thickness + up * sin(angle) * thickness
			vertices.append(pos + offset)
	
	for i in range(segments):
		for j in range(radial):
			var v0 = i * radial + j
			var v1 = i * radial + ((j + 1) % radial)
			var v2 = (i + 1) * radial + j
			var v3 = (i + 1) * radial + ((j + 1) % radial)
			
			indices.append(v0)
			indices.append(v1)
			indices.append(v2)
			indices.append(v1)
			indices.append(v3)
			indices.append(v2)
	
	var mesh = _create_mesh_from_arrays(vertices, indices)
	rib.mesh = mesh
	rib.material_override = _wood_material(Color(0.45, 0.35, 0.22))
	
	return rib


## Create oars
static func _create_oars(params: Dictionary) -> Node3D:
	var oars = Node3D.new()
	oars.name = "Oars"
	
	var half_l = params.length * 0.5
	var half_b = params.beam * 0.5
	var depth = params.depth
	# Rowers = crew - 2 (captain + helmsman don't row)
	# Each oar position has 2 rowers (one starboard, one port)
	var rowers = max(2, params.rib_count - 2)
	var oar_pairs = max(1, rowers / 2)  # Half on each side
	var oar_length = params.beam * 1.5
	
	var oar_mat = _wood_material(Color(0.55, 0.45, 0.30))
	
	# Place oars evenly from center (mast), within GS/GE bounds
	# GS/GE are at ~65% of keel half-length from center
	var keel_length = params.length * 0.7
	var gs_ge_limit = keel_length * 0.5 * 0.65  # Same as flat_start_x/flat_end_x
	
	for i in range(oar_pairs):
		# Distribute evenly from center outward (symmetric around mast)
		var t = float(i + 1) / float(oar_pairs + 1)  # Evenly spaced, avoiding edges
		var x = lerp(-gs_ge_limit, gs_ge_limit, t)
		var gunwale_y = depth * 0.5
		
		# Starboard oar
		var s_oar = _create_single_oar(oar_length, oar_mat)
		s_oar.position = Vector3(x, gunwale_y, -half_b)
		s_oar.rotation.y = deg_to_rad(180)
		s_oar.rotation.x = deg_to_rad(20)
		oars.add_child(s_oar)
		
		# Port oar
		var p_oar = _create_single_oar(oar_length, oar_mat)
		p_oar.position = Vector3(x, gunwale_y, half_b)
		p_oar.rotation.x = deg_to_rad(20)
		oars.add_child(p_oar)
	
	return oars


static func _create_single_oar(length: float, mat: StandardMaterial3D) -> MeshInstance3D:
	var oar = MeshInstance3D.new()
	oar.name = "Oar"
	
	var cylinder = CylinderMesh.new()
	cylinder.height = length
	cylinder.top_radius = 0.02
	cylinder.bottom_radius = 0.03
	cylinder.radial_segments = 6
	oar.mesh = cylinder
	oar.rotation.x = deg_to_rad(90)
	oar.position.z = length * 0.4
	oar.material_override = mat
	
	return oar


## Create shields
static func _create_shields(params: Dictionary) -> Node3D:
	var shields = Node3D.new()
	shields.name = "Shields"
	
	var half_l = params.length * 0.5
	var half_b = params.beam * 0.5
	var depth = params.depth
	# Shield count matches oar positions (one shield per rower)
	var rowers = max(2, params.rib_count - 2)
	var count = max(1, rowers / 2)  # Shield positions (half on each side)
	var radius = 0.2 + params.rib_count * 0.008
	
	var colors = [Color(0.7, 0.15, 0.1), Color(0.8, 0.75, 0.2)]
	var color1 = colors[params.rib_count % 2]
	var color2 = colors[(params.rib_count + 1) % 2]
	
	# Place shields evenly from center (mast), within GS/GE bounds
	var keel_length = params.length * 0.7
	var gs_ge_limit = keel_length * 0.5 * 0.65
	
	for i in range(count):
		# Distribute evenly from center outward (symmetric around mast)
		var t = float(i + 1) / float(count + 1)
		var x = lerp(-gs_ge_limit, gs_ge_limit, t)
		var y = depth * 0.55
		
		var color = color1 if (i % 2 == 0) else color2
		
		# Starboard
		var s_shield = _create_shield_mesh(radius, color)
		s_shield.position = Vector3(x, y, -half_b - 0.05)
		s_shield.rotation.y = deg_to_rad(90)
		shields.add_child(s_shield)
		
		# Port
		var p_shield = _create_shield_mesh(radius, color)
		p_shield.position = Vector3(x, y, half_b + 0.05)
		p_shield.rotation.y = deg_to_rad(-90)
		shields.add_child(p_shield)
	
	return shields


static func _create_shield_mesh(radius: float, color: Color) -> MeshInstance3D:
	var shield = MeshInstance3D.new()
	var disc = CylinderMesh.new()
	disc.height = 0.02
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.radial_segments = 12
	shield.mesh = disc
	shield.rotation.x = deg_to_rad(90)
	
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.6
	shield.material_override = mat
	
	return shield


## Create mast
static func _create_mast(params: Dictionary) -> Node3D:
	var mast_root = Node3D.new()
	mast_root.name = "Mast"
	
	var depth = params.depth
	var mast_height = params.length * 0.4
	var mast_radius = 0.05 + params.rib_count * 0.002
	
	var pole = MeshInstance3D.new()
	var cylinder = CylinderMesh.new()
	cylinder.height = mast_height
	cylinder.top_radius = mast_radius * 0.6
	cylinder.bottom_radius = mast_radius
	pole.mesh = cylinder
	pole.position.y = depth * 0.3 + mast_height * 0.5
	pole.material_override = _wood_material(Color(0.45, 0.32, 0.18))
	mast_root.add_child(pole)
	
	# Yard (crossbeam)
	var yard = MeshInstance3D.new()
	var yard_mesh = CylinderMesh.new()
	yard_mesh.height = params.beam * 1.2
	yard_mesh.top_radius = mast_radius * 0.4
	yard_mesh.bottom_radius = mast_radius * 0.4
	yard.mesh = yard_mesh
	yard.position.y = depth * 0.3 + mast_height * 0.8
	yard.rotation.x = deg_to_rad(90)
	yard.material_override = _wood_material(Color(0.45, 0.32, 0.18))
	mast_root.add_child(yard)
	
	return mast_root


## Create crew reference figures (vikings for scale)
static func _create_crew_figures(params: Dictionary) -> Node3D:
	var crew = Node3D.new()
	crew.name = "Crew"
	
	var length = params.length
	var beam = params.beam
	var depth = params.depth
	var rib_count = params.rib_count
	
	# Figure dimensions (average Viking male ~1.70-1.75m)
	var figure_height = 1.72
	var figure_width = 0.4
	var head_radius = 0.12
	
	# Number of crew = number of ribs (spant)
	var crew_count: int = rib_count
	
	# Deck height (where crew stands) - at 2nd strake level
	# Match the deck mesh calculation
	var keel_y = -beam * 0.3
	var strake_count = params.get("strake_count", 8)
	var strake_height_ratio = 2.0 / float(strake_count)  # 2nd strake
	var gunwale_y_approx = depth * 0.5
	var deck_y = keel_y + (gunwale_y_approx - keel_y) * strake_height_ratio
	
	# Place crew evenly from center (mast), within GS/GE bounds
	# GS/GE are at ~65% of keel half-length, crew 20% closer to mast
	var keel_length = length * 0.7
	var gs_ge_limit = keel_length * 0.5 * 0.65
	var crew_limit = gs_ge_limit * 1.0  # Same as GS/GE (was 0.8, now spread 20% more)
	
	for i in range(crew_count):
		# Alternate between port and starboard
		var side = 1.0 if (i % 2 == 0) else -1.0
		var row = int(i / 2)
		var rows_per_side = int((crew_count + 1) / 2)
		
		# Distribute evenly from center outward
		var t = float(row + 1) / float(rows_per_side + 1)
		var x = lerp(-crew_limit, crew_limit, t)
		
		# Position across beam (closer to sides where rowers sit)
		var z = side * beam * 0.25
		
		# Create figure
		var figure = _create_single_figure(figure_height, figure_width, head_radius)
		figure.position = Vector3(x, deck_y, z)
		
		# Slight random rotation for natural look
		figure.rotation.y = randf_range(-0.2, 0.2)
		
		crew.add_child(figure)
	
	return crew


## Create a single human figure (capsule body + sphere head)
static func _create_single_figure(height: float, width: float, head_radius: float) -> Node3D:
	var figure = Node3D.new()
	figure.name = "Viking"
	
	# Body (capsule-like: cylinder with spheres at ends)
	var body_height = height - head_radius * 2 - 0.1  # Leave room for head and neck
	
	# Torso (cylinder)
	var torso = MeshInstance3D.new()
	var torso_mesh = CapsuleMesh.new()
	torso_mesh.height = body_height * 0.9
	torso_mesh.radius = width * 0.4
	torso.mesh = torso_mesh
	torso.position.y = body_height * 0.45
	
	# Clothing color (muted earth tones)
	var clothing_colors = [
		Color(0.35, 0.28, 0.22),  # Brown tunic
		Color(0.25, 0.30, 0.35),  # Gray-blue
		Color(0.40, 0.35, 0.25),  # Tan/beige
		Color(0.30, 0.25, 0.20),  # Dark brown
	]
	var body_mat = StandardMaterial3D.new()
	body_mat.albedo_color = clothing_colors[randi() % clothing_colors.size()]
	body_mat.roughness = 0.9
	torso.material_override = body_mat
	figure.add_child(torso)
	
	# Head (sphere)
	var head = MeshInstance3D.new()
	var head_mesh = SphereMesh.new()
	head_mesh.radius = head_radius
	head_mesh.height = head_radius * 2
	head.mesh = head_mesh
	head.position.y = body_height + head_radius
	
	# Skin tone
	var skin_mat = StandardMaterial3D.new()
	skin_mat.albedo_color = Color(0.85, 0.70, 0.55)  # Light skin tone
	skin_mat.roughness = 0.8
	head.material_override = skin_mat
	figure.add_child(head)
	
	# Optional: Hair (slightly larger dark sphere behind head)
	var hair = MeshInstance3D.new()
	var hair_mesh = SphereMesh.new()
	hair_mesh.radius = head_radius * 1.1
	hair_mesh.height = head_radius * 2
	hair.mesh = hair_mesh
	hair.position.y = body_height + head_radius
	hair.position.z = -head_radius * 0.2
	
	var hair_colors = [
		Color(0.15, 0.10, 0.05),  # Dark brown
		Color(0.35, 0.25, 0.15),  # Light brown
		Color(0.55, 0.40, 0.25),  # Blonde
		Color(0.65, 0.35, 0.15),  # Red/ginger
	]
	var hair_mat = StandardMaterial3D.new()
	hair_mat.albedo_color = hair_colors[randi() % hair_colors.size()]
	hair_mat.roughness = 0.95
	hair.material_override = hair_mat
	figure.add_child(hair)
	
	return figure


## Helper: Create mesh from vertex and index arrays
static func _create_mesh_from_arrays(vertices: PackedVector3Array, indices: PackedInt32Array) -> ArrayMesh:
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	
	var mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Helper: Create wood material
static func _wood_material(color: Color) -> StandardMaterial3D:
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.75
	mat.metallic = 0.0
	return mat
