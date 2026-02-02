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
			continue
		
		# Bezier control points for rib curve (creates nice hull shape)
		var bulge = 0.5  # How much the rib bulges outward
		var rib_p1_s = rib_bottom + Vector3(0, rib_height * 0.4, -top_z * bulge)
		var rib_p2_s = rib_top_s + Vector3(0, -rib_height * 0.2, -top_z * 0.1)
		var rib_p1_p = rib_bottom + Vector3(0, rib_height * 0.4, top_z * bulge)
		var rib_p2_p = rib_top_p + Vector3(0, -rib_height * 0.2, top_z * 0.1)
		
		# Generate rib vertices
		var rib_start_idx = vertices.size()
		
		for seg_i in range(rib_segments + 1):
			var seg_t = float(seg_i) / float(rib_segments)
			
			var pt_s = BezierUtils.point(rib_bottom, rib_p1_s, rib_p2_s, rib_top_s, seg_t)
			var pt_p = BezierUtils.point(rib_bottom, rib_p1_p, rib_p2_p, rib_top_p, seg_t)
			
			# Force bottom point to be exactly at spine
			if seg_i == 0:
				pt_s = rib_bottom
				pt_p = rib_bottom
			
			# Direction vectors for rib cross-section
			var forward = Vector3(1, 0, 0)  # Along ship length
			
			# Starboard vertices (4 per segment)
			var idx_s = vertices.size()
			vertices.append(pt_s + forward * half_rw - Vector3(0, half_rt, 0))
			vertices.append(pt_s + forward * half_rw + Vector3(0, half_rt, 0))
			vertices.append(pt_s - forward * half_rw + Vector3(0, half_rt, 0))
			vertices.append(pt_s - forward * half_rw - Vector3(0, half_rt, 0))
			
			var outward_s = Vector3(0, 0, -1)
			for _j in range(4):
				normals.append(outward_s)
				uvs.append(Vector2(seg_t, float(rib_i) / float(rib_count)))
			
			# Port vertices (4 per segment)
			var idx_p = vertices.size()
			vertices.append(pt_p + forward * half_rw - Vector3(0, half_rt, 0))
			vertices.append(pt_p + forward * half_rw + Vector3(0, half_rt, 0))
			vertices.append(pt_p - forward * half_rw + Vector3(0, half_rt, 0))
			vertices.append(pt_p - forward * half_rw - Vector3(0, half_rt, 0))
			
			var outward_p = Vector3(0, 0, 1)
			for _j in range(4):
				normals.append(outward_p)
				uvs.append(Vector2(seg_t, float(rib_i) / float(rib_count)))
		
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
	# PART 3: BORDGANGER (STRAKES) - planking between ribs
	# ============================================
	
	var strake_count = max(2, rib_count / 3)
	_add_strake_mesh(vertices, normals, uvs, indices, cd, strake_count, beam)
	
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


