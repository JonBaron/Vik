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

	# Keel and strakes share these stations so the garboard lands exactly on the keel's vertices
	var stations := _hull_stations(rib_count)

	# -------- SURFACE 0: KEEL (spine) --------
	var keel_buf := MeshBuffer.new()
	_build_spine_mesh(keel_buf, beam, cd, stations)
	var mesh = ArrayMesh.new()
	var arr_k = []
	arr_k.resize(Mesh.ARRAY_MAX)
	arr_k[Mesh.ARRAY_VERTEX] = keel_buf.vertices
	arr_k[Mesh.ARRAY_NORMAL] = keel_buf.normals
	arr_k[Mesh.ARRAY_TEX_UV] = keel_buf.uvs
	arr_k[Mesh.ARRAY_TANGENT] = keel_buf.tangents
	arr_k[Mesh.ARRAY_INDEX] = keel_buf.indices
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
	# Ribs start a rib-thickness above the keel so they stay inside the garboard, which closes onto the keel
	var rib_lift: float = half_kh + rib_thickness
	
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
		
		var rib_bottom = spine_pt + Vector3(0, rib_lift, 0)
		var rib_top_s = Vector3(spine_pt.x, top_y, top_z)   # Starboard top (styrbord = +Z)
		var rib_top_p = Vector3(spine_pt.x, top_y, -top_z)  # Port top (babord = -Z)
		var rib_height = top_y - rib_bottom.y
		
		# Skip if rib would be too short or inverted
		if rib_height < 0.1:
			rib_points_starboard.append([])
			rib_points_port.append([])
			continue
		
		var section_s := _section_ctrl(cd, rib_t, 1.0, rib_bottom)
		var section_p := _section_ctrl(cd, rib_t, -1.0, rib_bottom)
		var rib_p1_s: Vector3 = section_s[1]
		var rib_p2_s: Vector3 = section_s[2]
		var rib_p1_p: Vector3 = section_p[1]
		var rib_p2_p: Vector3 = section_p[2]
		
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
	
	# Ribs carry no tangent data; strakes below need tangents for the normal/height maps
	var tangents = PackedFloat32Array()
	for _i in range(vertices.size()):
		tangents.append_array([1.0, 0.0, 0.0, 1.0])

	# Strakes (bordganger), clinker-built; the top strake goes to its own surface for paint override
	var hull_buf := MeshBuffer.new()
	hull_buf.vertices = vertices
	hull_buf.normals = normals
	hull_buf.uvs = uvs
	hull_buf.tangents = tangents
	hull_buf.indices = indices
	var top_buf := MeshBuffer.new()
	var strake_count: int = max(4, int(rib_count / 1.5))
	_add_clinker_strakes(hull_buf, top_buf, cd, rib_count, strake_count, beam, stations)
	vertices = hull_buf.vertices
	normals = hull_buf.normals
	uvs = hull_buf.uvs
	tangents = hull_buf.tangents
	indices = hull_buf.indices
	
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
	arr_h[Mesh.ARRAY_TANGENT] = tangents
	arr_h[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr_h)
	
	# -------- SURFACE 2: TOP STRAKE ONLY (for paint color override) --------
	var arr_ts = []
	arr_ts.resize(Mesh.ARRAY_MAX)
	arr_ts[Mesh.ARRAY_VERTEX] = top_buf.vertices
	arr_ts[Mesh.ARRAY_NORMAL] = top_buf.normals
	arr_ts[Mesh.ARRAY_TEX_UV] = top_buf.uvs
	arr_ts[Mesh.ARRAY_TANGENT] = top_buf.tangents
	arr_ts[Mesh.ARRAY_INDEX] = top_buf.indices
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


