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
##
## Architecture:
## 1. ShipDesignParams - User-adjustable design parameters
## 2. ShipCurveData - Calculated curve points from params (single source of truth)
## 3. Design curves, mesh generation, and accessories all use ShipCurveData


## ============================================
## SHIP DESIGN PARAMETERS - Adjustable values
## ============================================
## Historical reference data:
## - Oseberg (karv): 21.5m x 5.0m, bredde/lengde = 0.233
## - Gokstad (karv): 23.8m x 5.2m, bredde/lengde = 0.218
## - Skuldelev 2 (langskip): 29.4m x 3.8m, bredde/lengde = 0.129
##
## Generator target: Gjennomsnittlig vikingskip
## - Karver er brede (~22%), langskip er smale (~13%)
## - Gjennomsnitt: ~18% bredde/lengde ratio
## - Spant (ribs) ≠ årepar (oar pairs)
class ShipDesignParams:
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
	var stem_curve_outward: float = 0.15  # How much stems bow outward
	var stem_height_min: float = 2.0      # Min stem height (small ships) - raised from 1.0
	var stem_height_max: float = 6.0      # Max stem height (large ships) - raised from 5.0
	# Reference: Skuldelev 2 has 5.2m stem height, crew ~1.7m = stem is ~3x crew height
	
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
static func calculate_ship_dimensions(rib_count: int) -> Dictionary:
	# Historical data points:
	# Oseberg (karv): 21.5m x 5.0m, 15 årepar (1.43m/årepar)
	# Gokstad (karv): 23.8m x 5.2m, 16 årepar (1.49m/årepar)
	# Skuldelev 2 (langskip): 29.4m x 3.8m, 30 årepar (0.98m/årepar)
	# Roskilde 6 (skeide): 36m x 3.5m, 39 årepar (0.92m/årepar)
	#
	# Generator target: Average Viking ship
	# - Small boats: wider ratio (~25%) for stability
	# - Medium/large ships: ~18% (between karv and langskip)
	
	var length: float
	var beam: float
	
	if rib_count <= 5:
		# Småbåter (færing, pram)
		# 2 spant: ~4m, 5 spant: ~8m
		length = 2.5 + rib_count * 1.1
		# Wider ratio for small boats (stability)
		beam = length * 0.25
	else:
		# Medium to large ships
		# Linear scaling: roughly 1.4m per spant
		# 6 spant: ~10m, 15 spant: ~23m, 30 spant: ~44m
		length = 2.0 + rib_count * 1.4
		# Average beam ratio ~18% (between karv 22% and langskip 13%)
		beam = length * 0.18
	
	# Clamp to reasonable values
	length = clamp(length, 3.0, 50.0)
	beam = clamp(beam, 1.0, 5.5)  # Max ~5.5m (Gokstad was 5.2m)
	
	# ============================================
	# OAR PAIRS - calculated from ship length
	# Historical: Oseberg 21.5m/15åp=1.43, Gokstad 23.8m/16åp=1.49
	# Using ~1.5m per oar pair for karv-type ships
	# ============================================
	var oar_pairs: int
	if length < 10:
		# Small boats: 2-4 oar pairs, ~2.5m spacing
		oar_pairs = max(2, int(length / 2.5))
	elif length < 25:
		# Medium ships (karv-type): ~1.5m per oar pair (matches Oseberg/Gokstad)
		oar_pairs = int(length / 1.5)
	else:
		# Large ships (langskip/skeide): ~1.2m per oar pair
		oar_pairs = int(length / 1.2)
	
	oar_pairs = clamp(oar_pairs, 2, 40)
	
	# ============================================
	# CREW - Linear scaling from smallest to largest
	# 2 spant = 2 crew (minimum: 1 årepar, styrmann+jarl stand together)
	# 30 spant = 100 crew
	# Linear interpolation between these points
	# ============================================
	# Total crew = 2 + (rib_count - 2) * (100 - 2) / (30 - 2)
	#            = 2 + (rib_count - 2) * 3.5
	var total_crew: int = int(2 + (rib_count - 2) * 3.5)
	total_crew = clamp(total_crew, 2, 150)
	
	# Officers: Styrmann + Jarl (always 2)
	var officers = 2
	
	# Rowers: 1 per oar (2 sides = oar_pairs * 2)
	var rowers = oar_pairs * 2
	
	# Deck crew: remaining crew after rowers and officers
	var deck_crew = max(0, total_crew - rowers - officers)
	
	return {
		"length": length,
		"beam": beam,
		"rib_count": rib_count,
		"oar_pairs": oar_pairs,
		"rowers": rowers,
		"deck_crew": deck_crew,
		"total_crew": total_crew
	}


## ============================================
## SHIP CURVE DATA - Calculated from design params
## This is the SINGLE SOURCE OF TRUTH for all geometry
## ============================================
class ShipCurveData:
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
static func calculate_curve_data(design: ShipDesignParams) -> ShipCurveData:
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
	
	# Rib distribution range
	data.rib_start_x = data.stern_keel.x + (data.stern_s_p1.x - data.stern_keel.x) * design.rib_spread
	data.rib_end_x = data.bow_keel.x + (data.bow_s_p1.x - data.bow_keel.x) * design.rib_spread
	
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


## ============================================
## SPANT DATA - A single rib (spant) with breakpoints for each strake
## ============================================
class SpantData:
	var x_position: float = 0.0              # X position along ship
	var strake_points_s: Array = []          # Starboard breakpoints (keel to gunwale)
	var strake_points_p: Array = []          # Port breakpoints (keel to gunwale)
	var keel_point: Vector3 = Vector3.ZERO   # Bottom center point on keel


## ============================================
## HULL FRAME DATA - All spant + stem endpoints
## This defines the skeleton on which planking is stretched
## ============================================
class HullFrameData:
	var spant_list: Array = []               # All ribs from stern to bow
	var stern_strake_points: Array = []      # Stern stem breakpoints (same count as strakes)
	var bow_strake_points: Array = []        # Bow stem breakpoints


## Generate complete hull frame with all spant breakpoints
## Each spant has strake_count+1 breakpoints (from keel to gunwale)
static func generate_hull_frame(design: ShipDesignParams, cd: ShipCurveData) -> HullFrameData:
	var frame = HullFrameData.new()
	frame.spant_list = []
	frame.stern_strake_points = []
	frame.bow_strake_points = []
	
	var rib_count = design.rib_count
	var strake_count = design.strake_count
	
	# Generate stern stem breakpoints
	for s in range(strake_count + 1):
		var t = float(s) / float(strake_count)
		var point = bezier_point(cd.stern_s_p0, cd.stern_s_p1, cd.stern_s_p2, cd.stern_s_p3, t)
		frame.stern_strake_points.append(point)
	
	# Generate each spant with breakpoints
	for i in range(rib_count):
		var spant = SpantData.new()
		
		# Position along ship
		var rib_t = float(i) / float(max(1, rib_count - 1))
		spant.x_position = lerp(cd.rib_start_x, cd.rib_end_x, rib_t)
		var x = spant.x_position
		
		# Get hull shape at this position
		var spine_y = get_spine_y(x, cd)
		var gunwale = get_gunwale_at_x(x, cd)
		var top_y = gunwale.y
		var top_z = gunwale.z
		
		spant.keel_point = Vector3(x, spine_y, 0)
		spant.strake_points_s = []
		spant.strake_points_p = []
		
		# Generate breakpoints from keel to gunwale for each strake
		# Using same Bezier curve as hull mesh generation
		var rib_bottom = Vector3(x, spine_y, 0)
		var rib_top_s = Vector3(x, top_y, -top_z)
		var rib_top_p = Vector3(x, top_y, top_z)
		var rib_height = top_y - spine_y
		
		# Bezier control points for rib curve (same as hull mesh)
		var rib_p1_s = rib_bottom + Vector3(0, rib_height * 0.5, -top_z * 0.5)
		var rib_p2_s = rib_top_s + Vector3(0, -rib_height * 0.3, 0)
		var rib_p1_p = rib_bottom + Vector3(0, rib_height * 0.5, top_z * 0.5)
		var rib_p2_p = rib_top_p + Vector3(0, -rib_height * 0.3, 0)
		
		for s in range(strake_count + 1):
			var strake_t = float(s) / float(strake_count)
			var point_s = bezier_point(rib_bottom, rib_p1_s, rib_p2_s, rib_top_s, strake_t)
			var point_p = bezier_point(rib_bottom, rib_p1_p, rib_p2_p, rib_top_p, strake_t)
			spant.strake_points_s.append(point_s)
			spant.strake_points_p.append(point_p)
		
		frame.spant_list.append(spant)
	
	# Generate bow stem breakpoints
	for s in range(strake_count + 1):
		var t = float(s) / float(strake_count)
		var point = bezier_point(cd.bow_s_p0, cd.bow_s_p1, cd.bow_s_p2, cd.bow_s_p3, t)
		frame.bow_strake_points.append(point)
	
	return frame


