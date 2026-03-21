class_name HullMeshGenerator
extends RefCounted
## Generates the hull mesh with spine (keel) and ribs
##
## NEW ARCHITECTURE: Single continuous spine curve with ribs distributed along it


## Create the hull mesh with 5 surfaces: 0=keel, 1=hull (ribs+strakes+gunwale), 2=top strake, 3=deck, 4=stem ornaments (bow+stern)
## So keel, top strake (paint), and deck can have separate material overrides (e.g. cycle textures in test scene).
## wood_id: 0 = default Wood7. When > 0 use that wood for hull and keel (e.g. 7 from ships/Wood7Textures).
static func create_unified_hull(design: ShipDesignParams, cd: ShipCurveData, wood_id: int = 0) -> MeshInstance3D:
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "UnifiedHull"
	var rib_count = design.rib_count
	var beam = design.beam

	# -------- SURFACE 0: KEEL (spine) --------
	var vert_k = PackedVector3Array()
	var norm_k = PackedVector3Array()
	var uv_k = PackedVector2Array()
	var idx_k = PackedInt32Array()
	_build_spine_mesh(vert_k, norm_k, uv_k, idx_k, beam, cd)
	var mesh = ArrayMesh.new()
	var arr_k = []
	arr_k.resize(Mesh.ARRAY_MAX)
	arr_k[Mesh.ARRAY_VERTEX] = vert_k
	arr_k[Mesh.ARRAY_NORMAL] = norm_k
	arr_k[Mesh.ARRAY_TEX_UV] = uv_k
	arr_k[Mesh.ARRAY_INDEX] = idx_k
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr_k)

	# -------- SURFACE 1: HULL (ribs + strakes + gunwale) --------
	var vertices = PackedVector3Array()
	var normals = PackedVector3Array()
	var uvs = PackedVector2Array()
	var indices = PackedInt32Array()
	var keel_height = beam * 0.08
	var half_kh = keel_height * 0.5
	var rib_thickness = beam * 0.025
	var rib_width = beam * 0.04
	var half_rt = rib_thickness * 0.5
	var half_rw = rib_width * 0.5
	var rib_segments = 16  # Curve sampling for strake placement (high res)
	var rib_mesh_segments = 6  # Visible rib geometry (low res – mostly hidden behind strakes)
	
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
		var rib_top_s = Vector3(spine_pt.x, top_y, top_z)   # Starboard top (styrbord = +Z)
		var rib_top_p = Vector3(spine_pt.x, top_y, -top_z)  # Port top (babord = -Z)
		var rib_height = top_y - rib_bottom.y
		
		# Skip if rib would be too short or inverted
		if rib_height < 0.1:
			rib_points_starboard.append([])
			rib_points_port.append([])
			continue
		
		# Bezier control points for rib curve (creates nice hull shape)
		var bulge = 0.5  # How much the rib bulges outward
		var rib_p1_s = rib_bottom + Vector3(0, rib_height * 0.4, top_z * bulge)
		var rib_p2_s = rib_top_s + Vector3(0, -rib_height * 0.2, top_z * 0.1)
		var rib_p1_p = rib_bottom + Vector3(0, rib_height * 0.4, -top_z * bulge)
		var rib_p2_p = rib_top_p + Vector3(0, -rib_height * 0.2, -top_z * 0.1)
		
		# Pass 1: Sample curve at high resolution for strake placement
		var this_rib_starboard: Array = []
		var this_rib_port: Array = []
		for seg_i in range(rib_segments + 1):
			var seg_t = float(seg_i) / float(rib_segments)
			var pt_s = BezierUtils.point(rib_bottom, rib_p1_s, rib_p2_s, rib_top_s, seg_t)
			var pt_p = BezierUtils.point(rib_bottom, rib_p1_p, rib_p2_p, rib_top_p, seg_t)
			if seg_i == 0:
				pt_s = rib_bottom
				pt_p = rib_bottom
			this_rib_starboard.append(pt_s)
			this_rib_port.append(pt_p)
		rib_points_starboard.append(this_rib_starboard)
		rib_points_port.append(this_rib_port)
		
		# Pass 2: Generate visible rib mesh at lower resolution
		var rib_start_idx = vertices.size()
		for seg_i in range(rib_mesh_segments + 1):
			var seg_t = float(seg_i) / float(rib_mesh_segments)
			var pt_s = BezierUtils.point(rib_bottom, rib_p1_s, rib_p2_s, rib_top_s, seg_t)
			var pt_p = BezierUtils.point(rib_bottom, rib_p1_p, rib_p2_p, rib_top_p, seg_t)
			if seg_i == 0:
				pt_s = rib_bottom
				pt_p = rib_bottom
			
			var forward = Vector3(1, 0, 0)
			
			# Starboard vertices (4 per segment)
			vertices.append(pt_s + forward * half_rw - Vector3(0, half_rt, 0))
			vertices.append(pt_s + forward * half_rw + Vector3(0, half_rt, 0))
			vertices.append(pt_s - forward * half_rw + Vector3(0, half_rt, 0))
			vertices.append(pt_s - forward * half_rw - Vector3(0, half_rt, 0))
			var outward_s = Vector3(0, 0, 1)
			var rib_v_along_ship = float(rib_i) / float(rib_count)
			for _j in range(4):
				normals.append(outward_s)
				# 90° UV swap: grain along rib (seg_t on V), not across (was seg_t on U)
				uvs.append(Vector2(rib_v_along_ship, seg_t))
			
			# Port vertices (4 per segment)
			vertices.append(pt_p + forward * half_rw - Vector3(0, half_rt, 0))
			vertices.append(pt_p + forward * half_rw + Vector3(0, half_rt, 0))
			vertices.append(pt_p - forward * half_rw + Vector3(0, half_rt, 0))
			vertices.append(pt_p - forward * half_rw - Vector3(0, half_rt, 0))
			var outward_p = Vector3(0, 0, -1)
			for _j in range(4):
				normals.append(outward_p)
				uvs.append(Vector2(rib_v_along_ship, seg_t))
		
		# Rib triangles
		for seg_i in range(rib_mesh_segments):
			var curr_s = rib_start_idx + seg_i * 8
			var next_s = rib_start_idx + (seg_i + 1) * 8
			var curr_p = rib_start_idx + seg_i * 8 + 4
			var next_p = rib_start_idx + (seg_i + 1) * 8 + 4
			
			for face in range(4):
				var f0 = face
				var f1 = (face + 1) % 4
				indices.append(curr_s + f0)
				indices.append(next_s + f1)
				indices.append(next_s + f0)
				indices.append(curr_s + f0)
				indices.append(curr_s + f1)
				indices.append(next_s + f1)
			
			for face in range(4):
				var f0 = face
				var f1 = (face + 1) % 4
				indices.append(curr_p + f0)
				indices.append(next_p + f1)
				indices.append(curr_p + f1)
				indices.append(curr_p + f0)
				indices.append(next_p + f0)
				indices.append(next_p + f1)
	
	# ============================================
	# PART 3: BORDGANGER (STRAKES) - planking using rib points
	# Strakes extend from stern stem to bow stem
	# Top strake (level 0) is also copied to a separate surface for paint override
	# ============================================
	
	var vert_ts = PackedVector3Array()
	var norm_ts = PackedVector3Array()
	var uv_ts = PackedVector2Array()
	var idx_ts = PackedInt32Array()
	var strake_count: int = max(4, int(rib_count / 1.5))  # Doubled from rib_count/3 for more bordgang rows/faces
	_add_strake_mesh_from_ribs(vertices, normals, uvs, indices,
		vert_ts, norm_ts, uv_ts, idx_ts,
		rib_points_starboard, rib_points_port, strake_count, rib_segments, beam, cd)
	
	# ============================================
	# PART 5: RIPA (gunwale) - solid rail on top of top strake
	# ============================================
	#_add_gunwale_mesh(vertices, normals, uvs, indices, rib_count, beam, cd)
	
	# ============================================
	# PART 6: STAVN PYNT (stem point ornaments) - separate surface for paint override (bow + stern same color)
	# ============================================
	var vert_sp = PackedVector3Array()
	var norm_sp = PackedVector3Array()
	var uv_sp = PackedVector2Array()
	var idx_sp = PackedInt32Array()
	_add_stem_point_mesh(vert_sp, norm_sp, uv_sp, idx_sp, beam, cd)
	
	# Add surface 1 (hull, without stem ornaments)
	var arr_h = []
	arr_h.resize(Mesh.ARRAY_MAX)
	arr_h[Mesh.ARRAY_VERTEX] = vertices
	arr_h[Mesh.ARRAY_NORMAL] = normals
	arr_h[Mesh.ARRAY_TEX_UV] = uvs
	arr_h[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr_h)
	
	# -------- SURFACE 2: TOP STRAKE ONLY (for paint color override) --------
	var arr_ts = []
	arr_ts.resize(Mesh.ARRAY_MAX)
	arr_ts[Mesh.ARRAY_VERTEX] = vert_ts
	arr_ts[Mesh.ARRAY_NORMAL] = norm_ts
	arr_ts[Mesh.ARRAY_TEX_UV] = uv_ts
	arr_ts[Mesh.ARRAY_INDEX] = idx_ts
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr_ts)
	
	# -------- SURFACE 3: DECK --------
	var vert_d = PackedVector3Array()
	var norm_d = PackedVector3Array()
	var uv_d = PackedVector2Array()
	var idx_d = PackedInt32Array()
	_add_deck_mesh(vert_d, norm_d, uv_d, idx_d,
		rib_points_starboard, rib_points_port, strake_count, rib_segments, beam, cd)
	var arr_d = []
	arr_d.resize(Mesh.ARRAY_MAX)
	arr_d[Mesh.ARRAY_VERTEX] = vert_d
	arr_d[Mesh.ARRAY_NORMAL] = norm_d
	arr_d[Mesh.ARRAY_TEX_UV] = uv_d
	arr_d[Mesh.ARRAY_INDEX] = idx_d
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr_d)
	
	# -------- SURFACE 4: STAVN PYNT (stem ornaments, bow + stern) for paint override --------
	var arr_sp = []
	arr_sp.resize(Mesh.ARRAY_MAX)
	arr_sp[Mesh.ARRAY_VERTEX] = vert_sp
	arr_sp[Mesh.ARRAY_NORMAL] = norm_sp
	arr_sp[Mesh.ARRAY_TEX_UV] = uv_sp
	arr_sp[Mesh.ARRAY_INDEX] = idx_sp
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr_sp)
	
	mesh_instance.mesh = mesh
	# Materials: wood_id > 0 uses that wood (e.g. 7) from ships/ for hull, keel and deck; 0 = default Wood7
	var base_folder = "ships"
	var keel_mat = ShipMaterials.keel_wood_variant(wood_id, base_folder) if wood_id > 0 else ShipMaterials.keel_wood()
	var hull_mat = ShipMaterials.hull_planks_variant(wood_id, base_folder) if wood_id > 0 else ShipMaterials.hull_planks()
	var deck_mat = ShipMaterials.hull_planks_variant_deck(wood_id, base_folder) if wood_id > 0 else ShipMaterials.hull_planks()
	mesh.surface_set_material(0, keel_mat)
	mesh.surface_set_material(1, hull_mat)
	mesh.surface_set_material(2, hull_mat)
	mesh.surface_set_material(3, deck_mat)
	mesh.surface_set_material(4, hull_mat)

	return mesh_instance