## Add strake (bordgang) mesh - planking between ripe and keel
## Double-sided and offset outward from ribs
static func _add_strake_mesh(
	vertices: PackedVector3Array,
	normals: PackedVector3Array,
	uvs: PackedVector2Array,
	indices: PackedInt32Array,
	cd: ShipCurveData,
	strake_count: int,
	beam: float
) -> void:
	var plank_thickness = beam * 0.02  # Plank thickness
	var plank_offset = beam * 0.03     # Offset outward from ribs
	var length_segments = 32  # Segments along the length of the ship
	
	# Generate strakes from ripe (top) down to keel (bottom)
	for strake_i in range(strake_count + 1):  # +1 to include bottom edge at keel
		# strake_t: 0 = at ripe, 1 = at keel
		var strake_t = float(strake_i) / float(strake_count)
		var next_strake_t = float(strake_i + 1) / float(strake_count)
		
		if strake_i >= strake_count:
			break  # Don't create strake below keel
		
		# For each side (starboard and port)
		for side in [-1.0, 1.0]:
			# Generate vertices along the length for this strake
			# We need 4 vertices per segment: outer-top, outer-bottom, inner-top, inner-bottom
			var start_idx = vertices.size()
			
			for seg_i in range(length_segments + 1):
				var t = float(seg_i) / float(length_segments)
				
				# Get base positions (at rib surface)
				var top_base = _get_strake_point(cd, t, strake_t, side)
				var bottom_base = _get_strake_point(cd, t, next_strake_t, side)
				
				# Calculate outward normal (perpendicular to hull surface)
				var tangent_length = Vector3(1, 0, 0)  # Along ship
				if seg_i > 0 and seg_i < length_segments:
					var prev_top = _get_strake_point(cd, float(seg_i - 1) / float(length_segments), strake_t, side)
					var next_top = _get_strake_point(cd, float(seg_i + 1) / float(length_segments), strake_t, side)
					tangent_length = (next_top - prev_top).normalized()
				
				var tangent_height = (top_base - bottom_base).normalized()
				var normal = tangent_length.cross(tangent_height).normalized()
				if side > 0:
					normal = -normal  # Flip for port side
				
				# Offset positions outward from ribs
				var top_outer = top_base + normal * (plank_offset + plank_thickness * 0.5)
				var bottom_outer = bottom_base + normal * (plank_offset + plank_thickness * 0.5)
				var top_inner = top_base + normal * (plank_offset - plank_thickness * 0.5)
				var bottom_inner = bottom_base + normal * (plank_offset - plank_thickness * 0.5)
				
				# 4 vertices per segment
				vertices.append(top_outer)      # 0: outer top
				vertices.append(bottom_outer)   # 1: outer bottom
				vertices.append(top_inner)      # 2: inner top
				vertices.append(bottom_inner)   # 3: inner bottom
				
				# Normals: outer faces point outward, inner faces point inward
				normals.append(normal)          # outer top
				normals.append(normal)          # outer bottom
				normals.append(-normal)         # inner top
				normals.append(-normal)         # inner bottom
				
				var u = t
				var v_top = float(strake_i) / float(strake_count)
				var v_bottom = float(strake_i + 1) / float(strake_count)
				uvs.append(Vector2(u, v_top))
				uvs.append(Vector2(u, v_bottom))
				uvs.append(Vector2(u, v_top))
				uvs.append(Vector2(u, v_bottom))
			
			# Create triangles connecting segments
			for seg_i in range(length_segments):
				var base = start_idx + seg_i * 4
				var next_base = start_idx + (seg_i + 1) * 4
				
				# OUTER FACE (visible from outside)
				if side < 0:  # Starboard
					indices.append(base + 0)
					indices.append(base + 1)
					indices.append(next_base + 1)
					indices.append(base + 0)
					indices.append(next_base + 1)
					indices.append(next_base + 0)
				else:  # Port
					indices.append(base + 0)
					indices.append(next_base + 1)
					indices.append(base + 1)
					indices.append(base + 0)
					indices.append(next_base + 0)
					indices.append(next_base + 1)
				
				# INNER FACE (visible from inside)
				if side < 0:  # Starboard
					indices.append(base + 2)
					indices.append(next_base + 3)
					indices.append(base + 3)
					indices.append(base + 2)
					indices.append(next_base + 2)
					indices.append(next_base + 3)
				else:  # Port
					indices.append(base + 2)
					indices.append(base + 3)
					indices.append(next_base + 3)
					indices.append(base + 2)
					indices.append(next_base + 3)
					indices.append(next_base + 2)


## Get a point on a strake at position t along length, strake_t from ripe to keel
static func _get_strake_point(cd: ShipCurveData, t: float, strake_t: float, side: float) -> Vector3:
	# Get ripe (top) point
	var ripe_pt = cd.get_gunwale_point(t)
	var ripe_width = cd.get_width_at_t(t)
	var ripe_pos = Vector3(ripe_pt.x, ripe_pt.y, side * ripe_width)
	
	# Get keel (bottom) point
	var keel_pt = cd.get_spine_point(t)
	var keel_pos = Vector3(keel_pt.x, keel_pt.y, 0)  # Keel at Z=0
	
	# Interpolate Y between ripe and keel
	var y = lerp(ripe_pos.y, keel_pos.y, strake_t)
	
	# Interpolate Z - hull bulges outward, so use a curve
	# At strake_t=0 (ripe): full width
	# At strake_t=1 (keel): zero width
	# In between: follow a smooth curve (more width in upper half)
	var z_factor = 1.0 - pow(strake_t, 0.7)  # Curved falloff
	var z = side * ripe_width * z_factor
	
	# X comes from the ripe curve (follows ship shape)
	return Vector3(ripe_pos.x, y, z)