## Generate hull planking mesh by stretching strakes across spant breakpoints
static func generate_planking_from_frame(frame: HullFrameData, design: ShipDesignParams) -> MeshInstance3D:
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "Planking"
	
	var vertices = PackedVector3Array()
	var normals = PackedVector3Array()
	var uvs = PackedVector2Array()
	var indices = PackedInt32Array()
	
	var strake_count = design.strake_count
	var spant_count = frame.spant_list.size()
	
	# Planking thickness offset (planks sit outside the spant)
	# Must be larger than spant thickness (beam * 0.025) to fully cover ribs
	var plank_offset = design.beam * 0.03 + 0.02  # Slightly more than rib thickness
	
	# Total columns: stern + all spant + bow
	var total_cols = spant_count + 2
	
	# Build vertex grid: [strake_row][column] for each side
	# Column 0 = stern, columns 1..spant_count = spant, column spant_count+1 = bow
	
	# Starboard side vertices
	for row in range(strake_count + 1):
		# Stern point
		var stern_pt = frame.stern_strake_points[row]
		vertices.append(stern_pt)
		uvs.append(Vector2(float(row) / float(strake_count), 0.0))
		
		# Spant points with plank offset
		for col in range(spant_count):
			var spant = frame.spant_list[col]
			var pt = spant.strake_points_s[row]
			# Offset outward (negative Z for starboard)
			var offset_pt = pt + Vector3(0, 0, -plank_offset)
			vertices.append(offset_pt)
			uvs.append(Vector2(float(row) / float(strake_count), float(col + 1) / float(total_cols - 1)))
		
		# Bow point
		var bow_pt = frame.bow_strake_points[row]
		vertices.append(bow_pt)
		uvs.append(Vector2(float(row) / float(strake_count), 1.0))
	
	var starboard_vertex_count = vertices.size()
	
	# Port side vertices
	for row in range(strake_count + 1):
		# Stern point (same as starboard at centerline)
		var stern_pt = frame.stern_strake_points[row]
		vertices.append(stern_pt)
		uvs.append(Vector2(float(row) / float(strake_count), 0.0))
		
		# Spant points with plank offset
		for col in range(spant_count):
			var spant = frame.spant_list[col]
			var pt = spant.strake_points_p[row]
			# Offset outward (positive Z for port)
			var offset_pt = pt + Vector3(0, 0, plank_offset)
			vertices.append(offset_pt)
			uvs.append(Vector2(float(row) / float(strake_count), float(col + 1) / float(total_cols - 1)))
		
		# Bow point (same as starboard at centerline)
		var bow_pt = frame.bow_strake_points[row]
		vertices.append(bow_pt)
		uvs.append(Vector2(float(row) / float(strake_count), 1.0))
	
	# Generate triangles for starboard side
	# Starboard is negative Z, normals should point outward (negative Z)
	# CCW winding when viewed from -Z (outside): v0 -> v2 -> v1
	for row in range(strake_count):
		for col in range(total_cols - 1):
			var v0 = row * total_cols + col
			var v1 = row * total_cols + col + 1
			var v2 = (row + 1) * total_cols + col
			var v3 = (row + 1) * total_cols + col + 1
			# CCW from -Z: v0 -> v2 -> v1 gives normal pointing to -Z (outward)
			indices.append(v0)
			indices.append(v2)
			indices.append(v1)
			indices.append(v1)
			indices.append(v2)
			indices.append(v3)
	
	# Generate triangles for port side
	# Port is positive Z, normals should point outward (positive Z)
	# CCW winding when viewed from +Z (outside): v0 -> v1 -> v2
	for row in range(strake_count):
		for col in range(total_cols - 1):
			var v0 = starboard_vertex_count + row * total_cols + col
			var v1 = starboard_vertex_count + row * total_cols + col + 1
			var v2 = starboard_vertex_count + (row + 1) * total_cols + col
			var v3 = starboard_vertex_count + (row + 1) * total_cols + col + 1
			# CCW from +Z: v0 -> v1 -> v2 gives normal pointing to +Z (outward)
			indices.append(v0)
			indices.append(v1)
			indices.append(v2)
			indices.append(v1)
			indices.append(v3)
			indices.append(v2)
	
	# Set normals explicitly based on vertex position (side of ship)
	# Starboard vertices (first half) should point to -Z
	# Port vertices (second half) should point to +Z
	normals.resize(vertices.size())
	
	for i in range(vertices.size()):
		var vert = vertices[i]
		if i < starboard_vertex_count:
			# Starboard side - normal points outward (negative Z)
			# But also consider the hull curve - normal should be perpendicular to surface
			# For simplicity, use the vertex Z position to estimate outward direction
			if abs(vert.z) < 0.01:
				# At centerline (stem), use backward/forward based on X
				normals[i] = Vector3(-1 if vert.x < 0 else 1, 0, 0).normalized()
			else:
				normals[i] = Vector3(0, 0.3, -1).normalized()  # Slightly up and outward
		else:
			# Port side - normal points outward (positive Z)
			if abs(vert.z) < 0.01:
				# At centerline (stem), use backward/forward based on X
				normals[i] = Vector3(-1 if vert.x < 0 else 1, 0, 0).normalized()
			else:
				normals[i] = Vector3(0, 0.3, 1).normalized()  # Slightly up and outward
	
	# Create mesh
	var mesh = ArrayMesh.new()
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh_instance.mesh = mesh
	
	return mesh_instance


## Generate visible spant meshes from hull frame
static func generate_spant_meshes(frame: HullFrameData, design: ShipDesignParams) -> Node3D:
	var container = Node3D.new()
	container.name = "Ribs"
	
	var rib_thickness = design.beam * 0.025
	var rib_width = design.beam * 0.04
	
	var rib_mat = _create_wood_material(Color(0.35, 0.25, 0.15), true)
	
	for spant in frame.spant_list:
		var rib_mesh = _create_spant_mesh_from_points(spant, rib_thickness, rib_width)
		rib_mesh.material_override = rib_mat
		container.add_child(rib_mesh)
	
	return container


## Create a single spant mesh from breakpoints
static func _create_spant_mesh_from_points(spant: SpantData, thickness: float, width: float) -> MeshInstance3D:
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "Spant"
	
	var vertices = PackedVector3Array()
	var normals = PackedVector3Array()
	var indices = PackedInt32Array()
	
	# Collect all points: starboard (top to bottom) + port (bottom to top)
	var curve_points: Array[Vector3] = []
	
	# Starboard side (gunwale to keel)
	for i in range(spant.strake_points_s.size() - 1, -1, -1):
		curve_points.append(spant.strake_points_s[i])
	
	# Port side (keel to gunwale) - skip keel point as it's the same
	for i in range(1, spant.strake_points_p.size()):
		curve_points.append(spant.strake_points_p[i])
	
	var half_w = width * 0.5
	var half_t = thickness * 0.5
	
	# Create vertices along the curve
	for i in range(curve_points.size()):
		var p = curve_points[i]
		var forward = Vector3(1, 0, 0)  # Spant faces along X
		
		# Get tangent direction
		var tangent = Vector3.UP
		if i < curve_points.size() - 1:
			tangent = (curve_points[i + 1] - p).normalized()
		elif i > 0:
			tangent = (p - curve_points[i - 1]).normalized()
		
		var right = tangent.cross(forward).normalized()
		if right.length() < 0.01:
			right = Vector3(0, 0, 1)
		
		# Four corners of spant cross-section
		vertices.append(p + forward * half_w - right * half_t)
		vertices.append(p + forward * half_w + right * half_t)
		vertices.append(p - forward * half_w + right * half_t)
		vertices.append(p - forward * half_w - right * half_t)
		
		normals.append(forward)
		normals.append(right)
		normals.append(-forward)
		normals.append(-right)
	
	# Create quad faces between segments
	for i in range(curve_points.size() - 1):
		var base = i * 4
		var next = (i + 1) * 4
		
		for j in range(4):
			var j_next = (j + 1) % 4
			indices.append(base + j)
			indices.append(next + j)
			indices.append(next + j_next)
			indices.append(base + j)
			indices.append(next + j_next)
			indices.append(base + j_next)
	
	var mesh = ArrayMesh.new()
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh_instance.mesh = mesh
	
	return mesh_instance


## Get spine Y position at a given X coordinate
static func get_spine_y(x: float, curve_data: ShipCurveData) -> float:
	if x < curve_data.stern_keel.x:
		var seg_t = (x - curve_data.stern_s_p1.x) / (curve_data.stern_keel.x - curve_data.stern_s_p1.x)
		seg_t = clamp(seg_t, 0.0, 1.0)
		return lerp(curve_data.stern_s_p1.y, curve_data.stern_keel.y, seg_t)
	elif x > curve_data.bow_keel.x:
		var seg_t = (x - curve_data.bow_keel.x) / (curve_data.bow_s_p1.x - curve_data.bow_keel.x)
		seg_t = clamp(seg_t, 0.0, 1.0)
		return lerp(curve_data.bow_keel.y, curve_data.bow_s_p1.y, seg_t)
	else:
		return curve_data.keel_y


## Get gunwale position (Y and Z) at a given X coordinate
static func get_gunwale_at_x(x: float, curve_data: ShipCurveData) -> Dictionary:
	var rib_top_y: float
	var rib_top_z: float
	
	if x < curve_data.flat_start_x:
		var seg_t = (x - curve_data.gun_stern.x) / (curve_data.flat_start_x - curve_data.gun_stern.x)
		seg_t = clamp(seg_t, 0.0, 1.0)
		var p0 = curve_data.gun_stern
		var p1 = Vector3(curve_data.gun_stern.x + (curve_data.flat_start_x - curve_data.gun_stern.x) * 0.3, 
						  curve_data.gunwale_y + curve_data.height_diff * 0.3, 
						  curve_data.gun_stern.z - curve_data.half_beam_max * 0.2)
		var p2 = Vector3(curve_data.flat_start_x + (curve_data.gun_stern.x - curve_data.flat_start_x) * 0.5, 
						  curve_data.gunwale_y, curve_data.gun_flat_start.z)
		var p3 = curve_data.gun_flat_start
		var point = bezier_point(p0, p1, p2, p3, seg_t)
		rib_top_y = point.y
		rib_top_z = abs(point.z)
	elif x > curve_data.flat_end_x:
		var seg_t = (x - curve_data.flat_end_x) / (curve_data.gun_bow.x - curve_data.flat_end_x)
		seg_t = clamp(seg_t, 0.0, 1.0)
		var p0 = curve_data.gun_flat_end
		var p1 = Vector3(curve_data.flat_end_x + (curve_data.gun_bow.x - curve_data.flat_end_x) * 0.5, 
						  curve_data.gunwale_y, curve_data.gun_flat_end.z)
		var p2 = Vector3(curve_data.gun_bow.x + (curve_data.flat_end_x - curve_data.gun_bow.x) * 0.3, 
						  curve_data.gunwale_y + curve_data.height_diff_bow * 0.3, 
						  curve_data.gun_bow.z - curve_data.half_beam_max * 0.2)
		var p3 = curve_data.gun_bow
		var point = bezier_point(p0, p1, p2, p3, seg_t)
		rib_top_y = point.y
		rib_top_z = abs(point.z)
	else:
		rib_top_y = curve_data.gunwale_y
		rib_top_z = curve_data.half_beam_max
	
	return {"y": rib_top_y, "z": rib_top_z}