## Build only the spine (keel) mesh into the given arrays (for surface 0).
static func _build_spine_mesh(
	vertices: PackedVector3Array,
	normals: PackedVector3Array,
	uvs: PackedVector2Array,
	indices: PackedInt32Array,
	beam: float,
	cd: ShipCurveData
) -> void:
	var keel_thickness = beam * 0.04
	var keel_height = beam * 0.08
	var half_kt = keel_thickness * 0.5
	var half_kh = keel_height * 0.5
	var spine_segments = 24
	var spine_points: Array[Vector3] = []
	for i in range(spine_segments + 1):
		var t = float(i) / float(spine_segments)
		spine_points.append(cd.get_spine_point(t))
	var spine_start_idx = 0
	var prev_right = Vector3.ZERO
	for i in range(spine_points.size()):
		var p = spine_points[i]
		var tangent = Vector3(1, 0, 0)
		if i > 0 and i < spine_points.size() - 1:
			tangent = (spine_points[i + 1] - spine_points[i - 1]).normalized()
		elif i < spine_points.size() - 1:
			tangent = (spine_points[i + 1] - p).normalized()
		elif i > 0:
			tangent = (p - spine_points[i - 1]).normalized()
		if tangent.length_squared() < 0.0001:
			tangent = Vector3(1, 0, 0)
		var right = Vector3(0, 0, 1)
		var up = right.cross(tangent).normalized()
		if up.length_squared() < 0.0001:
			up = Vector3(0, 1, 0)
		right = tangent.cross(up).normalized()
		if right.length_squared() < 0.0001:
			right = Vector3(0, 0, 1)
		if prev_right != Vector3.ZERO and right.dot(prev_right) < 0:
			right = -right
			up = -up
		prev_right = right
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
	# Triangle winding: CCW when viewed from outside so faces are not reversed/vrengt
	for i in range(spine_points.size() - 1):
		var base = spine_start_idx + i * 4
		var next_base = spine_start_idx + (i + 1) * 4
		# Bottom (-up)
		indices.append(base + 0); indices.append(base + 1); indices.append(next_base + 1)
		indices.append(base + 0); indices.append(next_base + 1); indices.append(next_base + 0)
		# Right (+right)
		indices.append(base + 1); indices.append(base + 2); indices.append(next_base + 2)
		indices.append(base + 1); indices.append(next_base + 2); indices.append(next_base + 1)
		# Top (+up)
		indices.append(base + 2); indices.append(base + 3); indices.append(next_base + 3)
		indices.append(base + 2); indices.append(next_base + 3); indices.append(next_base + 2)
		# Left (-right)
		indices.append(base + 3); indices.append(base + 0); indices.append(next_base + 0)
		indices.append(base + 3); indices.append(next_base + 0); indices.append(next_base + 3)


