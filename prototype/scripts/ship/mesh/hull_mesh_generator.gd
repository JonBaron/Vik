class_name HullMeshGenerator
extends RefCounted
## Generates the unified hull mesh with keel, ribs, planking and thwarts


## Create the complete unified hull mesh
## Returns a MeshInstance3D with all structural elements
static func create_unified_hull(design: ShipDesignParams, cd: ShipCurveData) -> MeshInstance3D:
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
	var keel_top_indices: Array[int] = []
	var rib_vertices: Array = []
	
	# ============================================
	# PART 1: UNIFIED SPINE (KEEL + STEMS)
	# ============================================
	
	var keel_thickness = beam * 0.05
	var keel_height = beam * 0.10
	var half_kt = keel_thickness * 0.5
	var half_kh = keel_height * 0.5
	
	# Clamp stem control points to prevent inward bowing
	var stern_s_p1_clamped = cd.stern_s_p1
	var stern_s_p2_clamped = cd.stern_s_p2
	stern_s_p2_clamped.x = min(stern_s_p2_clamped.x, cd.stern_s_p3.x)
	stern_s_p1_clamped.x = min(stern_s_p1_clamped.x, stern_s_p2_clamped.x)
	
	var bow_s_p1_clamped = cd.bow_s_p1
	var bow_s_p2_clamped = cd.bow_s_p2
	bow_s_p2_clamped.x = max(bow_s_p2_clamped.x, cd.bow_s_p3.x)
	bow_s_p1_clamped.x = max(bow_s_p1_clamped.x, bow_s_p2_clamped.x)
	
	# Build unified spine points
	var spine_points: Array[Vector3] = []
	var stem_segments = 6
	var keel_segments = 4
	
	# STERN STEM (from top down to keel)
	# Bezier goes: p0=stern_keel → p3=stern_top, so we use (1-t) to reverse direction
	for i in range(stem_segments + 1):
		var t = float(i) / float(stem_segments)
		# Use 1.0 - t to go from stern_top (t=0) to stern_keel (t=1)
		var pt = BezierUtils.point(cd.stern_s_p0, stern_s_p1_clamped, stern_s_p2_clamped, cd.stern_s_p3, 1.0 - t)
		spine_points.append(pt)
	
	# FLAT KEEL (skip first point - duplicate of last stern point)
	for i in range(1, keel_segments + 1):
		var t = float(i) / float(keel_segments)
		var x = lerp(cd.stern_keel.x, cd.bow_keel.x, t)
		spine_points.append(Vector3(x, cd.keel_y, 0))
	
	# BOW STEM
	for i in range(1, stem_segments + 1):
		var t = float(i) / float(stem_segments)
		var pt = BezierUtils.point(cd.bow_s_p0, bow_s_p1_clamped, bow_s_p2_clamped, cd.bow_s_p3, t)
		spine_points.append(pt)
	
	# BUILD SPINE MESH
	var spine_start_idx = vertices.size()
	for i in range(spine_points.size()):
		var p = spine_points[i]
		
		var dir = Vector3(1, 0, 0)
		if i > 0 and i < spine_points.size() - 1:
			dir = (spine_points[i + 1] - spine_points[i - 1]).normalized()
		elif i < spine_points.size() - 1:
			dir = (spine_points[i + 1] - p).normalized()
		elif i > 0:
			dir = (p - spine_points[i - 1]).normalized()
		
		# For stems, we need consistent cross-section orientation
		# Use Z-axis as reference, but handle vertical segments specially
		var right: Vector3
		var up: Vector3
		
		if abs(dir.z) > 0.9:
			# Nearly vertical in Z - use X as up reference
			up = Vector3(0, 1, 0)
			right = dir.cross(up).normalized()
			if right.length_squared() < 0.01:
				right = Vector3(1, 0, 0)
			up = right.cross(dir).normalized()
		else:
			# Normal case - use Z as side reference
			right = dir.cross(Vector3(0, 0, 1)).normalized()
			if right.length_squared() < 0.01:
				right = Vector3(0, 0, 1)
			up = right.cross(dir).normalized()
		
		# Ensure up always points generally upward (positive Y)
		if up.y < 0:
			up = -up
			right = -right
		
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
	
	# Spine triangles
	for i in range(spine_points.size() - 1):
		var base = spine_start_idx + i * 4
		var next_sp = spine_start_idx + (i + 1) * 4
		
		indices.append(base + 0); indices.append(next_sp + 1); indices.append(base + 1)
		indices.append(base + 0); indices.append(next_sp + 0); indices.append(next_sp + 1)
		indices.append(base + 1); indices.append(next_sp + 2); indices.append(base + 2)
		indices.append(base + 1); indices.append(next_sp + 1); indices.append(next_sp + 2)
		indices.append(base + 2); indices.append(next_sp + 3); indices.append(base + 3)
		indices.append(base + 2); indices.append(next_sp + 2); indices.append(next_sp + 3)
		indices.append(base + 3); indices.append(next_sp + 0); indices.append(base + 0)
		indices.append(base + 3); indices.append(next_sp + 3); indices.append(next_sp + 0)
	
	# ============================================
	# PART 2: RIBS (SPANT)
	# ============================================
	
	var rib_thickness = beam * 0.03
	var rib_width = beam * 0.05
	var half_rt = rib_thickness * 0.5
	var half_rw = rib_width * 0.5
	var rib_segments = strake_count * detail_level
	
	for rib_i in range(rib_count):
		var rib_t = float(rib_i) / float(max(1, rib_count - 1))
		var x = lerp(cd.rib_start_x, cd.rib_end_x, rib_t)
		
		var spine_y = cd.get_spine_y(x)
		var gunwale = cd.get_gunwale_at_x(x)
		var top_y = gunwale.y
		var top_z = gunwale.z
		
		var rib_bottom = Vector3(x, spine_y + half_kh, 0)
		var rib_top_s = Vector3(x, top_y, -top_z)
		var rib_top_p = Vector3(x, top_y, top_z)
		var rib_height = top_y - spine_y - half_kh
		
		var rib_p1_s = rib_bottom + Vector3(0, rib_height * 0.5, -top_z * 0.5)
		var rib_p2_s = rib_top_s + Vector3(0, -rib_height * 0.3, 0)
		var rib_p1_p = rib_bottom + Vector3(0, rib_height * 0.5, top_z * 0.5)
		var rib_p2_p = rib_top_p + Vector3(0, -rib_height * 0.3, 0)
		
		var rib_verts_this: Array = []
		
		for seg_i in range(rib_segments + 1):
			var seg_t = float(seg_i) / float(rib_segments)
			
			var pt_s = BezierUtils.point(rib_bottom, rib_p1_s, rib_p2_s, rib_top_s, seg_t)
			var pt_p = BezierUtils.point(rib_bottom, rib_p1_p, rib_p2_p, rib_top_p, seg_t)
			
			if seg_i == 0:
				pt_s = rib_bottom
				pt_p = rib_bottom
			
			var forward = Vector3(1, 0, 0)
			var outward_s = Vector3(0, 0, -1)
			var outward_p = Vector3(0, 0, 1)
			
			var idx_s = vertices.size()
			vertices.append(pt_s + forward * half_rw - Vector3(0, half_rt, 0))
			vertices.append(pt_s + forward * half_rw + Vector3(0, half_rt, 0))
			vertices.append(pt_s - forward * half_rw + Vector3(0, half_rt, 0))
			vertices.append(pt_s - forward * half_rw - Vector3(0, half_rt, 0))
			
			for _j in range(4):
				normals.append(outward_s)
				uvs.append(Vector2(seg_t, float(rib_i) / float(rib_count)))
			
			var idx_p = vertices.size()
			vertices.append(pt_p + forward * half_rw - Vector3(0, half_rt, 0))
			vertices.append(pt_p + forward * half_rw + Vector3(0, half_rt, 0))
			vertices.append(pt_p - forward * half_rw + Vector3(0, half_rt, 0))
			vertices.append(pt_p - forward * half_rw - Vector3(0, half_rt, 0))
			
			for _j in range(4):
				normals.append(outward_p)
				uvs.append(Vector2(seg_t, float(rib_i) / float(rib_count)))
			
			rib_verts_this.append({"s": idx_s, "p": idx_p, "pt_s": pt_s, "pt_p": pt_p})
		
		# Rib triangles
		for seg_i in range(rib_segments):
			var curr = rib_verts_this[seg_i]
			var next_rv = rib_verts_this[seg_i + 1]
			
			for face in range(4):
				var f0 = face
				var f1 = (face + 1) % 4
				indices.append(curr["s"] + f0)
				indices.append(next_rv["s"] + f0)
				indices.append(next_rv["s"] + f1)
				indices.append(curr["s"] + f0)
				indices.append(next_rv["s"] + f1)
				indices.append(curr["s"] + f1)
			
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
	# ============================================
	
	var plank_offset = beam * 0.035
	var planking_start_idx = vertices.size()
	var cols_per_row = 1 + rib_count + 1
	
	# Starboard planking vertices
	for strake_i in range(strake_count + 1):
		var strake_t = float(strake_i) / float(strake_count)
		var seg_i = min(int(strake_t * rib_segments), rib_segments)
		
		var stern_pt = BezierUtils.point(cd.stern_s_p0, stern_s_p1_clamped, stern_s_p2_clamped, cd.stern_s_p3, strake_t)
		vertices.append(stern_pt)
		normals.append(Vector3(-1, 0.3, 0).normalized())
		uvs.append(Vector2(strake_t, 0.0))
		
		for rib_i in range(rib_count):
			var rv = rib_vertices[rib_i]
			var seg_idx = min(seg_i, rv.size() - 1)
			var pt_s: Vector3 = rv[seg_idx]["pt_s"]
			vertices.append(pt_s + Vector3(0, 0, -plank_offset))
			normals.append(Vector3(0, 0.3, -1).normalized())
			uvs.append(Vector2(strake_t, float(1 + rib_i) / float(cols_per_row - 1)))
		
		var bow_pt = BezierUtils.point(cd.bow_s_p0, bow_s_p1_clamped, bow_s_p2_clamped, cd.bow_s_p3, strake_t)
		vertices.append(bow_pt)
		normals.append(Vector3(1, 0.3, 0).normalized())
		uvs.append(Vector2(strake_t, 1.0))
	
	var starboard_plank_count = vertices.size() - planking_start_idx
	
	# Port planking vertices
	for strake_i in range(strake_count + 1):
		var strake_t = float(strake_i) / float(strake_count)
		var seg_i = min(int(strake_t * rib_segments), rib_segments)
		
		var stern_pt = BezierUtils.point(cd.stern_s_p0, stern_s_p1_clamped, stern_s_p2_clamped, cd.stern_s_p3, strake_t)
		vertices.append(stern_pt)
		normals.append(Vector3(-1, 0.3, 0).normalized())
		uvs.append(Vector2(strake_t, 0.0))
		
		for rib_i in range(rib_count):
			var rv = rib_vertices[rib_i]
			var seg_idx = min(seg_i, rv.size() - 1)
			var pt_p: Vector3 = rv[seg_idx]["pt_p"]
			vertices.append(pt_p + Vector3(0, 0, plank_offset))
			normals.append(Vector3(0, 0.3, 1).normalized())
			uvs.append(Vector2(strake_t, float(1 + rib_i) / float(cols_per_row - 1)))
		
		var bow_pt = BezierUtils.point(cd.bow_s_p0, bow_s_p1_clamped, bow_s_p2_clamped, cd.bow_s_p3, strake_t)
		vertices.append(bow_pt)
		normals.append(Vector3(1, 0.3, 0).normalized())
		uvs.append(Vector2(strake_t, 1.0))
	
	# Planking triangles - Starboard (CCW from -Z)
	for row in range(strake_count):
		for col in range(cols_per_row - 1):
			var v0 = planking_start_idx + row * cols_per_row + col
			var v1 = planking_start_idx + row * cols_per_row + col + 1
			var v2 = planking_start_idx + (row + 1) * cols_per_row + col
			var v3 = planking_start_idx + (row + 1) * cols_per_row + col + 1
			indices.append(v0); indices.append(v2); indices.append(v1)
			indices.append(v1); indices.append(v2); indices.append(v3)
	
	# Planking triangles - Port (CCW from +Z)
	var port_start = planking_start_idx + starboard_plank_count
	for row in range(strake_count):
		for col in range(cols_per_row - 1):
			var v0 = port_start + row * cols_per_row + col
			var v1 = port_start + row * cols_per_row + col + 1
			var v2 = port_start + (row + 1) * cols_per_row + col
			var v3 = port_start + (row + 1) * cols_per_row + col + 1
			indices.append(v0); indices.append(v1); indices.append(v2)
			indices.append(v1); indices.append(v3); indices.append(v2)
	
	# ============================================
	# PART 4: THWARTS (TOFTER)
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
		
		var top_idx = rv.size() - 1
		var pt_s: Vector3 = rv[top_idx]["pt_s"]
		var pt_p: Vector3 = rv[top_idx]["pt_p"]
		
		var thwart_y = (pt_s.y + pt_p.y) * 0.5 - 0.1
		var thwart_z_s = pt_s.z * 0.85
		var thwart_z_p = pt_p.z * 0.85
		var thwart_x = pt_s.x
		
		var t_start = vertices.size()
		var hw = thwart_width * 0.5
		var hh = thwart_height * 0.5
		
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
		
		# Thwart faces
		indices.append(t_start + 0); indices.append(t_start + 1); indices.append(t_start + 2)
		indices.append(t_start + 0); indices.append(t_start + 2); indices.append(t_start + 3)
		indices.append(t_start + 4); indices.append(t_start + 6); indices.append(t_start + 5)
		indices.append(t_start + 4); indices.append(t_start + 7); indices.append(t_start + 6)
		indices.append(t_start + 3); indices.append(t_start + 2); indices.append(t_start + 6)
		indices.append(t_start + 3); indices.append(t_start + 6); indices.append(t_start + 7)
		indices.append(t_start + 0); indices.append(t_start + 5); indices.append(t_start + 1)
		indices.append(t_start + 0); indices.append(t_start + 4); indices.append(t_start + 5)
		indices.append(t_start + 0); indices.append(t_start + 3); indices.append(t_start + 7)
		indices.append(t_start + 0); indices.append(t_start + 7); indices.append(t_start + 4)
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
	mesh_instance.material_override = ShipMaterials.hull_planks()
	
	return mesh_instance