## Create a wood plank material with real texture
## Uses hull.jpg texture from assets/textures/ships/
static func _create_wood_material(base_color: Color, darker: bool = false) -> StandardMaterial3D:
	var mat = StandardMaterial3D.new()
	
	# Load the real wood texture
	var texture_path = "res://assets/textures/ships/hull.jpg"
	var wood_texture = load(texture_path) as Texture2D
	
	if wood_texture:
		mat.albedo_texture = wood_texture
		# Tint the texture slightly with base_color for variation
		if darker:
			mat.albedo_color = base_color.lerp(Color.WHITE, 0.4)  # Darker tint
		else:
			mat.albedo_color = Color(0.95, 0.92, 0.88)  # Slight warm tint
	else:
		mat.albedo_color = base_color
		push_warning("Wood texture not found at: " + texture_path)
	
	# ============================================
	# PROCEDURAL NORMAL MAP for wood grain depth
	# ============================================
	var normal_noise = FastNoiseLite.new()
	normal_noise.noise_type = FastNoiseLite.TYPE_PERLIN
	normal_noise.frequency = 0.15  # Fine grain
	normal_noise.fractal_octaves = 2
	
	var normal_tex = NoiseTexture2D.new()
	normal_tex.noise = normal_noise
	normal_tex.width = 256
	normal_tex.height = 256
	normal_tex.seamless = true
	normal_tex.as_normal_map = true
	normal_tex.bump_strength = 3.0  # Strong wood grain depth
	
	mat.normal_texture = normal_tex
	mat.normal_scale = 0.6  # Visible but not overpowering
	
	# ============================================
	# Wood PBR properties
	# ============================================
	mat.roughness = 0.85 if darker else 0.75  # Weathered wood is rougher
	mat.metallic = 0.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED  # Render both sides
	
	# Ambient occlusion approximation via detail texture
	mat.ao_enabled = true
	mat.ao_light_affect = 0.4
	
	# UV scaling - planks run along ship length
	mat.uv1_scale = Vector3(1.0, 4.0, 1.0)
	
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
## Uses ShipCurveData for consistent geometry
static func _create_design_curves(params: Dictionary, _strakes_only: bool = false) -> Node3D:
	var curves = Node3D.new()
	curves.name = "DesignCurves"
	
	# Create design params and calculate curve data
	var design = ShipDesignParams.new(params)
	var cd = calculate_curve_data(design)  # cd = curve_data
	
	var rib_count = design.rib_count
	
	# ============================================
	# DRAW SPINE CURVES (RED)
	# ============================================
	var keel_p0 = cd.stern_keel
	var keel_p1 = cd.stern_keel.lerp(cd.bow_keel, 0.33)
	var keel_p2 = cd.stern_keel.lerp(cd.bow_keel, 0.66)
	var keel_p3 = cd.bow_keel
	
	curves.add_child(_draw_curve(keel_p0, keel_p1, keel_p2, keel_p3, Color.RED, 0.05))
	curves.add_child(_draw_curve(cd.stern_s_p0, cd.stern_s_p1, cd.stern_s_p2, cd.stern_s_p3, Color.RED, 0.05))
	curves.add_child(_draw_curve(cd.bow_s_p0, cd.bow_s_p1, cd.bow_s_p2, cd.bow_s_p3, Color.RED, 0.05))
	
	# ============================================
	# LABELED CONTROL POINTS with meter measurements
	# ============================================
	var keel_bottom_y = cd.keel_y
	
	curves.add_child(_create_labeled_point_with_meters(cd.stern_keel, "STERN_KEEL", Color.YELLOW, keel_bottom_y))
	curves.add_child(_create_labeled_point_with_meters(cd.bow_keel, "BOW_KEEL", Color.YELLOW, keel_bottom_y))
	curves.add_child(_create_labeled_point_with_meters(cd.stern_top, "STERN_TOP", Color.MAGENTA, keel_bottom_y))
	curves.add_child(_create_labeled_point_with_meters(cd.bow_top, "BOW_TOP", Color.MAGENTA, keel_bottom_y))
	
	curves.add_child(_create_labeled_point_with_meters(cd.stern_s_p1, "S1", Color.ORANGE, keel_bottom_y, 0.06))
	curves.add_child(_create_labeled_point_with_meters(cd.stern_s_p2, "S2", Color.ORANGE, keel_bottom_y, 0.06))
	curves.add_child(_create_labeled_point_with_meters(cd.bow_s_p1, "B1", Color.CYAN, keel_bottom_y, 0.06))
	curves.add_child(_create_labeled_point_with_meters(cd.bow_s_p2, "B2", Color.CYAN, keel_bottom_y, 0.06))
	
	# ============================================
	# GUNWALE CURVES (WHITE)
	# ============================================
	# Starboard gunwale
	curves.add_child(_draw_curve(cd.gun_stern,
		Vector3(cd.gun_stern.x + (cd.flat_start_x - cd.gun_stern.x) * 0.3, cd.gunwale_y + cd.height_diff * 0.3, cd.gun_stern.z - cd.half_beam_max * 0.2),
		Vector3(cd.flat_start_x + (cd.gun_stern.x - cd.flat_start_x) * 0.5, cd.gunwale_y, cd.gun_flat_start.z),
		cd.gun_flat_start, Color.WHITE, 0.03))
	
	curves.add_child(_draw_curve(cd.gun_flat_start,
		cd.gun_flat_start + Vector3((cd.flat_end_x - cd.flat_start_x) * 0.4, 0, 0),
		cd.gun_flat_end + Vector3((cd.flat_start_x - cd.flat_end_x) * 0.4, 0, 0),
		cd.gun_flat_end, Color.WHITE, 0.03))
	
	curves.add_child(_draw_curve(cd.gun_flat_end,
		Vector3(cd.flat_end_x + (cd.gun_bow.x - cd.flat_end_x) * 0.5, cd.gunwale_y, cd.gun_flat_end.z),
		Vector3(cd.gun_bow.x + (cd.flat_end_x - cd.gun_bow.x) * 0.3, cd.gunwale_y + cd.height_diff_bow * 0.3, cd.gun_bow.z - cd.half_beam_max * 0.2),
		cd.gun_bow, Color.WHITE, 0.03))
	
	# Port gunwale
	curves.add_child(_draw_curve(cd.gun_stern_p,
		Vector3(cd.gun_stern_p.x + (cd.flat_start_x - cd.gun_stern_p.x) * 0.3, cd.gunwale_y + cd.height_diff * 0.3, cd.gun_stern_p.z + cd.half_beam_max * 0.2),
		Vector3(cd.flat_start_x + (cd.gun_stern_p.x - cd.flat_start_x) * 0.5, cd.gunwale_y, cd.gun_flat_start_p.z),
		cd.gun_flat_start_p, Color.WHITE, 0.03))
	
	curves.add_child(_draw_curve(cd.gun_flat_start_p,
		cd.gun_flat_start_p + Vector3((cd.flat_end_x - cd.flat_start_x) * 0.4, 0, 0),
		cd.gun_flat_end_p + Vector3((cd.flat_start_x - cd.flat_end_x) * 0.4, 0, 0),
		cd.gun_flat_end_p, Color.WHITE, 0.03))
	
	curves.add_child(_draw_curve(cd.gun_flat_end_p,
		Vector3(cd.flat_end_x + (cd.gun_bow_p.x - cd.flat_end_x) * 0.5, cd.gunwale_y, cd.gun_flat_end_p.z),
		Vector3(cd.gun_bow_p.x + (cd.flat_end_x - cd.gun_bow_p.x) * 0.3, cd.gunwale_y + cd.height_diff_bow * 0.3, cd.gun_bow_p.z + cd.half_beam_max * 0.2),
		cd.gun_bow_p, Color.WHITE, 0.03))
	
	# Mark gunwale key points
	curves.add_child(_create_labeled_point_with_meters(cd.gun_flat_start, "GS", Color.WHITE, keel_bottom_y, 0.05))
	curves.add_child(_create_labeled_point_with_meters(cd.gun_flat_end, "GE", Color.WHITE, keel_bottom_y, 0.05))
	
	# Use curve data for rib range
	var rib_start_x = cd.rib_start_x
	var rib_end_x = cd.rib_end_x
	
	# ============================================
	# RIBS (SPANT) - Using shared curve data
	# ============================================
	for i in range(rib_count):
		var t = float(i) / float(max(1, rib_count - 1))
		var x = lerp(rib_start_x, rib_end_x, t)
		
		# Use helper functions for consistent calculations
		var spine_y = get_spine_y(x, cd)
		var gunwale = get_gunwale_at_x(x, cd)
		var rib_top_y = gunwale.y
		var rib_top_z = gunwale.z
		
		var rib_bottom = Vector3(x, spine_y, 0)
		var rib_top_s = Vector3(x, rib_top_y, -rib_top_z)
		var rib_top_p = Vector3(x, rib_top_y, rib_top_z)
		var rib_height = rib_top_y - spine_y
		
		# Starboard rib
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
	# STRAKES (BORDGANGER) - Using shared curve data
	# ============================================
	var strake_count = 5
	var strake_color = Color.ORANGE
	
	for s in range(1, strake_count + 1):
		var strake_t = float(s) / float(strake_count + 1)
		
		var strake_points_s: Array[Vector3] = []
		var strake_points_p: Array[Vector3] = []
		
		# Start point on STERN stem
		var stern_strake_point = bezier_point(cd.stern_s_p0, cd.stern_s_p1, cd.stern_s_p2, cd.stern_s_p3, strake_t)
		strake_points_s.append(stern_strake_point)
		strake_points_p.append(stern_strake_point)
		
		# Points along ribs
		for i in range(rib_count):
			var t = float(i) / float(max(1, rib_count - 1))
			var x = lerp(rib_start_x, rib_end_x, t)
			
			var spine_y = get_spine_y(x, cd)
			var gunwale = get_gunwale_at_x(x, cd)
			var rib_top_y = gunwale.y
			var rib_top_z = gunwale.z
			
			var rib_bottom = Vector3(x, spine_y, 0)
			var rib_top_s = Vector3(x, rib_top_y, -rib_top_z)
			var rib_top_p = Vector3(x, rib_top_y, rib_top_z)
			var rib_height = rib_top_y - spine_y
			
			# Point on rib at strake_t
			var rib_p1_s = rib_bottom + Vector3(0, rib_height * 0.5, -rib_top_z * 0.5)
			var rib_p2_s = rib_top_s + Vector3(0, -rib_height * 0.3, 0)
			strake_points_s.append(bezier_point(rib_bottom, rib_p1_s, rib_p2_s, rib_top_s, strake_t))
			
			var rib_p1_p = rib_bottom + Vector3(0, rib_height * 0.5, rib_top_z * 0.5)
			var rib_p2_p = rib_top_p + Vector3(0, -rib_height * 0.3, 0)
			strake_points_p.append(bezier_point(rib_bottom, rib_p1_p, rib_p2_p, rib_top_p, strake_t))
		
		# End point on BOW stem
		var bow_strake_point = bezier_point(cd.bow_s_p0, cd.bow_s_p1, cd.bow_s_p2, cd.bow_s_p3, strake_t)
		strake_points_s.append(bow_strake_point)
		strake_points_p.append(bow_strake_point)
		
		# Draw strake curves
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
	var axis_length = design.beam * 0.5
	var axis_origin = Vector3(0, cd.keel_y - design.beam * 0.3, 0)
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
## NEW UNIFIED ARCHITECTURE: One mesh for entire hull structure
## - Keel and stems with attachment vertices for ribs
## - Ribs (spant) attached to keel vertices
## - Planking stretched on rib vertices
## - Thwarts/deck integrated
## Focus: 2-20 spant (smaller ships), higher vertex count for detail
static func _create_bezier_hull_mesh(params: Dictionary) -> Node3D:
	var hull = Node3D.new()
	hull.name = "BezierHull"
	
	# Create design params and calculate curve data (SINGLE SOURCE OF TRUTH)
	var design = ShipDesignParams.new(params)
	var cd = calculate_curve_data(design)
	
	var rib_count = design.rib_count
	
	# ============================================
	# UNIFIED HULL MESH GENERATION
	# All structural elements share vertices for cohesion
	# ============================================
	
	# Generate the unified hull mesh
	var unified_mesh = _create_unified_hull(design, cd)
	hull.add_child(unified_mesh)
	
	return hull