## Extra lengthwise segments along bordgangen near stavn (stern/bow): was 1 quad end-cap, now `subdiv` quads.
const STRAKE_END_LENGTH_SUBDIV: int = 3


## Insert (subdiv - 1) interpolated stations between row[0]-row[1] and row[n-2]-row[n-1] (3× faces in each end run).
static func _expand_strake_row_end_subdivisions(
	pts: Array, nrms: Array, us: Array, subdiv: int
) -> Dictionary:
	var n: int = pts.size()
	if n < 2 or subdiv < 2:
		return {"pts": pts.duplicate(), "nrms": nrms.duplicate(), "us": us.duplicate()}
	var out_p: Array = []
	var out_n: Array = []
	var out_u: Array = []
	if n == 2:
		out_p.append(pts[0])
		out_n.append(nrms[0])
		out_u.append(us[0])
		for k in range(1, subdiv):
			var a2: float = float(k) / float(subdiv)
			out_p.append((pts[0] as Vector3).lerp(pts[1] as Vector3, a2))
			out_n.append(((nrms[0] as Vector3).lerp(nrms[1] as Vector3, a2)).normalized())
			out_u.append(lerpf(float(us[0]), float(us[1]), a2))
		out_p.append(pts[1])
		out_n.append(nrms[1])
		out_u.append(us[1])
		return {"pts": out_p, "nrms": out_n, "us": out_u}
	# Stern → første indre stasjon
	out_p.append(pts[0])
	out_n.append(nrms[0])
	out_u.append(us[0])
	for k in range(1, subdiv):
		var a0: float = float(k) / float(subdiv)
		out_p.append((pts[0] as Vector3).lerp(pts[1] as Vector3, a0))
		out_n.append(((nrms[0] as Vector3).lerp(nrms[1] as Vector3, a0)).normalized())
		out_u.append(lerpf(float(us[0]), float(us[1]), a0))
	for i in range(1, n - 1):
		out_p.append(pts[i])
		out_n.append(nrms[i])
		out_u.append(us[i])
	for k in range(1, subdiv):
		var a1: float = float(k) / float(subdiv)
		out_p.append((pts[n - 2] as Vector3).lerp(pts[n - 1] as Vector3, a1))
		out_n.append(((nrms[n - 2] as Vector3).lerp(nrms[n - 1] as Vector3, a1)).normalized())
		out_u.append(lerpf(float(us[n - 2]), float(us[n - 1]), a1))
	out_p.append(pts[n - 1])
	out_n.append(nrms[n - 1])
	out_u.append(us[n - 1])
	return {"pts": out_p, "nrms": out_n, "us": out_u}


