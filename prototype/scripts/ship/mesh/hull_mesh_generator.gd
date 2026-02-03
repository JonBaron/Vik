class_name HullMeshGenerator
extends RefCounted
## Generates the hull mesh with spine (keel) and ribs
##
## NEW ARCHITECTURE: Single continuous spine curve with ribs distributed along it


## Create the hull mesh (spine + ribs only for now)
static func create_unified_hull(design: ShipDesignParams, cd: ShipCurveData) -> MeshInstance3D:
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "UnifiedHull"
	
	var rib_count = design.rib_count
	var beam = design.beam
	
	# Mesh data arrays
	var vertices = PackedVector3Array()
	var normals = PackedVector3Array()
	var uvs = PackedVector2Array()
	var indices = PackedInt32Array()
	
	# ============================================
	# PART 1: SPINE (single continuous curve)
	# ============================================
	
	var keel_thickness = beam * 0.04
	var keel_height = beam * 0.08
	var half_kt = keel_thickness * 0.5
	var half_kh = keel_height * 0.5
	
	# Sample the spine curve
	var spine_segments = 24  # More segments for smooth curve
	var spine_points: Array[Vector3] = []
	
	for i in range(spine_segments + 1):
		var t = float(i) / float(spine_segments)
		spine_points.append(cd.get_spine_point(t))
	
	# Build spine mesh
	var spine_start_idx = vertices.size()
	var prev_right = Vector3.ZERO
	
	for i in range(spine_points.size()):
		var p = spine_points[i]
		
		# Calculate tangent direction
		var tangent = Vector3(1, 0, 0)
		if i > 0 and i < spine_points.size() - 1:
			tangent = (spine_points[i + 1] - spine_points[i - 1]).normalized()
		elif i < spine_points.size() - 1:
			tangent = (spine_points[i + 1] - p).normalized()
		elif i > 0:
			tangent = (p - spine_points[i - 1]).normalized()
		
		if tangent.length_squared() < 0.0001:
			tangent = Vector3(1, 0, 0)
		
		# Use Z-axis as reference for "right" (spine is in XY plane)
		var right = Vector3(0, 0, 1)
		var up = right.cross(tangent).normalized()
		if up.length_squared() < 0.0001:
			up = Vector3(0, 1, 0)
		right = tangent.cross(up).normalized()
		if right.length_squared() < 0.0001:
			right = Vector3(0, 0, 1)
		
		# Ensure consistent orientation
		if prev_right != Vector3.ZERO and right.dot(prev_right) < 0:
			right = -right
			up = -up
		prev_right = right
		
		# 4 vertices per segment (rectangular cross-section)
		vertices.append(p - right * half_kt - up * half_kh)
		vertices.append(p + right * half_kt - up * half_kh)
		vertices.append(p + right * half_kt + up * half_kh)
		vertices.append(p - right * half_kt + up * half_kh)
		
		normals.append(-up)
		normals.append(-up)
		normals.append(up)
		normals.append(up)
		
		var u_val = float(i) / float(max(1, spine_points.size() - 1))
		uvs.append(Vector2(u_val, 0.0))
		uvs.append(Vector2(u_val, 0.33))
		uvs.append(Vector2(u_val, 0.66))
		uvs.append(Vector2(u_val, 1.0))
	
	# Spine triangles
	for i in range(spine_points.size() - 1):
		var base = spine_start_idx + i * 4
		var next_base = spine_start_idx + (i + 1) * 4
		
		# 4 faces connecting this segment to next
		indices.append(base + 0); indices.append(next_base + 1); indices.append(base + 1)
		indices.append(base + 0); indices.append(next_base + 0); indices.append(next_base + 1)
		indices.append(base + 1); indices.append(next_base + 2); indices.append(base + 2)
		indices.append(base + 1); indices.append(next_base + 1); indices.append(next_base + 2)
		indices.append(base + 2); indices.append(next_base + 3); indices.append(base + 3)
		indices.append(base + 2); indices.append(next_base + 2); indices.append(next_base + 3)
		indices.append(base + 3); indices.append(next_base + 0); indices.append(base + 0)
		indices.append(base + 3); indices.append(next_base + 3); indices.append(next_base + 0)
	
	# ============================================
	# PART 2: RIBS (evenly distributed along spine)
	# ============================================
	
	var rib_thickness = beam * 0.025
	var rib_width = beam * 0.04
	var half_rt = rib_thickness * 0.5
	var half_rw = rib_width * 0.5
	var rib_segments = 8  # Segments per rib curve
	
	# Collect rib outer points for strake placement
	var rib_points_starboard: Array = []
	var rib_points_port: Array = []
	
	for rib_i in range(rib_count):
		# Distribute ribs evenly along the spine
		var rib_t = lerp(cd.rib_start_t, cd.rib_end_t, float(rib_i) / float(max(1, rib_count - 1)))
		
		# Get spine position and gunwale info at this t
		var spine_pt = cd.get_spine_point(rib_t)
		var gunwale = cd.get_gunwale_at_t(rib_t)
		var top_y = gunwale.y
		var top_z = gunwale.z
		
		var rib_bottom = spine_pt + Vector3(0, half_kh, 0)  # Start just above keel
		var rib_top_s = Vector3(spine_pt.x, top_y, -top_z)  # Starboard top
		var rib_top_p = Vector3(spine_pt.x, top_y, top_z)   # Port top
		var rib_height = top_y - rib_bottom.y
		
		# Skip if rib would be too short or inverted
		if rib_height < 0.1:
			# Add empty arrays to keep indices aligned
			rib_points_starboard.append([])
			rib_points_port.append([])
			continue
		
		# Bezier control points for rib curve (creates nice hull shape)
		var bulge = 0.5  # How much the rib bulges outward
		var rib_p1_s = rib_bottom + Vector3(0, rib_height * 0.4, -top_z * bulge)
		var rib_p2_s = rib_top_s + Vector3(0, -rib_height * 0.2, -top_z * 0.1)
		var rib_p1_p = rib_bottom + Vector3(0, rib_height * 0.4, top_z * bulge)
		var rib_p2_p = rib_top_p + Vector3(0, -rib_height * 0.2, top_z * 0.1)
		
		# Generate rib vertices and collect outer points
		var rib_start_idx = vertices.size()
		var this_rib_starboard: Array = []
		var this_rib_port: Array = []
		
		for seg_i in range(rib_segments + 1):
			var seg_t = float(seg_i) / float(rib_segments)
			
			var pt_s = BezierUtils.point(rib_bottom, rib_p1_s, rib_p2_s, rib_top_s, seg_t)
			var pt_p = BezierUtils.point(rib_bottom, rib_p1_p, rib_p2_p, rib_top_p, seg_t)
			
			# Force bottom point to be exactly at spine
			if seg_i == 0:
				pt_s = rib_bottom
				pt_p = rib_bottom
			
			# Store the OUTER surface points for strake placement
			# Outer is the side facing away from ship center (Z direction)
			this_rib_starboard.append(pt_s)
			this_rib_port.append(pt_p)
			
			# Direction vectors for rib cross-section
			var forward = Vector3(1, 0, 0)  # Along ship length
			
			# Starboard vertices (4 per segment)
			vertices.append(pt_s + forward * half_rw - Vector3(0, half_rt, 0))
			vertices.append(pt_s + forward * half_rw + Vector3(0, half_rt, 0))
			vertices.append(pt_s - forward * half_rw + Vector3(0, half_rt, 0))
			vertices.append(pt_s - forward * half_rw - Vector3(0, half_rt, 0))
			
			var outward_s = Vector3(0, 0, -1)
			for _j in range(4):
				normals.append(outward_s)
				uvs.append(Vector2(seg_t, float(rib_i) / float(rib_count)))
			
			# Port vertices (4 per segment)
			vertices.append(pt_p + forward * half_rw - Vector3(0, half_rt, 0))
			vertices.append(pt_p + forward * half_rw + Vector3(0, half_rt, 0))
			vertices.append(pt_p - forward * half_rw + Vector3(0, half_rt, 0))
			vertices.append(pt_p - forward * half_rw - Vector3(0, half_rt, 0))
			
			var outward_p = Vector3(0, 0, 1)
			for _j in range(4):
				normals.append(outward_p)
				uvs.append(Vector2(seg_t, float(rib_i) / float(rib_count)))
		
		# Store rib points for strake generation
		rib_points_starboard.append(this_rib_starboard)
		rib_points_port.append(this_rib_port)
		
		# Rib triangles - connect segments
		for seg_i in range(rib_segments):
			var curr_s = rib_start_idx + seg_i * 8
			var next_s = rib_start_idx + (seg_i + 1) * 8
			var curr_p = rib_start_idx + seg_i * 8 + 4
			var next_p = rib_start_idx + (seg_i + 1) * 8 + 4
			
			# Starboard rib faces
			for face in range(4):
				var f0 = face
				var f1 = (face + 1) % 4
				indices.append(curr_s + f0)
				indices.append(next_s + f0)
				indices.append(next_s + f1)
				indices.append(curr_s + f0)
				indices.append(next_s + f1)
				indices.append(curr_s + f1)
			
			# Port rib faces
			for face in range(4):
				var f0 = face
				var f1 = (face + 1) % 4
				indices.append(curr_p + f0)
				indices.append(curr_p + f1)
				indices.append(next_p + f1)
				indices.append(curr_p + f0)
				indices.append(next_p + f1)
				indices.append(next_p + f0)
	
	# ============================================
	# PART 3: BORDGANGER (STRAKES) - planking using rib points
	# Strakes extend from stern stem to bow stem
	# ============================================
	
	var strake_count: int = max(2, int(rib_count / 3.0))
	_add_strake_mesh_from_ribs(vertices, normals, uvs, indices, 
		rib_points_starboard, rib_points_port, strake_count, rib_segments, beam, cd)
	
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
	mesh_instance.material_override = ShipMaterials.hull_planks()
	
	return mesh_instance