## ============================================
## UNIFIED HULL GENERATOR
## Creates one cohesive mesh with:
## - Keel and stems (with attachment points)
## - Ribs (spant) connected to keel
## - Planking on outside of ribs
## - Thwarts/deck connected to ribs
## ============================================
static func _create_unified_hull(design: ShipDesignParams, cd: ShipCurveData) -> MeshInstance3D:
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "UnifiedHull"
	
	var rib_count = design.rib_count
	var strake_count = design.strake_count
	var beam = design.beam
	
	# Higher detail for smaller ships (2-20 spant focus)
	var detail_level = 2 if rib_count <= 10 else 1
	
	# Mesh data arrays
	var vertices = PackedVector3Array()
	var normals = PackedVector3Array()
	var uvs = PackedVector2Array()
	var indices = PackedInt32Array()
	
	# Track vertex indices for each component
	var keel_top_indices: Array[int] = []  # Vertices on top of keel where ribs attach
	var rib_vertices: Array = []  # Array of arrays: [rib_index][strake_index] -> {s: idx, p: idx}
	
	# ============================================
	# PART 1: UNIFIED SPINE (KEEL + STEMS as one continuous piece)
	# One smooth curve from stern_top -> stern_keel -> bow_keel -> bow_top
	# ============================================
	
	var keel_thickness = beam * 0.05
	var keel_height = beam * 0.10
	var half_kt = keel_thickness * 0.5
	var half_kh = keel_height * 0.5
	
	# Clamp stem control points to prevent inward bowing (max 90 degrees)
	var stern_s_p1_clamped = cd.stern_s_p1
	var stern_s_p2_clamped = cd.stern_s_p2
	stern_s_p2_clamped.x = min(stern_s_p2_clamped.x, cd.stern_s_p3.x)
	stern_s_p1_clamped.x = min(stern_s_p1_clamped.x, stern_s_p2_clamped.x)
	
	var bow_s_p1_clamped = cd.bow_s_p1
	var bow_s_p2_clamped = cd.bow_s_p2
	bow_s_p2_clamped.x = max(bow_s_p2_clamped.x, cd.bow_s_p3.x)
	bow_s_p1_clamped.x = max(bow_s_p1_clamped.x, bow_s_p2_clamped.x)
	
	# Build unified spine points: stern_top -> keel -> bow_top
	var spine_points: Array[Vector3] = []
	var stem_segments = 6  # Segments per stem (enough for smooth curve)
	var keel_segments = 4  # Segments for flat keel
	var stem_curve_segments = 3  # Extra points for planking along stems
	
	# STERN STEM: from stern_top (t=1) down to stern_keel (t=0)
	for i in range(stem_segments, 0, -1):
		var t = float(i) / float(stem_segments)
		var pt = bezier_point(cd.stern_s_p0, stern_s_p1_clamped, stern_s_p2_clamped, cd.stern_s_p3, t)
		spine_points.append(pt)
	
	# FLAT KEEL: from stern_keel to bow_keel
	for i in range(keel_segments + 1):
		var t = float(i) / float(keel_segments)
		var x = lerp(cd.stern_keel.x, cd.bow_keel.x, t)
		spine_points.append(Vector3(x, cd.keel_y, 0))
	
	# BOW STEM: from bow_keel (t=0) up to bow_top (t=1)
	for i in range(1, stem_segments + 1):
		var t = float(i) / float(stem_segments)
		var pt = bezier_point(cd.bow_s_p0, bow_s_p1_clamped, bow_s_p2_clamped, cd.bow_s_p3, t)
		spine_points.append(pt)
	
	# ============================================
	# BUILD UNIFIED SPINE MESH (one continuous piece)
	# ============================================
	var spine_start_idx = vertices.size()
	for i in range(spine_points.size()):
		var p = spine_points[i]
		
		# Calculate tangent direction (smooth across all points)
		var dir = Vector3(1, 0, 0)
		if i > 0 and i < spine_points.size() - 1:
			dir = (spine_points[i + 1] - spine_points[i - 1]).normalized()
		elif i < spine_points.size() - 1:
			dir = (spine_points[i + 1] - p).normalized()
		elif i > 0:
			dir = (p - spine_points[i - 1]).normalized()
		
		# Calculate perpendicular vectors for box profile
		var right = dir.cross(Vector3(0, 0, 1)).normalized()
		if right.length_squared() < 0.01:
			right = Vector3(0, 0, 1)
		var up = right.cross(dir).normalized()
		
		# 4 vertices per cross-section
		vertices.append(p - right * half_kt - up * half_kh)
		vertices.append(p + right * half_kt - up * half_kh)
		vertices.append(p + right * half_kt + up * half_kh)
		vertices.append(p - right * half_kt + up * half_kh)
		
		normals.append(-up)
		normals.append(-up)
		normals.append(up)
		normals.append(up)
		
		var u_sp = float(i) / float(max(1, spine_points.size() - 1))
		uvs.append(Vector2(u_sp, 0.0))
		uvs.append(Vector2(u_sp, 0.33))
		uvs.append(Vector2(u_sp, 0.66))
		uvs.append(Vector2(u_sp, 1.0))
		
		keel_top_indices.append(spine_start_idx + i * 4 + 2)
	
	# Build spine triangles
	for i in range(spine_points.size() - 1):
		var base = spine_start_idx + i * 4
		var next_sp = spine_start_idx + (i + 1) * 4
		
		# Bottom face
		indices.append(base + 0); indices.append(next_sp + 1); indices.append(base + 1)
		indices.append(base + 0); indices.append(next_sp + 0); indices.append(next_sp + 1)
		# Right face
		indices.append(base + 1); indices.append(next_sp + 2); indices.append(base + 2)
		indices.append(base + 1); indices.append(next_sp + 1); indices.append(next_sp + 2)
		# Top face
		indices.append(base + 2); indices.append(next_sp + 3); indices.append(base + 3)
		indices.append(base + 2); indices.append(next_sp + 2); indices.append(next_sp + 3)
		# Left face
		indices.append(base + 3); indices.append(next_sp + 0); indices.append(base + 0)
		indices.append(base + 3); indices.append(next_sp + 3); indices.append(next_sp + 0)
	
	# ============================================
	# PART 2: RIBS (SPANT)
	# Each rib attaches to keel and extends to gunwale
	# ============================================
	
	var rib_thickness = beam * 0.03
	var rib_width = beam * 0.05
	var half_rt = rib_thickness * 0.5
	var half_rw = rib_width * 0.5
	
	# Strake breakpoints per rib (more for detail)
	var rib_segments = strake_count * detail_level
	
	for rib_i in range(rib_count):
		var rib_t = float(rib_i) / float(max(1, rib_count - 1))
		var x = lerp(cd.rib_start_x, cd.rib_end_x, rib_t)
		
		# Get hull shape at this position
		var spine_y = get_spine_y(x, cd)
		var gunwale = get_gunwale_at_x(x, cd)
		var top_y = gunwale.y
		var top_z = gunwale.z
		
		# Rib curve from keel to gunwale (bezier)
		var rib_bottom = Vector3(x, spine_y + half_kh, 0)  # Start at top of keel
		var rib_top_s = Vector3(x, top_y, -top_z)
		var rib_top_p = Vector3(x, top_y, top_z)
		var rib_height = top_y - spine_y - half_kh
		
		# Bezier control points for rib curve
		var rib_p1_s = rib_bottom + Vector3(0, rib_height * 0.5, -top_z * 0.5)
		var rib_p2_s = rib_top_s + Vector3(0, -rib_height * 0.3, 0)
		var rib_p1_p = rib_bottom + Vector3(0, rib_height * 0.5, top_z * 0.5)
		var rib_p2_p = rib_top_p + Vector3(0, -rib_height * 0.3, 0)
		
		var rib_verts_this: Array = []  # [{s: idx, p: idx}, ...]
		var rib_start_idx = vertices.size()
		
		# Generate rib cross-sections from keel to gunwale
		for seg_i in range(rib_segments + 1):
			var seg_t = float(seg_i) / float(rib_segments)
			
			# Points on starboard and port sides
			var pt_s = bezier_point(rib_bottom, rib_p1_s, rib_p2_s, rib_top_s, seg_t)
			var pt_p = bezier_point(rib_bottom, rib_p1_p, rib_p2_p, rib_top_p, seg_t)
			
			# At bottom (seg_i == 0), both points are at centerline
			if seg_i == 0:
				pt_s = rib_bottom
				pt_p = rib_bottom
			
			# Tangent direction along rib
			var tan_s = Vector3.UP
			var tan_p = Vector3.UP
			if seg_i < rib_segments:
				var next_s = bezier_point(rib_bottom, rib_p1_s, rib_p2_s, rib_top_s, float(seg_i + 1) / float(rib_segments))
				var next_p = bezier_point(rib_bottom, rib_p1_p, rib_p2_p, rib_top_p, float(seg_i + 1) / float(rib_segments))
				tan_s = (next_s - pt_s).normalized()
				tan_p = (next_p - pt_p).normalized()
			
			# Cross-section orientation
			var forward = Vector3(1, 0, 0)  # Rib faces fore-aft
			
			# Calculate outward direction for this point on the rib curve
			# For starboard (negative Z), outward is towards more negative Z
			# For port (positive Z), outward is towards more positive Z
			var outward_s = Vector3(0, 0, -1)  # Starboard outward direction
			var outward_p = Vector3(0, 0, 1)   # Port outward direction
			
			# Starboard rib cross-section (4 verts)
			# Rib sits on INSIDE of hull, planking attaches to OUTSIDE of rib
			# Vertices: inner-front, inner-back, outer-back, outer-front
			var idx_s = vertices.size()
			vertices.append(pt_s + forward * half_rw - Vector3(0, half_rt, 0))   # v0: front, bottom (inner side)
			vertices.append(pt_s + forward * half_rw + Vector3(0, half_rt, 0))   # v1: front, top
			vertices.append(pt_s - forward * half_rw + Vector3(0, half_rt, 0))   # v2: back, top
			vertices.append(pt_s - forward * half_rw - Vector3(0, half_rt, 0))   # v3: back, bottom (inner side)
			
			var normal_s = outward_s
			for _j in range(4):
				normals.append(normal_s)
				uvs.append(Vector2(seg_t, float(rib_i) / float(rib_count)))
			
			# Port rib cross-section (4 verts)
			var idx_p = vertices.size()
			vertices.append(pt_p + forward * half_rw - Vector3(0, half_rt, 0))   # v0: front, bottom
			vertices.append(pt_p + forward * half_rw + Vector3(0, half_rt, 0))   # v1: front, top
			vertices.append(pt_p - forward * half_rw + Vector3(0, half_rt, 0))   # v2: back, top
			vertices.append(pt_p - forward * half_rw - Vector3(0, half_rt, 0))   # v3: back, bottom
			
			var normal_p = outward_p
			for _j in range(4):
				normals.append(normal_p)
				uvs.append(Vector2(seg_t, float(rib_i) / float(rib_count)))
			
			rib_verts_this.append({"s": idx_s, "p": idx_p, "pt_s": pt_s, "pt_p": pt_p})
		
		# Build rib triangles (connect cross-sections)
		for seg_i in range(rib_segments):
			var curr = rib_verts_this[seg_i]
			var next_rv = rib_verts_this[seg_i + 1]
			
			# Starboard rib faces
			for face in range(4):
				var f0 = face
				var f1 = (face + 1) % 4
				indices.append(curr["s"] + f0)
				indices.append(next_rv["s"] + f0)
				indices.append(next_rv["s"] + f1)
				indices.append(curr["s"] + f0)
				indices.append(next_rv["s"] + f1)
				indices.append(curr["s"] + f1)
			
			# Port rib faces
			for face in range(4):
				var f0 = face
				var f1 = (face + 1) % 4
				indices.append(curr["p"] + f0)
				indices.append(curr["p"] + f1)
				indices.append(next_rv["p"] + f1)
				indices.append(curr["p"] + f0)
				indices.append(next_rv["p"] + f1)
				indices.append(next_rv["p"] + f0)
		
		rib_vertices.append(rib_verts_this)
	
	# ============================================
	# PART 3: PLANKING (BORDGANG)
	# Stretched from stern stem -> ribs -> bow stem
	# Simple: one point per stem, all rib points in between
	# ============================================
	
	var plank_offset = beam * 0.035  # Planks sit outside ribs
	var planking_start_idx = vertices.size()
	
	# Columns: stern + ribs + bow
	var cols_per_row = 1 + rib_count + 1
	
	# For each strake level, create planking
	for strake_i in range(strake_count + 1):
		var strake_t = float(strake_i) / float(strake_count)
		var seg_i = int(strake_t * rib_segments)
		seg_i = min(seg_i, rib_segments)
		
		# === STERN STEM POINT ===
		var stern_pt = bezier_point(cd.stern_s_p0, stern_s_p1_clamped, stern_s_p2_clamped, cd.stern_s_p3, strake_t)
		vertices.append(stern_pt)
		normals.append(Vector3(-1, 0.3, 0).normalized())
		uvs.append(Vector2(strake_t, 0.0))
		
		# === RIB POINTS (STARBOARD) ===
		for rib_i in range(rib_count):
			var rv = rib_vertices[rib_i]
			var seg_idx = min(seg_i, rv.size() - 1)
			var pt_s: Vector3 = rv[seg_idx]["pt_s"]
			# Offset outward (starboard = -Z)
			vertices.append(pt_s + Vector3(0, 0, -plank_offset))
			normals.append(Vector3(0, 0.3, -1).normalized())
			uvs.append(Vector2(strake_t, float(1 + rib_i) / float(cols_per_row - 1)))
		
		# === BOW STEM POINT ===
		var bow_pt = bezier_point(cd.bow_s_p0, bow_s_p1_clamped, bow_s_p2_clamped, cd.bow_s_p3, strake_t)
		vertices.append(bow_pt)
		normals.append(Vector3(1, 0.3, 0).normalized())
		uvs.append(Vector2(strake_t, 1.0))
	
	var starboard_plank_count = vertices.size() - planking_start_idx
	
	# Port planking vertices
	for strake_i in range(strake_count + 1):
		var strake_t = float(strake_i) / float(strake_count)
		var seg_i = int(strake_t * rib_segments)
		seg_i = min(seg_i, rib_segments)
		
		# === STERN STEM POINT ===
		var stern_pt = bezier_point(cd.stern_s_p0, stern_s_p1_clamped, stern_s_p2_clamped, cd.stern_s_p3, strake_t)
		vertices.append(stern_pt)
		normals.append(Vector3(-1, 0.3, 0).normalized())
		uvs.append(Vector2(strake_t, 0.0))
		
		# === RIB POINTS (PORT) ===
		for rib_i in range(rib_count):
			var rv = rib_vertices[rib_i]
			var seg_idx = min(seg_i, rv.size() - 1)
			var pt_p: Vector3 = rv[seg_idx]["pt_p"]
			# Offset outward (port = +Z)
			vertices.append(pt_p + Vector3(0, 0, plank_offset))
			normals.append(Vector3(0, 0.3, 1).normalized())
			uvs.append(Vector2(strake_t, float(1 + rib_i) / float(cols_per_row - 1)))
		
		# === BOW STEM POINT ===
		var bow_pt = bezier_point(cd.bow_s_p0, bow_s_p1_clamped, bow_s_p2_clamped, cd.bow_s_p3, strake_t)
		vertices.append(bow_pt)
		normals.append(Vector3(1, 0.3, 0).normalized())
		uvs.append(Vector2(strake_t, 1.0))
	
	# Build planking triangles
	# Starboard (negative Z side) - normals should point outward (towards -Z)
	# Counter-clockwise winding when viewed from -Z (outside the ship)
	for row in range(strake_count):
		for col in range(cols_per_row - 1):
			var v0 = planking_start_idx + row * cols_per_row + col
			var v1 = planking_start_idx + row * cols_per_row + col + 1
			var v2 = planking_start_idx + (row + 1) * cols_per_row + col
			var v3 = planking_start_idx + (row + 1) * cols_per_row + col + 1
			# CCW from -Z: v0 -> v2 -> v1 (normal points to -Z, outward)
			indices.append(v0); indices.append(v2); indices.append(v1)
			indices.append(v1); indices.append(v2); indices.append(v3)
	
	# Port (positive Z side) - normals should point outward (towards +Z)
	# Counter-clockwise winding when viewed from +Z (outside the ship)
	var port_start = planking_start_idx + starboard_plank_count
	for row in range(strake_count):
		for col in range(cols_per_row - 1):
			var v0 = port_start + row * cols_per_row + col
			var v1 = port_start + row * cols_per_row + col + 1
			var v2 = port_start + (row + 1) * cols_per_row + col
			var v3 = port_start + (row + 1) * cols_per_row + col + 1
			# CCW from +Z: v0 -> v1 -> v2 (normal points to +Z, outward)
			indices.append(v0); indices.append(v1); indices.append(v2)
			indices.append(v1); indices.append(v3); indices.append(v2)
	
	# ============================================
	# PART 4: THWARTS (TOFTER) - Benches
	# Connected to rib top vertices
	# ============================================
	
	var thwart_height = 0.05
	var thwart_width = 0.25
	var thwart_spacing = 3 if rib_count <= 8 else 4
	
	for rib_i in range(1, rib_count - 1, thwart_spacing):
		if rib_i >= rib_vertices.size():
			continue
		var rv = rib_vertices[rib_i]
		if rv.size() == 0:
			continue
		
		# Get top points of this rib
		var top_idx = rv.size() - 1
		var pt_s: Vector3 = rv[top_idx]["pt_s"]
		var pt_p: Vector3 = rv[top_idx]["pt_p"]
		
		# Thwart sits slightly below gunwale
		var thwart_y = (pt_s.y + pt_p.y) * 0.5 - 0.1
		var thwart_z_s = pt_s.z * 0.85
		var thwart_z_p = pt_p.z * 0.85
		var thwart_x = pt_s.x
		
		# Create thwart as a simple box
		var t_start = vertices.size()
		var hw = thwart_width * 0.5
		var hh = thwart_height * 0.5
		
		# 8 vertices for thwart box
		vertices.append(Vector3(thwart_x - hw, thwart_y - hh, thwart_z_s))
		vertices.append(Vector3(thwart_x + hw, thwart_y - hh, thwart_z_s))
		vertices.append(Vector3(thwart_x + hw, thwart_y + hh, thwart_z_s))
		vertices.append(Vector3(thwart_x - hw, thwart_y + hh, thwart_z_s))
		vertices.append(Vector3(thwart_x - hw, thwart_y - hh, thwart_z_p))
		vertices.append(Vector3(thwart_x + hw, thwart_y - hh, thwart_z_p))
		vertices.append(Vector3(thwart_x + hw, thwart_y + hh, thwart_z_p))
		vertices.append(Vector3(thwart_x - hw, thwart_y + hh, thwart_z_p))
		
		for _v in range(8):
			normals.append(Vector3.UP)
			uvs.append(Vector2(0.5, 0.5))
		
		# Thwart box faces
		# Front (starboard)
		indices.append(t_start + 0); indices.append(t_start + 1); indices.append(t_start + 2)
		indices.append(t_start + 0); indices.append(t_start + 2); indices.append(t_start + 3)
		# Back (port)
		indices.append(t_start + 4); indices.append(t_start + 6); indices.append(t_start + 5)
		indices.append(t_start + 4); indices.append(t_start + 7); indices.append(t_start + 6)
		# Top
		indices.append(t_start + 3); indices.append(t_start + 2); indices.append(t_start + 6)
		indices.append(t_start + 3); indices.append(t_start + 6); indices.append(t_start + 7)
		# Bottom
		indices.append(t_start + 0); indices.append(t_start + 5); indices.append(t_start + 1)
		indices.append(t_start + 0); indices.append(t_start + 4); indices.append(t_start + 5)
		# Left
		indices.append(t_start + 0); indices.append(t_start + 3); indices.append(t_start + 7)
		indices.append(t_start + 0); indices.append(t_start + 7); indices.append(t_start + 4)
		# Right
		indices.append(t_start + 1); indices.append(t_start + 5); indices.append(t_start + 6)
		indices.append(t_start + 1); indices.append(t_start + 6); indices.append(t_start + 2)
	
	# ============================================
	# CREATE MESH
	# ============================================
	
	var mesh = ArrayMesh.new()
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	
	mesh_instance.mesh = mesh
	
	# Apply unified wood material
	var mat = _create_wood_material(Color(0.50, 0.38, 0.25))
	mesh_instance.material_override = mat
	
	return mesh_instance