## Add strake (bordgang) mesh - planking with SHARED vertices between strakes (edge-to-edge, no gaps).
## Grid: (strake_count+1) rows (ripe to keel) x n_stations cols (stern..bow). Adjacent strakes share the same row.
## When level==strake_count-1 (top strake, highest Y, nearest gunwale/ripa), vertices are also copied into vert_ts for paint surface.
static func _add_strake_mesh_from_ribs(
	vertices: PackedVector3Array,
	normals: PackedVector3Array,
	uvs: PackedVector2Array,
	indices: PackedInt32Array,
	vert_ts: PackedVector3Array,
	norm_ts: PackedVector3Array,
	uv_ts: PackedVector2Array,
	idx_ts: PackedInt32Array,
	rib_points_starboard: Array,  # Array of Arrays: rib_points_starboard[rib_i][seg_i] = Vector3
	rib_points_port: Array,
	strake_count: int,
	rib_segments: int,
	beam: float,
	cd: ShipCurveData
) -> void:
	var plank_offset_base = beam * 0.03  # Offset outward so ribs stay hidden
	var plank_thickness = beam * 0.015
	
	var rib_count = rib_points_starboard.size()
	if rib_count < 2:
		return
	
	var n_levels = strake_count + 1  # 0 = ripe, strake_count = keel
	# Base stations: stern + ribs + midpoints + bow (before stavn-end densification)
	var n_stations_old: int = 2 + rib_count + max(0, rib_count - 1)
	var subdiv_end: int = STRAKE_END_LENGTH_SUBDIV
	var n_stations: int
	if n_stations_old == 2:
		n_stations = subdiv_end + 1
	else:
		n_stations = n_stations_old + 2 * (subdiv_end - 1)
	
	for side_idx in range(2):  # 0 = starboard (+Z), 1 = port (-Z)
		var rib_points = rib_points_starboard if side_idx == 0 else rib_points_port
		var side_sign = 1.0 if side_idx == 0 else -1.0
		var side_start = vertices.size()
		
		# Build vertex grid: level 0..strake_count, station 0..n_stations-1
		for level in range(n_levels):
			var seg_idx = int(float(level) / float(strake_count) * float(rib_segments))
			seg_idx = clamp(seg_idx, 0, rib_segments)
			var extra_offset = beam * 0.025 if level == 0 else 0.0
			var plank_offset = plank_offset_base + extra_offset
			
			var row_pts: Array = []
			var row_nrms: Array = []
			var row_us: Array = []
			for station in range(n_stations_old):
				var pt: Vector3
				var normal: Vector3
				var u: float
				
				if station == 0:
					# Stern
					var stern_spine = cd.get_spine_point(0.0)
					var stern_gunwale = cd.get_gunwale_point(0.0)
					var y = lerp(stern_gunwale.y, stern_spine.y, float(level) / float(strake_count))
					pt = Vector3(stern_spine.x, y, 0)
					normal = Vector3(-1, 0, side_sign * 0.3).normalized()
					u = 0.0
				elif station == n_stations_old - 1:
					# Bow
					var bow_spine = cd.get_spine_point(1.0)
					var bow_gunwale = cd.get_gunwale_point(1.0)
					var y = lerp(bow_gunwale.y, bow_spine.y, float(level) / float(strake_count))
					pt = Vector3(bow_spine.x, y, 0)
					normal = Vector3(1, 0, side_sign * 0.3).normalized()
					u = float(n_stations_old - 1)
				else:
					# Map station to rib index or midpoint
					# Layout: stern(0), rib0(1), mid0-1(2), rib1(3), mid1-2(4), ...
					var inner_idx = station - 1  # 0-based within ribs+midpoints
					var rib_i = inner_idx / 2
					var is_midpoint = (inner_idx % 2 == 1)
					
					if is_midpoint and rib_i < rib_count - 1:
						# Interpolate between rib_i and rib_i+1
						var rib_a = rib_points[rib_i] as Array
						var rib_b = rib_points[rib_i + 1] as Array
						var pt_a: Vector3
						var pt_b: Vector3
						if rib_a.size() <= seg_idx:
							pt_a = rib_a[clamp(seg_idx, 0, rib_a.size() - 1)] as Vector3 if rib_a.size() > 0 else Vector3.ZERO
						else:
							pt_a = rib_a[seg_idx] as Vector3
						if rib_b.size() <= seg_idx:
							pt_b = rib_b[clamp(seg_idx, 0, rib_b.size() - 1)] as Vector3 if rib_b.size() > 0 else Vector3.ZERO
						else:
							pt_b = rib_b[seg_idx] as Vector3
						pt = pt_a.lerp(pt_b, 0.5)
						# Normal: average of neighbours
						var norm_a = _strake_rib_normal(rib_points, rib_i, seg_idx, rib_count, side_sign)
						var norm_b = _strake_rib_normal(rib_points, rib_i + 1, seg_idx, rib_count, side_sign)
						normal = (norm_a + norm_b).normalized()
						if normal.z * side_sign < 0:
							normal = -normal
					else:
						# Actual rib
						rib_i = clamp(rib_i, 0, rib_count - 1)
						var rib_segs = rib_points[rib_i] as Array
						if rib_segs.size() <= seg_idx:
							pt = (rib_points[rib_i - 1] as Array)[clamp(seg_idx, 0, rib_segs.size() - 1)] as Vector3 if rib_i > 0 else Vector3.ZERO
						else:
							pt = rib_segs[seg_idx] as Vector3
						normal = _strake_rib_normal(rib_points, rib_i, seg_idx, rib_count, side_sign)
					u = float(station)
				
				row_pts.append(pt)
				row_nrms.append(normal)
				row_us.append(u)
			
			var expanded: Dictionary = _expand_strake_row_end_subdivisions(row_pts, row_nrms, row_us, subdiv_end)
			var exp_pts: Array = expanded["pts"] as Array
			var exp_nrms: Array = expanded["nrms"] as Array
			var exp_us: Array = expanded["us"] as Array
			for si in range(exp_pts.size()):
				var pt_e: Vector3 = exp_pts[si] as Vector3
				var normal_e: Vector3 = exp_nrms[si] as Vector3
				var u_e: float = float(exp_us[si])
				# v = level, u = station. Swap to Vector2(v, u) so plank grain runs along bordgangen (ship length), not across
				var v = float(level)
				var pos = pt_e + normal_e * (plank_offset + plank_thickness * 0.5)
				vertices.append(pos)
				normals.append(normal_e)
				uvs.append(Vector2(v, u_e))
		
		# Indices: for each strake band (level k to k+1), each station segment (i to i+1), one quad
		# Top strake (level strake_count-1) goes only to surface 2 – exclude from surface 1 to avoid z-fighting
		for level in range(strake_count):
			for station in range(n_stations - 1):
				var a = side_start + level * n_stations + station
				var b = side_start + level * n_stations + (station + 1)
				var c = side_start + (level + 1) * n_stations + (station + 1)
				var d = side_start + (level + 1) * n_stations + station
				var is_top_strake = (level == strake_count - 1)
				# Surface 1: all strakes except top (top is surface 2 only)
				if not is_top_strake:
					if side_idx == 0:  # Starboard
						indices.append(a)
						indices.append(c)
						indices.append(b)
						indices.append(a)
						indices.append(d)
						indices.append(c)
					else:  # Port
						indices.append(a)
						indices.append(c)
						indices.append(d)
						indices.append(a)
						indices.append(b)
						indices.append(c)
				# Surface 2: top strake only (bordgang paint)
				if is_top_strake:
					var base_ts = vert_ts.size()
					if side_idx == 0:  # Starboard: quad a,b,c,d -> triangles (0,2,1),(0,3,2) = face outward
						vert_ts.append(vertices[a])
						vert_ts.append(vertices[b])
						vert_ts.append(vertices[c])
						vert_ts.append(vertices[d])
						norm_ts.append(normals[a])
						norm_ts.append(normals[b])
						norm_ts.append(normals[c])
						norm_ts.append(normals[d])
						uv_ts.append(uvs[a])
						uv_ts.append(uvs[b])
						uv_ts.append(uvs[c])
						uv_ts.append(uvs[d])
						idx_ts.append(base_ts + 0)
						idx_ts.append(base_ts + 2)
						idx_ts.append(base_ts + 1)
						idx_ts.append(base_ts + 0)
						idx_ts.append(base_ts + 3)
						idx_ts.append(base_ts + 2)
					else:  # Port: quad a,d,c,b -> reversed winding for outward face
						vert_ts.append(vertices[a])
						vert_ts.append(vertices[d])
						vert_ts.append(vertices[c])
						vert_ts.append(vertices[b])
						norm_ts.append(normals[a])
						norm_ts.append(normals[d])
						norm_ts.append(normals[c])
						norm_ts.append(normals[b])
						uv_ts.append(uvs[a])
						uv_ts.append(uvs[d])
						uv_ts.append(uvs[c])
						uv_ts.append(uvs[b])
						idx_ts.append(base_ts + 0)
						idx_ts.append(base_ts + 2)
						idx_ts.append(base_ts + 1)
						idx_ts.append(base_ts + 0)
						idx_ts.append(base_ts + 3)
						idx_ts.append(base_ts + 2)