## Add strake (bordgang) mesh - planking using rib outer points
## Double-sided and extends to stems at both ends
static func _add_strake_mesh_from_ribs(
	vertices: PackedVector3Array,
	normals: PackedVector3Array,
	uvs: PackedVector2Array,
	indices: PackedInt32Array,
	rib_points_starboard: Array,  # Array of Arrays: rib_points_starboard[rib_i][seg_i] = Vector3
	rib_points_port: Array,
	strake_count: int,
	rib_segments: int,
	beam: float,
	cd: ShipCurveData
) -> void:
	var plank_thickness = beam * 0.015  # Thin planks
	var plank_offset = beam * 0.01      # Small offset outward from rib surface
	
	var rib_count = rib_points_starboard.size()
	if rib_count < 2:
		return
	
	# For each strake (horizontal band around the hull)
	for strake_i in range(strake_count):
		# Which rib segments does this strake cover?
		# strake_i=0 is at top (ripe), strake_i=strake_count-1 is at bottom (keel)
		var seg_top = int(float(strake_i) / float(strake_count) * float(rib_segments))
		var seg_bottom = int(float(strake_i + 1) / float(strake_count) * float(rib_segments))
		seg_top = clamp(seg_top, 0, rib_segments)
		seg_bottom = clamp(seg_bottom, 0, rib_segments)
		
		if seg_top >= seg_bottom:
			continue
		
		# Height ratio for this strake (0=top/ripe, 1=bottom/keel)
		var strake_height_t = float(strake_i + 0.5) / float(strake_count)
		
		# For each side
		for side_idx in range(2):  # 0 = starboard, 1 = port
			var rib_points = rib_points_starboard if side_idx == 0 else rib_points_port
			var side_sign = -1.0 if side_idx == 0 else 1.0
			
			var start_idx = vertices.size()
			var vertex_count = 0
			
			# === STERN STEM POINT ===
			# Strakes should end at the stern stem
			var stern_spine = cd.get_spine_point(0.0)  # t=0 is stern
			var stern_gunwale = cd.get_gunwale_point(0.0)
			var stern_top_y = lerp(stern_gunwale.y, stern_spine.y, strake_height_t)
			var stern_bottom_y = lerp(stern_gunwale.y, stern_spine.y, strake_height_t + 1.0/float(strake_count))
			var stern_pt_top = Vector3(stern_spine.x, stern_top_y, 0)
			var stern_pt_bottom = Vector3(stern_spine.x, stern_bottom_y, 0)
			
			# Stern normal points backward
			var stern_normal = Vector3(-1, 0, side_sign * 0.3).normalized()
			_add_strake_vertex(vertices, normals, uvs, stern_pt_top, stern_pt_bottom, stern_normal,
				plank_offset, plank_thickness, 0.0, strake_i, strake_count)
			vertex_count += 1
			
			# === RIB POINTS ===
			for rib_i in range(rib_count):
				var rib_segs = rib_points[rib_i] as Array
				if rib_segs.size() <= seg_bottom:
					continue
				
				var pt_top = rib_segs[seg_top] as Vector3
				var pt_bottom = rib_segs[seg_bottom] as Vector3
				
				# Calculate outward normal
				var tangent_rib = (pt_top - pt_bottom).normalized()
				var tangent_length = Vector3(1, 0, 0)
				if rib_i > 0 and rib_i < rib_count - 1:
					var prev_rib = rib_points[rib_i - 1] as Array
					var next_rib = rib_points[rib_i + 1] as Array
					if prev_rib.size() > seg_top and next_rib.size() > seg_top:
						tangent_length = ((next_rib[seg_top] as Vector3) - (prev_rib[seg_top] as Vector3)).normalized()
				
				var normal = tangent_rib.cross(tangent_length).normalized()
				if normal.z * side_sign < 0:
					normal = -normal
				
				var u = 0.1 + 0.8 * float(rib_i) / float(rib_count - 1)  # 0.1 to 0.9 for ribs
				_add_strake_vertex(vertices, normals, uvs, pt_top, pt_bottom, normal,
					plank_offset, plank_thickness, u, strake_i, strake_count)
				vertex_count += 1
			
			# === BOW STEM POINT ===
			# Strakes should end at the bow stem
			var bow_spine = cd.get_spine_point(1.0)  # t=1 is bow
			var bow_gunwale = cd.get_gunwale_point(1.0)
			var bow_top_y = lerp(bow_gunwale.y, bow_spine.y, strake_height_t)
			var bow_bottom_y = lerp(bow_gunwale.y, bow_spine.y, strake_height_t + 1.0/float(strake_count))
			var bow_pt_top = Vector3(bow_spine.x, bow_top_y, 0)
			var bow_pt_bottom = Vector3(bow_spine.x, bow_bottom_y, 0)
			
			# Bow normal points forward
			var bow_normal = Vector3(1, 0, side_sign * 0.3).normalized()
			_add_strake_vertex(vertices, normals, uvs, bow_pt_top, bow_pt_bottom, bow_normal,
				plank_offset, plank_thickness, 1.0, strake_i, strake_count)
			vertex_count += 1
			
			# Create triangles connecting all points (stern + ribs + bow)
			for i in range(vertex_count - 1):
				var base = start_idx + i * 4
				var next_base = start_idx + (i + 1) * 4
				
				# OUTER FACE
				if side_idx == 0:  # Starboard
					indices.append(base + 0)
					indices.append(base + 1)
					indices.append(next_base + 1)
					indices.append(base + 0)
					indices.append(next_base + 1)
					indices.append(next_base + 0)
				else:  # Port
					indices.append(base + 0)
					indices.append(next_base + 0)
					indices.append(next_base + 1)
					indices.append(base + 0)
					indices.append(next_base + 1)
					indices.append(base + 1)
				
				# INNER FACE
				if side_idx == 0:  # Starboard
					indices.append(base + 2)
					indices.append(next_base + 2)
					indices.append(next_base + 3)
					indices.append(base + 2)
					indices.append(next_base + 3)
					indices.append(base + 3)
				else:  # Port
					indices.append(base + 2)
					indices.append(base + 3)
					indices.append(next_base + 3)
					indices.append(base + 2)
					indices.append(next_base + 3)
					indices.append(next_base + 2)