## Create visible ribs (spant) on the inside of the hull
## These are the curved frames that give the ship its shape
static func _create_visible_ribs(design: ShipDesignParams, cd: ShipCurveData) -> Node3D:
	var ribs_container = Node3D.new()
	ribs_container.name = "Ribs"
	
	var rib_count = design.rib_count
	var beam = design.beam
	
	# Rib dimensions - scaled to ship size
	var rib_thickness = beam * 0.025  # Thin ribs
	var rib_width = beam * 0.04  # Width of rib timber
	
	# Dark wood material for ribs
	var rib_mat = _create_wood_material(Color(0.35, 0.25, 0.15), true)
	
	# Create ribs at each spant position
	for i in range(rib_count):
		var t = float(i) / float(max(1, rib_count - 1))
		var x = lerp(cd.rib_start_x, cd.rib_end_x, t)
		
		# Get hull shape at this position
		var spine_y = get_spine_y(x, cd)
		var gunwale = get_gunwale_at_x(x, cd)
		var rib_top_y = gunwale.y
		var rib_top_z = gunwale.z
		
		# Create rib as a curved shape from keel to gunwale (both sides)
		var rib_mesh = _create_single_rib(x, spine_y, rib_top_y, rib_top_z, rib_thickness, rib_width)
		rib_mesh.material_override = rib_mat
		ribs_container.add_child(rib_mesh)
	
	return ribs_container