## Add gunwale (ripa) mesh - solid rail along top of top strake on both sides.
## Gives the ripe visible thickness/fylde.
static func _add_gunwale_mesh(
	vertices: PackedVector3Array,
	normals: PackedVector3Array,
	uvs: PackedVector2Array,
	indices: PackedInt32Array,
	rib_count: int,
	beam: float,
	cd: ShipCurveData
) -> void:
	var ripa_height = beam * 0.08 * 0.25   # 1/4 thickness in Y
	var ripa_outward = beam * 0.04
	var y_drop = ripa_height * 0.5        # Move ripa down by half its height
	var n_stations = 2 + rib_count

	for side in range(2):  # 0 = starboard (+Z), 1 = port (-Z)
		var sign_z = 1.0 if side == 0 else -1.0
		var base_idx = vertices.size()

		for i in range(n_stations):
			var t: float
			if i == 0:
				t = 0.0
			elif i == n_stations - 1:
				t = 1.0
			else:
				t = lerp(cd.rib_start_t, cd.rib_end_t, float(i - 1) / float(max(1, rib_count - 1)))
			var gp = cd.get_gunwale_point(t)
			var hw = cd.get_gunwale_at_t(t).z
			var pt = Vector3(gp.x, gp.y - y_drop, sign_z * hw)

			# 4 vertices per station: bottom-inner, top-inner, top-outer, bottom-outer
			var out_offset = Vector3(0, 0, sign_z * ripa_outward)
			var up_offset = Vector3(0, ripa_height, 0)
			vertices.append(pt)                                    # 0 bottom-inner
			vertices.append(pt + up_offset)                         # 1 top-inner
			vertices.append(pt + up_offset + out_offset)           # 2 top-outer
			vertices.append(pt + out_offset)                       # 3 bottom-outer

			# Normals: inner face toward center; outer face away from ship
			var in_normal = Vector3(0, 0, -sign_z)   # toward center
			var out_normal = Vector3(0, 0, sign_z)  # away from ship
			normals.append(in_normal)
			normals.append(in_normal)
			normals.append(out_normal)
			normals.append(out_normal)

			# Texture rotated 90°: swap (u,v) -> (v,u)
			var u = float(i)
			uvs.append(Vector2(0, u))
			uvs.append(Vector2(0.33, u))
			uvs.append(Vector2(0.66, u))
			uvs.append(Vector2(1.0, u))

		# Quads between station i and i+1 (4 faces: inner, top, outer, bottom) - winding outward
		for i in range(n_stations - 1):
			var a = base_idx + i * 4
			var b = base_idx + (i + 1) * 4
			# Inner face (facing center)
			indices.append(a + 0)
			indices.append(b + 1)
			indices.append(a + 1)
			indices.append(a + 0)
			indices.append(b + 0)
			indices.append(b + 1)
			# Top face
			indices.append(a + 1)
			indices.append(b + 2)
			indices.append(a + 2)
			indices.append(a + 1)
			indices.append(b + 1)
			indices.append(b + 2)
			# Outer face
			indices.append(a + 2)
			indices.append(b + 3)
			indices.append(a + 3)
			indices.append(a + 2)
			indices.append(b + 2)
			indices.append(b + 3)
			# Bottom face
			indices.append(a + 3)
			indices.append(b + 0)
			indices.append(a + 0)
			indices.append(a + 3)
			indices.append(b + 3)
			indices.append(b + 0)