## Keel/stem post: rectangular section swept along the spine at the shared stations, one quad strip per face.
static func _build_spine_mesh(out: MeshBuffer, beam: float, cd: ShipCurveData, stations: PackedFloat32Array) -> void:
	var half_kt := beam * KEEL_HALF_THICKNESS
	var half_kh := beam * KEEL_HALF_HEIGHT
	var n := stations.size()
	var right := Vector3(0, 0, 1)
	var frames: Array = []
	var vs := PackedFloat32Array()
	var run := 0.0
	for j in range(n):
		var frame := _keel_frame(cd, stations[j])
		if j > 0:
			run += (frame[0] as Vector3).distance_to(frames[j - 1][0])
		frames.append(frame)
		vs.append(run / (beam * 0.5))
	# Faces around the section as corner pairs in (right, up) units: bottom, starboard, top, port
	var faces := [[Vector2(-1, -1), Vector2(1, -1)], [Vector2(1, -1), Vector2(1, 1)], [Vector2(1, 1), Vector2(-1, 1)], [Vector2(-1, 1), Vector2(-1, -1)]]
	for face in faces:
		var a: Vector2 = face[0]
		var b: Vector2 = face[1]
		var mid := (a + b) * 0.5
		var start := out.vertices.size()
		for j in range(n):
			var p: Vector3 = frames[j][0]
			var up: Vector3 = frames[j][1]
			var facing := (right * mid.x + up * mid.y).normalized()
			var across := right * (b.x - a.x) + up * (b.y - a.y)
			var along: Vector3 = (frames[mini(j + 1, n - 1)][0] as Vector3) - (frames[maxi(j - 1, 0)][0] as Vector3)
			_push_vertex(out, p + right * (half_kt * a.x) + up * (half_kh * a.y), facing, Vector2(0.0, vs[j]), across, along)
			_push_vertex(out, p + right * (half_kt * b.x) + up * (half_kh * b.y), facing, Vector2(1.0, vs[j]), across, along)
		for j in range(n - 1):
			var i0 := start + j * 2
			_push_quad(out, i0, i0 + 1, i0 + 3, i0 + 2, out.normals[i0])


## Spine point and the keel's "up" (toward the hull interior: +Y along the keel, aft at the bow stem, forward at the stern).
## The spine lies in the XY plane, so the keel's sideways axis is always +Z.
static func _keel_frame(cd: ShipCurveData, t: float) -> Array:
	var up := Vector3(0, 0, 1).cross(cd.get_spine_tangent(t))
	return [cd.get_spine_point(t), up.normalized() if up.length_squared() > 1e-10 else Vector3.UP]


## Stations along the spine shared by keel and strakes, cosine-spaced so they are denser toward the stems.
static func _hull_stations(rib_count: int) -> PackedFloat32Array:
	var n := clampi(rib_count * STRAKE_STATIONS_PER_RIB, STRAKE_MIN_STATIONS, STRAKE_MAX_STATIONS) + 1
	var ts := PackedFloat32Array()
	for j in range(n):
		ts.append(0.5 - 0.5 * cos(PI * float(j) / float(n - 1)))
	return ts


## Lower Bezier control point pushes this fraction of the half-beam outward (fullness of the bilge).
const SECTION_BULGE: float = 0.5
## Stations along the hull per rib for the strakes, clamped to a range; spaced denser toward the stems.
const STRAKE_STATIONS_PER_RIB: int = 4
const STRAKE_MIN_STATIONS: int = 40
const STRAKE_MAX_STATIONS: int = 100
## Narrow strakes (many of them) need only one vertex row across; wide ones get two to follow the bilge curve.
const STRAKE_ROWS_WIDE: int = 2
const STRAKE_COUNT_NARROW: int = 12
## Each strake laps over the next one below by this fraction of a strake width (klinkbygging).
const STRAKE_LAP_OVERLAP: float = 0.25
## Planking stands off the frames except where it closes onto the keel and stem: across the garboard toward
## the keel, and within this fraction of t at each stem (hood ends lie flush against the stem post).
const STEM_HOOD_T: float = 0.06
const KEEL_HALF_THICKNESS: float = 0.02  # × beam
const KEEL_HALF_HEIGHT: float = 0.04  # × beam


## Bezier control points (bottom → top) of the hull cross-section at spine parameter t, on one side,
## from `bottom` up to the gunwale. Ribs and strakes share the shape so the planking follows the frames.
static func _section_ctrl(cd: ShipCurveData, t: float, side_sign: float, bottom: Vector3) -> Array:
	var spine := cd.get_spine_point(t)
	var top_y := cd.get_gunwale_point(t).y
	var half_w := cd.get_width_at_t(t)
	var top := Vector3(spine.x, top_y, side_sign * half_w)
	var h := top_y - bottom.y
	return [
		bottom,
		bottom + Vector3(0, h * 0.4, side_sign * half_w * SECTION_BULGE),
		top + Vector3(0, -h * 0.2, side_sign * half_w * 0.1),
		top,
	]


## Growable surface arrays (packed arrays inside an Array are copied on write, so they can't be shared that way).
class MeshBuffer:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var tangents := PackedFloat32Array()
	var indices := PackedInt32Array()