## Create a single rib (spant) mesh - U-shaped curve
## Ribs are the internal frame - hull planking sits OUTSIDE on top of ribs
static func _create_single_rib(x: float, bottom_y: float, top_y: float, half_beam: float, 
							   thickness: float, width: float) -> MeshInstance3D:
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "Rib"
	
	var vertices = PackedVector3Array()
	var normals = PackedVector3Array()
	var indices = PackedInt32Array()
	
	# Create U-shaped rib with segments
	var segments = 8  # Curve segments per side
	
	# Ribs use the base half_beam - hull planks are placed OUTSIDE these ribs
	# No inset needed since hull mesh now has plank_thickness offset outward
	
	# Build vertices along the rib curve (starboard side, bottom, port side)
	var curve_points: Array[Vector3] = []
	
	# Starboard side (top to bottom)
	for i in range(segments + 1):
		var t = float(i) / float(segments)
		var y = lerp(top_y, bottom_y, t)
		var z = -half_beam * (1.0 - t * t)  # Parabolic curve inward
		curve_points.append(Vector3(x, y, z))
	
	# Port side (bottom to top)
	for i in range(1, segments + 1):
		var t = float(i) / float(segments)
		var y = lerp(bottom_y, top_y, t)
		var z = half_beam * (1.0 - (1.0 - t) * (1.0 - t))  # Parabolic curve outward
		curve_points.append(Vector3(x, y, z))
	
	# Create box-like mesh along the curve
	var half_w = width * 0.5
	var half_t = thickness * 0.5
	
	for i in range(curve_points.size()):
		var p = curve_points[i]
		# Get direction for this segment
		var dir = Vector3.UP
		if i < curve_points.size() - 1:
			dir = (curve_points[i + 1] - p).normalized()
		elif i > 0:
			dir = (p - curve_points[i - 1]).normalized()
		
		var right = dir.cross(Vector3(1, 0, 0)).normalized()
		if right.length() < 0.01:
			right = Vector3(0, 0, 1)
		var forward = Vector3(1, 0, 0)  # Rib faces along X
		
		# Four corners of rib cross-section
		vertices.append(p + forward * half_w - right * half_t)  # Inner front
		vertices.append(p + forward * half_w + right * half_t)  # Outer front
		vertices.append(p - forward * half_w + right * half_t)  # Outer back
		vertices.append(p - forward * half_w - right * half_t)  # Inner back
		
		# Simple normals pointing outward
		normals.append(Vector3(1, 0, 0))
		normals.append(Vector3(0, 0, 1) if p.z < 0 else Vector3(0, 0, -1))
		normals.append(Vector3(-1, 0, 0))
		normals.append(Vector3(0, 0, -1) if p.z < 0 else Vector3(0, 0, 1))
	
	# Create quad faces between segments
	for i in range(curve_points.size() - 1):
		var base = i * 4
		var next = (i + 1) * 4
		
		# Front face
		indices.append(base + 0)
		indices.append(next + 0)
		indices.append(next + 1)
		indices.append(base + 0)
		indices.append(next + 1)
		indices.append(base + 1)
		
		# Outer face
		indices.append(base + 1)
		indices.append(next + 1)
		indices.append(next + 2)
		indices.append(base + 1)
		indices.append(next + 2)
		indices.append(base + 2)
		
		# Back face
		indices.append(base + 2)
		indices.append(next + 2)
		indices.append(next + 3)
		indices.append(base + 2)
		indices.append(next + 3)
		indices.append(base + 3)
		
		# Inner face
		indices.append(base + 3)
		indices.append(next + 3)
		indices.append(next + 0)
		indices.append(base + 3)
		indices.append(next + 0)
		indices.append(base + 0)
	
	var mesh = ArrayMesh.new()
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh_instance.mesh = mesh
	
	return mesh_instance


## Create thwarts (tofter) - benches across the ship
static func _create_thwarts(design: ShipDesignParams, cd: ShipCurveData) -> Node3D:
	var thwarts_container = Node3D.new()
	thwarts_container.name = "Thwarts"
	
	var rib_count = design.rib_count
	
	# Thwart dimensions
	var thwart_height = 0.04  # 4cm thick planks
	var thwart_width = 0.20   # 20cm wide benches
	
	# Wood material for thwarts
	var thwart_mat = _create_wood_material(Color(0.50, 0.40, 0.28), false)
	
	# Calculate deck level (where thwarts sit)
	var deck_height_ratio = 0.55  # Slightly below deck level
	var deck_y = cd.keel_y + (cd.gunwale_y - cd.keel_y) * deck_height_ratio
	
	# Place thwarts at every other rib position (or every 3rd for larger boats)
	var thwart_spacing = 2 if rib_count <= 8 else 3
	
	for i in range(1, rib_count - 1, thwart_spacing):
		var t = float(i) / float(max(1, rib_count - 1))
		var x = lerp(cd.rib_start_x, cd.rib_end_x, t)
		
		# Get beam at this position
		var gunwale = get_gunwale_at_x(x, cd)
		var local_half_beam = gunwale.z * 0.85  # Slightly inside the hull
		
		# Create simple box for thwart
		var thwart = MeshInstance3D.new()
		thwart.name = "Thwart"
		var box = BoxMesh.new()
		box.size = Vector3(thwart_width, thwart_height, local_half_beam * 2)
		thwart.mesh = box
		thwart.position = Vector3(x, deck_y, 0)
		thwart.material_override = thwart_mat
		thwarts_container.add_child(thwart)
	
	return thwarts_container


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
	
	var _half_l = params.length * 0.5  # Reserved for future use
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