## Add stavn pynt (stem tip) - curve from stem top UP to decorative tip (+Y)
## Base at stern_top/bow_top (gunwale), tip at stern_pynt_tip/bow_pynt_tip
## Mesh: rectangular cross-sections along curve, tapered (thick base, thin tip)
static func _add_stem_point_mesh(
	vertices: PackedVector3Array,
	normals: PackedVector3Array,
	uvs: PackedVector2Array,
	indices: PackedInt32Array,
	beam: float,
	cd: ShipCurveData
) -> void:
	# Cross-section dimensions - match keel dimensions at start
	var keel_thickness = beam * 0.04
	var keel_height = beam * 0.08
	var half_kt = keel_thickness * 0.5
	var half_kh = keel_height * 0.5
	
	# Number of segments along the curve (~1/4 of original for lighter mesh)
	var curve_segments = 4
	
	for end in range(2):  # 0 = stern, 1 = bow
		var is_bow = (end == 1)
		# Stavn pynt: curve from base (just below gunwale, meets bordgang) UP to tip
		var start_point: Vector3
		var end_point: Vector3
		var ctrl1: Vector3
		var ctrl2: Vector3
		
		if is_bow:
			start_point = cd.bow_pynt_base
			end_point = cd.bow_pynt_tip
			ctrl1 = cd.bow_pynt_ctrl1
			ctrl2 = cd.bow_pynt_ctrl2
		else:
			start_point = cd.stern_pynt_base
			end_point = cd.stern_pynt_tip
			ctrl1 = cd.stern_pynt_ctrl1
			ctrl2 = cd.stern_pynt_ctrl2
		
		# Generate points along the Bezier curve (base t=0 → tip t=1, upward in Y)
		var curve_points: Array[Vector3] = []
		for i in range(curve_segments + 1):
			var t = float(i) / float(curve_segments)
			var pt = BezierUtils.point(start_point, ctrl1, ctrl2, end_point, t)
			curve_points.append(pt)
		
		# Offset: base at stem (no gap), tip slightly forward so pynt matches stavn and sits right
		var offset_dir = Vector3(1.0, 0.0, 0.0) if is_bow else Vector3(-1.0, 0.0, 0.0)
		var stem_offset_max = beam * 0.04  # Tip offset; base = 0 so pynt meets stem seamlessly
		var outward = offset_dir
		
		# Build mesh with rectangular cross-sections; tangent points UP (tip in +Y)
		var base_idx = vertices.size()
		var prev_right = Vector3.ZERO
		
		for i in range(curve_points.size()):
			var t_along = float(i) / float(max(1, curve_points.size() - 1))
			# Ramp offset 0 at base (match stem) → max at tip (slight forward)
			var offset_amount = stem_offset_max * t_along
			var p = curve_points[i] + offset_dir * offset_amount
			
			var t = float(i) / float(max(1, curve_points.size() - 1))
			var tangent = BezierUtils.tangent(start_point, ctrl1, ctrl2, end_point, t).normalized()
			
			if tangent.length_squared() < 0.0001:
				tangent = Vector3(0, 1, 0)
			# Cross-section: "up" = outward (face of stem); "right" = width (Z)
			var up = outward - tangent * outward.dot(tangent)
			if up.length_squared() < 0.0001:
				up = Vector3(0, 1, 0) - tangent * Vector3(0, 1, 0).dot(tangent)
			up = up.normalized()
			if up.dot(outward) < 0:
				up = -up
			var right = tangent.cross(up).normalized()
			if right.length_squared() < 0.0001:
				right = Vector3(0, 0, 1)
			if prev_right != Vector3.ZERO and right.dot(prev_right) < 0:
				right = -right
				up = -up
			if up.dot(outward) < 0:
				up = -up
				right = -right
			prev_right = right
			
			# Taper: thick at base (t=0), thin at tip (t=1)
			var taper = 1.0 - t * 0.6
			var local_kt = half_kt * taper
			var local_kh = half_kh * taper
			
			# Rectangular cross-section: bottom = toward hull (-up), top = outward (+up)
			vertices.append(p - right * local_kt - up * local_kh)  # Bottom-left
			vertices.append(p + right * local_kt - up * local_kh)  # Bottom-right
			vertices.append(p + right * local_kt + up * local_kh)  # Top-right
			vertices.append(p - right * local_kt + up * local_kh)  # Top-left
			
			normals.append(-up)
			normals.append(-up)
			normals.append(up)
			normals.append(up)
			
			# UVs
			var u_val = t
			uvs.append(Vector2(u_val, 0.0))
			uvs.append(Vector2(u_val, 0.33))
			uvs.append(Vector2(u_val, 0.66))
			uvs.append(Vector2(u_val, 1.0))
		
		# Generate triangle indices (same structure as keel)
		for i in range(curve_points.size() - 1):
			var base = base_idx + i * 4
			var next_base = base_idx + (i + 1) * 4
			
			# Bottom face (-up)
			indices.append(base + 0); indices.append(base + 1); indices.append(next_base + 1)
			indices.append(base + 0); indices.append(next_base + 1); indices.append(next_base + 0)
			
			# Right face (+right)
			indices.append(base + 1); indices.append(base + 2); indices.append(next_base + 2)
			indices.append(base + 1); indices.append(next_base + 2); indices.append(next_base + 1)
			
			# Top face (+up)
			indices.append(base + 2); indices.append(base + 3); indices.append(next_base + 3)
			indices.append(base + 2); indices.append(next_base + 3); indices.append(next_base + 2)
			
			# Left face (-right)
			indices.append(base + 3); indices.append(base + 0); indices.append(next_base + 0)
			indices.append(base + 3); indices.append(next_base + 0); indices.append(next_base + 3)