## Helper to add 4 vertices for a strake point
static func _add_strake_vertex(
	vertices: PackedVector3Array,
	normals: PackedVector3Array,
	uvs: PackedVector2Array,
	pt_top: Vector3,
	pt_bottom: Vector3,
	normal: Vector3,
	plank_offset: float,
	plank_thickness: float,
	u: float,
	strake_i: int,
	strake_count: int
) -> void:
	var top_outer = pt_top + normal * (plank_offset + plank_thickness * 0.5)
	var bottom_outer = pt_bottom + normal * (plank_offset + plank_thickness * 0.5)
	var top_inner = pt_top + normal * (plank_offset - plank_thickness * 0.5)
	var bottom_inner = pt_bottom + normal * (plank_offset - plank_thickness * 0.5)
	
	vertices.append(top_outer)
	vertices.append(bottom_outer)
	vertices.append(top_inner)
	vertices.append(bottom_inner)
	
	normals.append(normal)
	normals.append(normal)
	normals.append(-normal)
	normals.append(-normal)
	
	var v_top = float(strake_i) / float(strake_count)
	var v_bottom = float(strake_i + 1) / float(strake_count)
	uvs.append(Vector2(u, v_top))
	uvs.append(Vector2(u, v_bottom))
	uvs.append(Vector2(u, v_top))
	uvs.append(Vector2(u, v_bottom))