## One hull cross-section, looked up by girth fraction (0 = gunwale, 1 = keel) at equal arc length,
## so strakes get equal widths regardless of how the Bezier parameter is distributed.
class HullSection:
	const SAMPLES: int = 32
	var ctrl: Array
	var girth: float = 0.0
	var _u := PackedFloat32Array()
	var _len := PackedFloat32Array()

	func _init(p_ctrl: Array) -> void:
		ctrl = p_ctrl
		var prev: Vector3 = ctrl[3]
		_u.append(1.0)
		_len.append(0.0)
		for i in range(1, SAMPLES + 1):
			var u := 1.0 - float(i) / float(SAMPLES)
			var p := BezierUtils.point(ctrl[0], ctrl[1], ctrl[2], ctrl[3], u)
			girth += p.distance_to(prev)
			prev = p
			_u.append(u)
			_len.append(girth)
		for i in range(_len.size()):
			_len[i] = _len[i] / girth if girth > 0.0001 else float(i) / float(SAMPLES)

	func point(sigma: float) -> Vector3:
		sigma = clampf(sigma, 0.0, 1.0)
		var i := 1
		while i < SAMPLES and _len[i] < sigma:
			i += 1
		var a := _len[i - 1]
		var f := (sigma - a) / (_len[i] - a) if _len[i] > a else 0.0
		return BezierUtils.point(ctrl[0], ctrl[1], ctrl[2], ctrl[3], lerpf(_u[i - 1], _u[i], f))


## Clinker planking: each strake is its own band whose lower edge stands proud of the strake below by `lap`,
## with a narrow underside face along the lap so every plank edge catches light and shadow.
## Sampled directly from the continuous hull surface (not only at the ribs) so planks bend smoothly to the stems.
## Strake 0 (at the gunwale) goes to `top`, the rest to `hull`.
static func _add_clinker_strakes(hull: MeshBuffer, top: MeshBuffer, cd: ShipCurveData, rib_count: int,
		strake_count: int, beam: float, ts: PackedFloat32Array) -> void:
	var base_off := beam * 0.03  # keeps the ribs hidden behind the planking
	var lap := beam * 0.02
	var half_kt := beam * KEEL_HALF_THICKNESS
	var half_kh := beam * KEEL_HALF_HEIGHT
	var w := 1.0 / float(strake_count)
	var span := w * (1.0 + STRAKE_LAP_OVERLAP)
	var repeat_len := cd.length / float(rib_count + 1)  # one texture repeat per rib spacing, as before
	var n_st := ts.size()
	var rows := 1 if strake_count >= STRAKE_COUNT_NARROW else STRAKE_ROWS_WIDE

	# Girth fractions of every vertex row, shared by all stations
	var sigmas := PackedFloat32Array()
	for k in range(strake_count):
		for r in range(rows + 1):
			sigmas.append(minf(1.0, k * w + span * float(r) / float(rows)))
	var n_rows := sigmas.size()

	for side_sign in [1.0, -1.0]:
		# Base surface samples [station][row]: position, girth direction (toward keel), girth length
		var pos: Array = []
		var gir: Array = []
		var girth_len := PackedFloat32Array()
		for j in range(n_st):
			# Garboard edge = the keel's upper side corner at this station
			var frame := _keel_frame(cd, ts[j])
			var keel_corner: Vector3 = frame[0] + Vector3(0, 0, side_sign * half_kt) + (frame[1] as Vector3) * half_kh
			var section := HullSection.new(_section_ctrl(cd, ts[j], side_sign, keel_corner))
			girth_len.append(section.girth)
			var prow := PackedVector3Array()
			var grow := PackedVector3Array()
			for q in range(n_rows):
				prow.append(section.point(sigmas[q]))
				grow.append(section.point(sigmas[q] + 0.01) - section.point(sigmas[q] - 0.01))
			pos.append(prow)
			gir.append(grow)

		# Outward normals; the degenerate stem-top stations borrow from their neighbour
		var nrm: Array = []
		for j in range(n_st):
			var nrow := PackedVector3Array()
			var j0 := maxi(j - 1, 0)
			var j1 := mini(j + 1, n_st - 1)
			for q in range(n_rows):
				var along: Vector3 = pos[j1][q] - pos[j0][q]
				var n: Vector3 = along.cross(gir[j][q]) * -side_sign
				nrow.append(n.normalized() if n.length_squared() > 1e-12 else Vector3.ZERO)
			nrm.append(nrow)
		for q in range(n_rows):
			for j in [0, n_st - 1]:
				var src := 1 if j == 0 else n_st - 2
				if (nrm[j][q] as Vector3) == Vector3.ZERO or (gir[j][q] as Vector3).length_squared() < 1e-10:
					nrm[j][q] = nrm[src][q]
					gir[j][q] = gir[src][q]

		# Texture V runs along each row by arc length
		var vcoord: Array = []
		for j in range(n_st):
			var vrow := PackedFloat32Array()
			for q in range(n_rows):
				var v: float = 0.0 if j == 0 else (vcoord[j - 1][q] + (pos[j][q] as Vector3).distance_to(pos[j - 1][q]) / repeat_len)
				vrow.append(v)
			vcoord.append(vrow)

		for k in range(strake_count):
			var out: MeshBuffer = top if k == 0 else hull
			var q0 := k * (rows + 1)
			var band_start := out.vertices.size()
			for r in range(rows + 1):
				var q := q0 + r
				var lam := float(r) / float(rows)
				for j in range(n_st):
					var n: Vector3 = nrm[j][q]
					var g: Vector3 = (gir[j][q] as Vector3).normalized()
					var tilt := clampf(lap / maxf(girth_len[j] * span, 0.001), 0.0, 0.5)
					var shade_n := (n - g * tilt).normalized()
					var p: Vector3 = pos[j][q] + n * ((base_off + lap * lam) * _standoff(sigmas[q], ts[j], w))
					var u := k + (sigmas[q] - k * w) / w
					_push_vertex(out, p, shade_n, Vector2(u, vcoord[j][q]), g, pos[mini(j + 1, n_st - 1)][q] - pos[maxi(j - 1, 0)][q])
			for r in range(rows):
				for j in range(n_st - 1):
					var a := band_start + r * n_st + j
					var c := band_start + (r + 1) * n_st + j
					_push_quad(out, a, a + 1, c + 1, c, nrm[j][q0 + r])

			# Underside of the lap: from this plank's lower edge in to the plank below
			if k == strake_count - 1:
				continue
			var q_edge := q0 + rows
			var inner_off := base_off + lap * (STRAKE_LAP_OVERLAP / (1.0 + STRAKE_LAP_OVERLAP))
			var edge_start := out.vertices.size()
			for depth in [base_off + lap, inner_off]:
				for j in range(n_st):
					var n: Vector3 = nrm[j][q_edge]
					var g: Vector3 = (gir[j][q_edge] as Vector3).normalized()
					var p: Vector3 = pos[j][q_edge] + n * (depth * _standoff(sigmas[q_edge], ts[j], w))
					var u := k + 1.0 + STRAKE_LAP_OVERLAP + (0.0 if depth == inner_off else 0.02)
					_push_vertex(out, p, g, Vector2(u, vcoord[j][q_edge]), n, pos[mini(j + 1, n_st - 1)][q_edge] - pos[maxi(j - 1, 0)][q_edge])
			for j in range(n_st - 1):
				var a := edge_start + j
				var c := edge_start + n_st + j
				_push_quad(out, a, a + 1, c + 1, c, (gir[j][q_edge] as Vector3).normalized())