## Deck is placed this many meters below the gunwale (ripe) at midship.
const DECK_OFFSET_BELOW_GUNWALE_M: float = 0.5

## Add deck mesh. Flat deck at constant Y.
## Deck is approximately DECK_OFFSET_BELOW_GUNWALE_M below the gunwale at midship.
static func _add_deck_mesh(
	vertices: PackedVector3Array,
	normals: PackedVector3Array,
	uvs: PackedVector2Array,
	indices: PackedInt32Array,
	rib_points_starboard: Array,
	rib_points_port: Array,
	_strake_count: int,
	_rib_segments: int,
	_beam: float,
	cd: ShipCurveData
) -> void:
	var rib_count = rib_points_starboard.size()
	if rib_count < 2:
		return
	
	# Deck height: fixed distance below gunwale at midship (ripe)
	var gunwale_y = cd.gunwale_y_center
	var keel_y = cd.keel_center.y
	var deck_y = gunwale_y - DECK_OFFSET_BELOW_GUNWALE_M
	# Clamp so deck stays within rib range (avoids empty deck on very small ships where 0.5 m would be below hull)
	var rib_bottom_y = keel_y + _beam * 0.08 * 0.5  # same as rib_bottom in hull build
	deck_y = clampf(deck_y, rib_bottom_y + 0.01, gunwale_y - 0.01)
	
	# Build deck edge points at constant Y; only use ribs so deck never sticks out at stem/bow
	var deck_starboard: Array = []
	var deck_port: Array = []

	for rib_i in range(rib_count):
		var pt_s = _rib_point_at_y(rib_points_starboard[rib_i] as Array, deck_y)
		var pt_p = _rib_point_at_y(rib_points_port[rib_i] as Array, deck_y)
		if pt_s != null and pt_p != null:
			deck_starboard.append(Vector3(pt_s.x, deck_y, pt_s.z))
			deck_port.append(Vector3(pt_p.x, deck_y, pt_p.z))

	var n_stations = deck_starboard.size()
	if n_stations < 2:
		# Fallback: minimal deck quad at center so surface is never empty (e.g. 1-rom with all ribs skipped)
		var cy = deck_y
		var half_z = _beam * 0.25
		var half_x = 0.5  # 1 m total length at center
		deck_starboard = [Vector3(-half_x, cy, half_z), Vector3(half_x, cy, half_z)]
		deck_port = [Vector3(-half_x, cy, -half_z), Vector3(half_x, cy, -half_z)]
		n_stations = 2
	
	var deck_normal_up = Vector3(0, 1, 0)
	var deck_normal_down = Vector3(0, -1, 0)
	
	for i in range(n_stations - 1):
		var s0_s = deck_starboard[i]
		var s0_p = deck_port[i]
		var s1_s = deck_starboard[i + 1]
		var s1_p = deck_port[i + 1]
		
		var base = vertices.size()
		# Top face (visible from above): starboard, port, port next, starboard next
		vertices.append(s0_s)
		vertices.append(s0_p)
		vertices.append(s1_p)
		vertices.append(s1_s)
		for _j in range(4):
			normals.append(deck_normal_up)
		# UV by segment index so texture repeats per spant-length (same as hull) with uv1_scale (1,1,1)
		var u0 = float(i)
		var u1 = float(i + 1)
		uvs.append(Vector2(u0, 0))
		uvs.append(Vector2(u0, 1))
		uvs.append(Vector2(u1, 1))
		uvs.append(Vector2(u1, 0))
		# Top tris
		indices.append(base + 0)
		indices.append(base + 1)
		indices.append(base + 2)
		indices.append(base + 0)
		indices.append(base + 2)
		indices.append(base + 3)
		
		# Bottom face (visible from inside hull)
		base = vertices.size()
		vertices.append(s0_s)
		vertices.append(s0_p)
		vertices.append(s1_p)
		vertices.append(s1_s)
		for _j in range(4):
			normals.append(deck_normal_down)
		uvs.append(Vector2(u0, 0))
		uvs.append(Vector2(u0, 1))
		uvs.append(Vector2(u1, 1))
		uvs.append(Vector2(u1, 0))
		indices.append(base + 0)
		indices.append(base + 2)
		indices.append(base + 1)
		indices.append(base + 0)
		indices.append(base + 3)
		indices.append(base + 2)