## Create oars
## Uses ShipCurveData for consistent positioning
## Oars rest on gunwale (top strake) and angle down into water
static func _create_oars(params: Dictionary) -> Node3D:
	var oars = Node3D.new()
	oars.name = "Oars"
	
	# Create design params and calculate curve data (SINGLE SOURCE OF TRUTH)
	var design = ShipDesignParams.new(params)
	var cd = calculate_curve_data(design)
	
	var half_b = cd.half_beam_max
	
	# Get oar count from ship dimensions (calculated from length)
	var dims = calculate_ship_dimensions(design.rib_count)
	var oar_pairs: int = dims["oar_pairs"]
	
	# Oar dimensions - length is about 1.5x beam for proper reach
	var oar_length = design.beam * 1.5
	var oar_inboard = oar_length * 0.3  # Part inside the ship (handle)
	
	var oar_mat = _wood_material(Color(0.55, 0.45, 0.30))
	
	# Use stern_keel to bow_keel for oar placement
	# Spread across 95% of ship length (matching rower positions)
	var stern_x = cd.stern_keel.x  # Negative X
	var bow_x = cd.bow_keel.x      # Positive X
	var oar_start_x = stern_x * 0.95  # Almost at stern
	var oar_end_x = bow_x * 0.95      # Almost at bow
	
	for i in range(oar_pairs):
		# Distribute evenly along the ship
		var t = float(i + 0.5) / float(oar_pairs)
		var x = lerp(oar_start_x, oar_end_x, t)
		
		# Oar pivot point is at gunwale level, at the hull edge
		var gunwale_y = cd.gunwale_y
		
		# Starboard oar (negative Z side)
		var s_oar = _create_single_oar(oar_length, oar_inboard, oar_mat, true)
		s_oar.position = Vector3(x, gunwale_y, -half_b)
		oars.add_child(s_oar)
		
		# Port oar (positive Z side)
		var p_oar = _create_single_oar(oar_length, oar_inboard, oar_mat, false)
		p_oar.position = Vector3(x, gunwale_y, half_b)
		oars.add_child(p_oar)
	
	return oars


## Create a single oar mesh
## Oar is built along Z-axis (outward from ship) with proper tilt
## is_starboard: true for -Z side, false for +Z side
static func _create_single_oar(total_length: float, inboard: float, mat: StandardMaterial3D, is_starboard: bool) -> Node3D:
	var oar_root = Node3D.new()
	oar_root.name = "Oar"
	
	var outboard = total_length - inboard
	var z_dir = -1.0 if is_starboard else 1.0
	var tilt_angle = deg_to_rad(25)  # Angle down into water
	
	# Shaft (main part of oar) - built as a box for simplicity
	var shaft = MeshInstance3D.new()
	var shaft_mesh = CylinderMesh.new()
	shaft_mesh.height = total_length
	shaft_mesh.top_radius = 0.025  # Blade end
	shaft_mesh.bottom_radius = 0.035  # Handle end
	shaft_mesh.radial_segments = 6
	shaft.mesh = shaft_mesh
	shaft.material_override = mat
	
	# Rotate shaft to lie along Z-axis (horizontal, pointing outward)
	shaft.rotation.x = deg_to_rad(90)
	
	# Position: inboard part inside ship, outboard part outside
	# Center of shaft is at (total_length/2 - inboard) from pivot
	var shaft_center_offset = (total_length / 2.0 - inboard)
	shaft.position.z = z_dir * shaft_center_offset
	
	oar_root.add_child(shaft)
	
	# Blade (flat paddle end)
	var blade = MeshInstance3D.new()
	var blade_mesh = BoxMesh.new()
	blade_mesh.size = Vector3(0.12, 0.02, 0.5)  # Wide in X, thin in Y, long in Z
	blade.mesh = blade_mesh
	blade.material_override = mat
	# Blade at the tip (outboard end)
	blade.position.z = z_dir * (outboard - 0.25)
	
	oar_root.add_child(blade)
	
	# Tilt the whole oar down (outer end goes into water)
	oar_root.rotation.x = tilt_angle * z_dir
	
	return oar_root


## Create shields - uses ShipCurveData for consistent positioning
static func _create_shields(params: Dictionary) -> Node3D:
	var shields = Node3D.new()
	shields.name = "Shields"
	
	# Use ShipCurveData for consistent geometry
	var design = ShipDesignParams.new(params)
	var cd = calculate_curve_data(design)
	
	var half_b = cd.half_beam_max
	
	# Get oar count from ship dimensions (shields match oar positions)
	var dims = calculate_ship_dimensions(design.rib_count)
	var count: int = dims["oar_pairs"]  # One shield per oar position
	
	var radius = 0.2 + design.rib_count * 0.008
	
	var colors = [Color(0.7, 0.15, 0.1), Color(0.8, 0.75, 0.2)]
	var color1 = colors[design.rib_count % 2]
	var color2 = colors[(design.rib_count + 1) % 2]
	
	# Use stern_keel to bow_keel for shield placement (matching oars)
	var stern_x = cd.stern_keel.x  # Negative X
	var bow_x = cd.bow_keel.x      # Positive X
	var shield_start_x = stern_x * 0.95  # Match oar positions
	var shield_end_x = bow_x * 0.95      # Match oar positions
	
	# Shields go BETWEEN oars, so we need count+1 positions but place count shields
	# Or use offset of 0 instead of 0.5 to place at gaps between oars
	for i in range(count):
		# Offset by 1.0 (not 0.5) to place shields between oar positions
		var t = float(i + 1.0) / float(count + 1)
		var x = lerp(shield_start_x, shield_end_x, t)
		var y = cd.gunwale_y * 1.05  # Slightly above gunwale
		
		var color = color1 if (i % 2 == 0) else color2
		
		# Starboard - shield faces outward (-Z direction)
		var s_shield = _create_shield_mesh(radius, color)
		s_shield.position = Vector3(x, y, -half_b - 0.05)
		s_shield.rotation.x = deg_to_rad(90)  # Flat face pointing -Z (outward)
		shields.add_child(s_shield)
		
		# Port - shield faces outward (+Z direction)
		var p_shield = _create_shield_mesh(radius, color)
		p_shield.position = Vector3(x, y, half_b + 0.05)
		p_shield.rotation.x = deg_to_rad(-90)  # Flat face pointing +Z (outward)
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
	# No rotation here - rotation is applied in _create_shields based on which side
	
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.6
	shield.material_override = mat
	
	return shield


## Create mast - uses ShipCurveData for consistent positioning
static func _create_mast(params: Dictionary) -> Node3D:
	var mast_root = Node3D.new()
	mast_root.name = "MastAndRigging"
	
	# Use ShipCurveData for consistent geometry
	var design = ShipDesignParams.new(params)
	var cd = calculate_curve_data(design)
	
	var mast_height = design.length * 0.4
	var mast_radius = 0.05 + design.rib_count * 0.002
	
	# Calculate deck height for mast base
	var deck_height_ratio = 0.60
	var deck_y = cd.keel_y + (cd.gunwale_y - cd.keel_y) * deck_height_ratio
	
	# Key positions
	var _mast_base = Vector3(0, deck_y, 0)  # Reserved for future use
	var mast_top = Vector3(0, deck_y + mast_height, 0)
	var yard_height = deck_y + mast_height * 0.75
	
	# Wood material for mast and yard
	var wood_mat = _wood_material(Color(0.45, 0.32, 0.18))
	
	# Rope material (hemp/tar color)
	var rope_mat = StandardMaterial3D.new()
	rope_mat.albedo_color = Color(0.25, 0.20, 0.15)  # Dark hemp/tar
	rope_mat.roughness = 0.9
	
	# ============================================
	# MAST (vertical pole)
	# ============================================
	var pole = MeshInstance3D.new()
	var cylinder = CylinderMesh.new()
	cylinder.height = mast_height
	cylinder.top_radius = mast_radius * 0.6
	cylinder.bottom_radius = mast_radius
	pole.mesh = cylinder
	pole.position = Vector3(0, deck_y + mast_height * 0.5, 0)
	pole.material_override = wood_mat
	mast_root.add_child(pole)
	
	# ============================================
	# YARD (RÅ) - horizontal crossbeam for sail
	# Runs across the ship (Z-axis) - traditional Viking rigging
	# ============================================
	var yard_length = design.beam * 1.5  # Wider than ship beam
	var yard = MeshInstance3D.new()
	var yard_mesh = CylinderMesh.new()
	yard_mesh.height = yard_length
	yard_mesh.top_radius = mast_radius * 0.35
	yard_mesh.bottom_radius = mast_radius * 0.35
	yard.mesh = yard_mesh
	yard.position = Vector3(0, yard_height, 0)
	yard.rotation.x = deg_to_rad(90)  # Lay horizontal along Z-axis (across ship)
	yard.material_override = wood_mat
	mast_root.add_child(yard)
	
	# ============================================
	# FORESTAY (FORSTAG) - mast top to bow stem (at stem, above deck)
	# ============================================
	var bow_attachment = Vector3(cd.bow_keel.x, cd.gunwale_y * 0.9, 0)  # At bow stem
	mast_root.add_child(_create_rope(mast_top, bow_attachment, rope_mat, 0.02))
	
	# ============================================
	# BACKSTAY (AKTERSTAG) - mast top to stern stem (at stem, above deck)
	# ============================================
	var stern_attachment = Vector3(cd.stern_keel.x, cd.gunwale_y * 0.9, 0)  # At stern stem
	mast_root.add_child(_create_rope(mast_top, stern_attachment, rope_mat, 0.02))
	
	# ============================================
	# SHROUDS (VANT) - mast top to gunwales (both sides)
	# Multiple shrouds per side for stability
	# ============================================
	var shroud_count = 3  # Number of shrouds per side
	for i in range(shroud_count):
		var t = float(i) / float(shroud_count - 1) if shroud_count > 1 else 0.5
		var x_offset = lerp(-design.length * 0.15, design.length * 0.15, t)
		
		# Starboard shrouds (-Z)
		var starboard_attach = Vector3(x_offset, cd.gunwale_y, -cd.half_beam_max)
		mast_root.add_child(_create_rope(mast_top, starboard_attach, rope_mat, 0.015))
		
		# Port shrouds (+Z)
		var port_attach = Vector3(x_offset, cd.gunwale_y, cd.half_beam_max)
		mast_root.add_child(_create_rope(mast_top, port_attach, rope_mat, 0.015))
	
	# ============================================
	# YARD LIFTS (RAKKEBÅND) - from mast top to yard ends
	# Yard runs across ship (Z-axis): ends at ±Z (starboard/port)
	# ============================================
	var yard_end_starboard = Vector3(0, yard_height, -yard_length * 0.5)  # Starboard end (-Z)
	var yard_end_port = Vector3(0, yard_height, yard_length * 0.5)        # Port end (+Z)
	mast_root.add_child(_create_rope(mast_top, yard_end_starboard, rope_mat, 0.012))
	mast_root.add_child(_create_rope(mast_top, yard_end_port, rope_mat, 0.012))
	
	# ============================================
	# BRACES (BRASSAR) - from yard ends to stern gunwales
	# These control the yard angle - run aft from the yard ends
	# ============================================
	# Starboard yard end: brace runs aft to stern starboard
	var brace_starboard = Vector3(cd.stern_keel.x * 0.6, deck_y, -cd.half_beam_max * 0.8)
	mast_root.add_child(_create_rope(yard_end_starboard, brace_starboard, rope_mat, 0.012))
	
	# Port yard end: brace runs aft to stern port
	var brace_port = Vector3(cd.stern_keel.x * 0.6, deck_y, cd.half_beam_max * 0.8)
	mast_root.add_child(_create_rope(yard_end_port, brace_port, rope_mat, 0.012))
	
	return mast_root