## Scale for the planking's offset off the frames: 0 where it meets the keel (garboard edge) and at the stem ends.
## Same factor for every layer at a point, so the laps keep their order.
static func _standoff(sigma: float, t: float, strake_w: float) -> float:
	return (1.0 - smoothstep(1.0 - strake_w, 1.0, sigma)) * smoothstep(0.0, STEM_HOOD_T, minf(t, 1.0 - t))


## along_v: direction of increasing V, used to pick the bitangent sign.
static func _push_vertex(out: MeshBuffer, p: Vector3, n: Vector3, uv: Vector2, tangent_dir: Vector3, along_v: Vector3) -> void:
	out.vertices.append(p)
	out.normals.append(n)
	out.uvs.append(uv)
	var tg := tangent_dir - n * tangent_dir.dot(n)
	tg = tg.normalized() if tg.length_squared() > 1e-12 else Vector3.RIGHT
	var bw := 1.0 if n.cross(tg).dot(along_v) >= 0.0 else -1.0
	out.tangents.append_array([tg.x, tg.y, tg.z, bw])


## Quad a-b-c-d as two triangles, wound so the front face points along `facing` (Godot: clockwise = front).
static func _push_quad(out: MeshBuffer, a: int, b: int, c: int, d: int, facing: Vector3) -> void:
	var face_n := (out.vertices[b] - out.vertices[a]).cross(out.vertices[c] - out.vertices[a])
	if face_n.dot(facing) > 0.0:
		out.indices.append_array([a, c, b, a, d, c])
	else:
		out.indices.append_array([a, b, c, a, c, d])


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