## Find point on rib curve (array of Vector3 from bottom to top) where Y equals target_y.
## Returns Vector3 with (x, target_y, z) or null if rib doesn't cross that height.
static func _rib_point_at_y(rib_segs: Array, target_y: float) -> Variant:
	if rib_segs.size() < 2:
		return null
	for seg_i in range(rib_segs.size() - 1):
		var p0 = rib_segs[seg_i] as Vector3
		var p1 = rib_segs[seg_i + 1] as Vector3
		if (target_y >= p0.y and target_y <= p1.y) or (target_y >= p1.y and target_y <= p0.y):
			var t = (target_y - p0.y) / (p1.y - p0.y) if abs(p1.y - p0.y) > 0.0001 else 0.0
			var x = lerp(p0.x, p1.x, t)
			var z = lerp(p0.z, p1.z, t)
			return Vector3(x, target_y, z)
	return null


## Compute outward-facing normal for a rib at a given segment index.
static func _strake_rib_normal(rib_points: Array, rib_i: int, seg_idx: int, rib_count: int, side_sign: float) -> Vector3:
	var rib_segs = rib_points[rib_i] as Array
	var pt: Vector3
	if rib_segs.size() <= seg_idx:
		pt = rib_segs[clamp(seg_idx, 0, rib_segs.size() - 1)] as Vector3 if rib_segs.size() > 0 else Vector3.ZERO
	else:
		pt = rib_segs[seg_idx] as Vector3
	var pt_below: Vector3
	if rib_segs.size() > seg_idx + 1:
		pt_below = rib_segs[seg_idx + 1] as Vector3
	else:
		pt_below = pt
	var tangent_rib = (pt - pt_below).normalized()
	var tangent_length = Vector3(1, 0, 0)
	if rib_i > 0 and rib_i < rib_count - 1:
		var prev_rib = rib_points[rib_i - 1] as Array
		var next_rib = rib_points[rib_i + 1] as Array
		if prev_rib.size() > seg_idx and next_rib.size() > seg_idx:
			tangent_length = ((next_rib[seg_idx] as Vector3) - (prev_rib[seg_idx] as Vector3)).normalized()
	var normal = tangent_rib.cross(tangent_length).normalized()
	if normal.z * side_sign < 0:
		normal = -normal
	return normal


## Helper: add 2 vertices per strake point (single layer, double-sided via CULL_DISABLED)
static func _add_strake_vertex_single(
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
	
	vertices.append(top_outer)
	vertices.append(bottom_outer)
	normals.append(normal)
	normals.append(normal)
	var v_top = float(strake_i) / float(strake_count)
	var v_bottom = float(strake_i + 1) / float(strake_count)
	uvs.append(Vector2(u, v_top))
	uvs.append(Vector2(u, v_bottom))