## Generate hull planking mesh from hull frame data
static func create_planking_from_frame(frame: HullFrameData, design: ShipDesignParams) -> MeshInstance3D:
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "Planking"
	
	var vertices = PackedVector3Array()
	var normals = PackedVector3Array()
	var uvs = PackedVector2Array()
	var indices = PackedInt32Array()
	
	var strake_count = design.strake_count
	var spant_count = frame.spant_list.size()
	var plank_offset = design.beam * 0.03 + 0.02
	var total_cols = spant_count + 2
	
	# Starboard vertices
	for row in range(strake_count + 1):
		var stern_pt = frame.stern_strake_points[row]
		vertices.append(stern_pt)
		uvs.append(Vector2(float(row) / float(strake_count), 0.0))
		
		for col in range(spant_count):
			var spant = frame.spant_list[col]
			var pt = spant.strake_points_s[row]
			var offset_pt = pt + Vector3(0, 0, -plank_offset)
			vertices.append(offset_pt)
			uvs.append(Vector2(float(row) / float(strake_count), float(col + 1) / float(total_cols - 1)))
		
		var bow_pt = frame.bow_strake_points[row]
		vertices.append(bow_pt)
		uvs.append(Vector2(float(row) / float(strake_count), 1.0))
	
	var starboard_vertex_count = vertices.size()
	
	# Port vertices
	for row in range(strake_count + 1):
		var stern_pt = frame.stern_strake_points[row]
		vertices.append(stern_pt)
		uvs.append(Vector2(float(row) / float(strake_count), 0.0))
		
		for col in range(spant_count):
			var spant = frame.spant_list[col]
			var pt = spant.strake_points_p[row]
			var offset_pt = pt + Vector3(0, 0, plank_offset)
			vertices.append(offset_pt)
			uvs.append(Vector2(float(row) / float(strake_count), float(col + 1) / float(total_cols - 1)))
		
		var bow_pt = frame.bow_strake_points[row]
		vertices.append(bow_pt)
		uvs.append(Vector2(float(row) / float(strake_count), 1.0))
	
	# Starboard triangles (CCW from -Z)
	for row in range(strake_count):
		for col in range(total_cols - 1):
			var v0 = row * total_cols + col
			var v1 = row * total_cols + col + 1
			var v2 = (row + 1) * total_cols + col
			var v3 = (row + 1) * total_cols + col + 1
			indices.append(v0)
			indices.append(v2)
			indices.append(v1)
			indices.append(v1)
			indices.append(v2)
			indices.append(v3)
	
	# Port triangles (CCW from +Z)
	for row in range(strake_count):
		for col in range(total_cols - 1):
			var v0 = starboard_vertex_count + row * total_cols + col
			var v1 = starboard_vertex_count + row * total_cols + col + 1
			var v2 = starboard_vertex_count + (row + 1) * total_cols + col
			var v3 = starboard_vertex_count + (row + 1) * total_cols + col + 1
			indices.append(v0)
			indices.append(v1)
			indices.append(v2)
			indices.append(v1)
			indices.append(v3)
			indices.append(v2)
	
	# Set normals
	normals.resize(vertices.size())
	for i in range(vertices.size()):
		var vert = vertices[i]
		if i < starboard_vertex_count:
			if abs(vert.z) < 0.01:
				normals[i] = Vector3(-1 if vert.x < 0 else 1, 0, 0).normalized()
			else:
				normals[i] = Vector3(0, 0.3, -1).normalized()
		else:
			if abs(vert.z) < 0.01:
				normals[i] = Vector3(-1 if vert.x < 0 else 1, 0, 0).normalized()
			else:
				normals[i] = Vector3(0, 0.3, 1).normalized()
	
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