## Create a rope mesh between two points
static func _create_rope(start: Vector3, end: Vector3, mat: StandardMaterial3D, radius: float) -> MeshInstance3D:
	var rope = MeshInstance3D.new()
	rope.name = "Rope"
	
	var length = start.distance_to(end)
	var midpoint = (start + end) * 0.5
	
	# Create cylinder for rope
	var rope_mesh = CylinderMesh.new()
	rope_mesh.height = length
	rope_mesh.top_radius = radius
	rope_mesh.bottom_radius = radius
	rope_mesh.radial_segments = 6
	rope.mesh = rope_mesh
	rope.material_override = mat
	
	# Position at midpoint
	rope.position = midpoint
	
	# Calculate rotation to point from start to end
	var direction = (end - start).normalized()
	# Default cylinder points up (Y+), we need to rotate to point along direction
	if direction.length() > 0.001:
		# Use look_at logic: find rotation from Y+ to direction
		var up = Vector3.UP
		if abs(direction.dot(up)) > 0.99:
			up = Vector3.FORWARD  # Avoid gimbal lock when pointing straight up/down
		
		# Create a basis that looks along the direction
		var z_axis = direction.cross(up).normalized()
		var x_axis = z_axis.cross(direction).normalized()
		var basis = Basis(x_axis, direction, z_axis)
		rope.basis = basis
	
	return rope


## Create crew reference figures (vikings for scale) - uses ShipCurveData
## Crew layout: 1 rower per oar + styrmann (aft center) + jarl (fore center)
static func _create_crew_figures(params: Dictionary) -> Node3D:
	var crew = Node3D.new()
	crew.name = "Crew"
	
	# Use ShipCurveData for consistent geometry
	var design = ShipDesignParams.new(params)
	var cd = calculate_curve_data(design)
	
	# Figure dimensions (average Viking male ~1.70-1.75m)
	var figure_height = 1.72
	var figure_width = 0.4
	var head_radius = 0.12
	
	# Deck height (where crew stands) - 2 strakes below gunwale (~60%)
	var deck_height_ratio = 0.60
	var deck_y = cd.keel_y + (cd.gunwale_y - cd.keel_y) * deck_height_ratio
	
	# Get crew data from ship dimensions (calculated from length)
	var dims = calculate_ship_dimensions(design.rib_count)
	var oar_pairs: int = dims["oar_pairs"]
	var deck_crew: int = dims["deck_crew"]
	
	# Placement bounds - styrmann at stern, jarl at bow
	var stern_x = cd.stern_keel.x  # Negative X (stern)
	var bow_x = cd.bow_keel.x      # Positive X (bow)
	
	# Officers positioned at stem points (full extent)
	var styrmann_x = stern_x * 1.0  # At stern keel
	var jarl_x = bow_x * 1.0        # At bow keel
	
	# Rowers distributed across full ship length (matching oar extent)
	var rower_start_x = stern_x * 0.95  # Almost at stern
	var rower_end_x = bow_x * 0.95      # Almost at bow
	
	# ============================================
	# ROWERS - 1 per oar (both sides)
	# ============================================
	for i in range(oar_pairs):
		var t = float(i + 0.5) / float(oar_pairs)
		var x = lerp(rower_start_x, rower_end_x, t)
		
		# Starboard rower
		var rower_s = _create_single_figure(figure_height, figure_width, head_radius)
		rower_s.position = Vector3(x, deck_y, -cd.half_beam_max * 0.5)
		rower_s.rotation.y = deg_to_rad(-90)  # Facing outward (toward oar)
		crew.add_child(rower_s)
		
		# Port rower
		var rower_p = _create_single_figure(figure_height, figure_width, head_radius)
		rower_p.position = Vector3(x, deck_y, cd.half_beam_max * 0.5)
		rower_p.rotation.y = deg_to_rad(90)  # Facing outward (toward oar)
		crew.add_child(rower_p)
	
	# ============================================
	# DECK CREW - extra crew spread on deck (centerline and inner rows)
	# ============================================
	if deck_crew > 0:
		# Place deck crew in rows along the centerline
		var center_start_x = rower_start_x * 0.85
		var center_end_x = rower_end_x * 0.85
		
		# Arrange in multiple rows if many deck crew
		var crew_per_row = max(1, int(oar_pairs * 0.8))  # Roughly one per oar spacing
		var rows_needed = int(ceil(float(deck_crew) / float(crew_per_row)))
		
		var placed = 0
		for row in range(rows_needed):
			# Alternate between center and slightly offset rows
			var z_offset = 0.0
			if rows_needed > 1:
				z_offset = (row - (rows_needed - 1) * 0.5) * 0.5  # Spread rows in Z
			
			var crew_in_this_row = min(crew_per_row, deck_crew - placed)
			for i in range(crew_in_this_row):
				var t = float(i + 0.5) / float(max(1, crew_in_this_row))
				var x = lerp(center_start_x, center_end_x, t)
				
				var deck_member = _create_single_figure(figure_height, figure_width, head_radius)
				deck_member.position = Vector3(x, deck_y, z_offset)
				deck_member.rotation.y = 0  # Facing forward
				crew.add_child(deck_member)
				placed += 1
	
	# ============================================
	# OFFICERS - Styrmann (stern) and Jarl (bow)
	# ============================================
	var styrmann = _create_single_figure(figure_height, figure_width, head_radius)
	styrmann.position = Vector3(styrmann_x, deck_y, 0)
	styrmann.rotation.y = 0  # Facing forward (toward bow)
	crew.add_child(styrmann)
	
	var jarl = _create_single_figure(figure_height, figure_width, head_radius)
	jarl.position = Vector3(jarl_x, deck_y, 0)
	jarl.rotation.y = 0  # Facing forward
	crew.add_child(jarl)
	
	return crew


## Create a single human figure (capsule body + sphere head)
static func _create_single_figure(height: float, width: float, head_radius: float) -> Node3D:
	var figure = Node3D.new()
	figure.name = "Viking"
	
	# Body proportions
	var torso_height = height * 0.7  # Torso is 70% of total height
	var neck_gap = 0.05  # Small gap between torso and head
	
	# Torso (capsule) - low poly for performance
	var torso = MeshInstance3D.new()
	var torso_mesh = CapsuleMesh.new()
	torso_mesh.height = torso_height
	torso_mesh.radius = width * 0.4
	torso_mesh.radial_segments = 6  # Low poly (default is 64)
	torso_mesh.rings = 2  # Low poly (default is 8)
	torso.mesh = torso_mesh
	# Capsule center at half torso height (so bottom is at y=0)
	torso.position.y = torso_height * 0.5
	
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
	
	# Head (sphere) - low poly for performance
	var head = MeshInstance3D.new()
	var head_mesh = SphereMesh.new()
	head_mesh.radius = head_radius
	head_mesh.height = head_radius * 2
	head_mesh.radial_segments = 6  # Low poly (default is 64)
	head_mesh.rings = 3  # Low poly (default is 32)
	head.mesh = head_mesh
	# Head center is at torso top + neck gap + head radius
	head.position.y = torso_height + neck_gap + head_radius
	
	# Skin tone
	var skin_mat = StandardMaterial3D.new()
	skin_mat.albedo_color = Color(0.85, 0.70, 0.55)  # Light skin tone
	skin_mat.roughness = 0.8
	head.material_override = skin_mat
	figure.add_child(head)
	
	# Hair (slightly larger dark sphere behind head) - low poly
	var hair = MeshInstance3D.new()
	var hair_mesh = SphereMesh.new()
	hair_mesh.radius = head_radius * 1.1
	hair_mesh.height = head_radius * 2
	hair_mesh.radial_segments = 6  # Low poly
	hair_mesh.rings = 3  # Low poly
	hair.mesh = hair_mesh
	hair.position.y = torso_height + neck_gap + head_radius
	hair.position.z = -head_radius * 0.3
	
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
