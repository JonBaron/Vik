class_name ShipAccessoryGenerator
extends RefCounted
## Generates ship accessories: oars, shields, steering oar.
## Mast and rigging: see MastRiggingGenerator.
## Crew/figures: see game_rendering/people/ (HumanGenerator, ShipCrewPlacer).


## Create oars for the ship
## oar_mat: ShipWoodTextureGenerator.oar_material for the ship.
static func create_oars(design: ShipDesignParams, cd: ShipCurveData, oar_mat: StandardMaterial3D) -> Node3D:
	var oars = Node3D.new()
	oars.name = "Oars"
	
	var oar_length := oar_length_for(design)
	var oar_inboard = oar_length * 0.3
	
	for station: Vector3 in oar_stations(design, cd):
		var s_oar = _create_single_oar(oar_length, oar_inboard, oar_mat, true)
		s_oar.position = station   # styrbord = +Z
		oars.add_child(s_oar)
		
		var p_oar = _create_single_oar(oar_length, oar_inboard, oar_mat, false)
		p_oar.position = Vector3(station.x, station.y, -station.z)  # babord = -Z
		oars.add_child(p_oar)
	
	return oars


static func oar_length_for(design: ShipDesignParams) -> float:
	return design.beam * 1.5


## Oarlock (åregaffel) on the top strake: a base block with two prongs either side of the oar.
const OARLOCK_BASE := Vector3(0.12, 0.025, 0.07)
const OARLOCK_PRONG := Vector3(0.025, 0.09, 0.03)
const OAR_RADIUS_AT_LOCK: float = 0.03
const OAR_TILT_DEG: float = 25.0


## Middle of the sheer strake's top edge (starboard) for each oar pair, where the oarlock sits.
static func oar_rest_points(design: ShipDesignParams, cd: ShipCurveData) -> Array[Vector3]:
	var dims = ShipDesignParams.calculate_dimensions(design.rib_count)
	var oar_pairs: int = dims["oar_pairs"]
	var points: Array[Vector3] = []
	for i in range(oar_pairs):
		var ship_t := oar_ship_t(i, oar_pairs, design.length)
		var top := HullMeshGenerator.gunwale_top(cd, design.beam, ship_t, 1.0)
		points.append((top["outer"] + top["inner"]) * 0.5)
	return points


## Oar pairs sit about a metre apart (one per rom) around midships, inside 0.15..0.85 of the hull.
const OAR_SPACING: float = 1.0


static func oar_ship_t(i: int, oar_pairs: int, ship_length: float) -> float:
	var step := minf(OAR_SPACING / maxf(ship_length, 0.1), 0.7 / float(oar_pairs))
	return 0.5 + (float(i) - float(oar_pairs - 1) * 0.5) * step


## Starboard oar pivot for each oar pair: the shaft rests in the oarlock on the top strake,
## lifted so the outboard part (tilting down) clears the oarlock base.
static func oar_stations(design: ShipDesignParams, cd: ShipCurveData) -> Array[Vector3]:
	var lift := OARLOCK_BASE.y + OAR_RADIUS_AT_LOCK \
		+ OARLOCK_BASE.z * 0.5 * tan(deg_to_rad(OAR_TILT_DEG))
	var stations: Array[Vector3] = []
	for p in oar_rest_points(design, cd):
		stations.append(p + Vector3(0, lift, 0))
	return stations


## One mesh with an oarlock at every oar position on both sides; uses the hull material.
static func create_oarlocks(design: ShipDesignParams, cd: ShipCurveData, hull_mat: Material) -> MeshInstance3D:
	var base := BoxMesh.new()
	base.size = OARLOCK_BASE
	var prong := BoxMesh.new()
	prong.size = OARLOCK_PRONG
	var prong_x := OAR_RADIUS_AT_LOCK + OARLOCK_PRONG.x * 0.5 + 0.004
	var st := SurfaceTool.new()
	for p in oar_rest_points(design, cd):
		for side in [1.0, -1.0]:
			var at := Vector3(p.x, p.y, side * p.z)
			st.append_from(base, 0, Transform3D(Basis(), at + Vector3(0, OARLOCK_BASE.y * 0.5, 0)))
			for fx in [-1.0, 1.0]:
				# Prongs lean slightly outward along the ship, like a fork
				var basis := Basis(Vector3.BACK, deg_to_rad(-10.0 * fx))
				var c := at + Vector3(fx * prong_x, OARLOCK_BASE.y + OARLOCK_PRONG.y * 0.5, 0)
				st.append_from(prong, 0, Transform3D(basis, c))
	var mi := MeshInstance3D.new()
	mi.name = "Oarlocks"
	mi.mesh = st.commit()
	mi.material_override = hull_mat
	return mi


static func _create_single_oar(total_length: float, inboard: float, mat: StandardMaterial3D, is_starboard: bool) -> Node3D:
	var oar_root = Node3D.new()
	oar_root.name = "Oar"
	var z_dir = 1.0 if is_starboard else -1.0  # styrbord +Z, babord -Z
	var tilt := deg_to_rad(OAR_TILT_DEG)
	_build_oar(oar_root, Vector3(0.0, -sin(tilt), z_dir * cos(tilt)), inboard, total_length, mat)
	return oar_root


## Re-aims an oar (pivot = its position, in the oarlock) so its handle ends just past `grip`
## (the rower's hands, same space as the oar's position). Total length is kept.
static func aim_oar(oar_root: Node3D, grip: Vector3, total_length: float, mat: StandardMaterial3D) -> void:
	var to_out := oar_root.position - grip
	if to_out.length() < 0.2:
		return
	_build_oar(oar_root, to_out.normalized(), to_out.length() + OAR_HANDLE_PAST_GRIP, total_length, mat)


## Space between the hands and the handle end.
const OAR_HANDLE_PAST_GRIP: float = 0.12


## Oar geometry along local +Z (outboard), pivot at the origin, handle at -inboard;
## the root is turned so local +Z points along `out_dir`.
static func _build_oar(oar_root: Node3D, out_dir: Vector3, inboard: float, total_length: float, mat: StandardMaterial3D) -> void:
	for c in oar_root.get_children():
		oar_root.remove_child(c)
		c.queue_free()
	var outboard := total_length - inboard

	var shaft = MeshInstance3D.new()
	var shaft_mesh = CylinderMesh.new()
	shaft_mesh.height = total_length
	shaft_mesh.top_radius = 0.025
	shaft_mesh.bottom_radius = 0.035
	shaft_mesh.radial_segments = 6
	shaft.mesh = shaft_mesh
	shaft.material_override = mat
	shaft.rotation.x = deg_to_rad(90)
	shaft.position.z = total_length / 2.0 - inboard
	oar_root.add_child(shaft)

	var blade = MeshInstance3D.new()
	var blade_mesh = BoxMesh.new()
	blade_mesh.size = Vector3(0.12, 0.02, 0.5)
	blade.mesh = blade_mesh
	blade.material_override = mat
	blade.position.z = outboard - 0.25
	oar_root.add_child(blade)

	var z := out_dir.normalized()
	var x := Vector3.UP.cross(z).normalized()
	oar_root.basis = Basis(x, z.cross(x), z)


## Build ArrayMesh from triangle list; smooths vertex normals from face normals.
static func _array_mesh_from_tris(
	vertices: PackedVector3Array,
	uvs: PackedVector2Array,
	indices: PackedInt32Array
) -> ArrayMesh:
	var normals: PackedVector3Array = PackedVector3Array()
	normals.resize(vertices.size())
	for i in range(normals.size()):
		normals[i] = Vector3.ZERO
	var t: int = 0
	while t < indices.size():
		var i0: int = indices[t]
		var i1: int = indices[t + 1]
		var i2: int = indices[t + 2]
		var e1: Vector3 = vertices[i1] - vertices[i0]
		var e2: Vector3 = vertices[i2] - vertices[i0]
		var fn: Vector3 = e1.cross(e2).normalized()
		normals[i0] += fn
		normals[i1] += fn
		normals[i2] += fn
		t += 3
	for i in range(normals.size()):
		normals[i] = normals[i].normalized()
	var surf: Array = []
	surf.resize(Mesh.ARRAY_MAX)
	surf[Mesh.ARRAY_VERTEX] = vertices
	surf[Mesh.ARRAY_NORMAL] = normals
	surf[Mesh.ARRAY_TEX_UV] = uvs
	surf[Mesh.ARRAY_INDEX] = indices
	var am: ArrayMesh = ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surf)
	return am


## UV for steering oar body (plank direction roughly along -Y on hull).
static func _steering_oar_body_uv(p: Vector3, uv_scale: float) -> Vector2:
	return Vector2((p.x + p.z) * 0.35 / uv_scale, -p.y / uv_scale)


## One continuous hull: stacked trapezoid rings along Y (shared edges, smooth join) + boss in same surface.
static func _build_steering_oar_unified_mesh(B: float, uv_s: float) -> ArrayMesh:
	var verts: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()
	# Slim profile (user feedback: still too thick with separate prisms)
	var zh_top: float = B * 0.0035
	var zh_bot: float = B * 0.0065
	# ~25% longer blade/shaft below gunwale (deeper in water)
	var depth_mul: float = 1.85
	var h1: float = B * 0.11 * depth_mul
	var h2: float = B * 0.13 * depth_mul
	var h3: float = B * 0.19 * depth_mul
	var y0: float = 0.0
	var y1: float = y0 - h1
	var y2: float = y1 - h2
	var y3: float = y2 - h3
	var ring_y: Array = [y0, y1, y2, y3]
	var n0: float = B * 0.027
	var p0: float = B * 0.033
	var n3: float = B * 0.058
	var p3: float = B * 0.092
	var n1: float = lerpf(n0, n3, 0.34)
	var p1: float = lerpf(p0, p3, 0.34)
	var n2: float = lerpf(n0, n3, 0.67)
	var p2: float = lerpf(p0, p3, 0.67)
	var ring_n: Array = [n0, n1, n2, n3]
	var ring_p: Array = [p0, p1, p2, p3]
	var ring_zh: Array = [
		zh_top,
		lerpf(zh_top, zh_bot, 0.34),
		lerpf(zh_top, zh_bot, 0.67),
		zh_bot
	]
	var R: int = ring_y.size()
	var base_ring: int = verts.size()
	for r in range(R):
		var y: float = float(ring_y[r])
		var hn: float = float(ring_n[r])
		var hp: float = float(ring_p[r])
		var zh: float = float(ring_zh[r])
		var corners: Array = [
			Vector3(-hn, y, -zh), Vector3(hn, y, -zh),
			Vector3(hp, y, zh), Vector3(-hp, y, zh)
		]
		for p in corners:
			verts.append(p)
			uvs.append(_steering_oar_body_uv(p, uv_s))
	# Top cap (+Y)
	indices.append_array([base_ring + 0, base_ring + 2, base_ring + 1, base_ring + 0, base_ring + 3, base_ring + 2])
	# Bottom cap (-Y)
	var b: int = base_ring + (R - 1) * 4
	indices.append_array([b + 0, b + 1, b + 2, b + 0, b + 2, b + 3])
	# Side quads between consecutive rings
	for r in range(R - 1):
		for c in range(4):
			var a: int = base_ring + r * 4 + c
			var bv: int = base_ring + r * 4 + ((c + 1) % 4)
			var d: int = base_ring + (r + 1) * 4 + c
			var e: int = base_ring + (r + 1) * 4 + ((c + 1) % 4)
			indices.append_array([a, d, e, a, e, bv])
	# --- Boss (same mesh), offset toward hull ---
	var off: Vector3 = Vector3(0, -B * 0.055, 0)
	var z_lo: float = -B * 0.03
	var z_hi: float = B * 0.01
	var y_lo_b: float = -B * 0.012
	var y_hi_b: float = B * 0.012
	var w_lo_h: float = B * 0.088
	var w_hi_h: float = B * 0.054
	var w_lo_o: float = B * 0.044
	var w_hi_o: float = B * 0.028
	var boss_pts: Array = [
		Vector3(-w_lo_h, y_lo_b, z_lo) + off, Vector3(w_lo_h, y_lo_b, z_lo) + off,
		Vector3(w_hi_h, y_hi_b, z_lo) + off, Vector3(-w_hi_h, y_hi_b, z_lo) + off,
		Vector3(-w_lo_o, y_lo_b, z_hi) + off, Vector3(w_lo_o, y_lo_b, z_hi) + off,
		Vector3(w_hi_o, y_hi_b, z_hi) + off, Vector3(-w_hi_o, y_hi_b, z_hi) + off
	]
	var vb: int = verts.size()
	for p in boss_pts:
		verts.append(p)
		uvs.append(Vector2((p.x + p.y) * 0.4 / uv_s, p.z / uv_s))
	indices.append_array([vb + 0, vb + 2, vb + 1, vb + 0, vb + 3, vb + 2])
	indices.append_array([vb + 4, vb + 5, vb + 6, vb + 4, vb + 6, vb + 7])
	indices.append_array([vb + 0, vb + 4, vb + 5, vb + 0, vb + 5, vb + 1])
	indices.append_array([vb + 3, vb + 2, vb + 6, vb + 3, vb + 6, vb + 7])
	indices.append_array([vb + 0, vb + 3, vb + 7, vb + 0, vb + 7, vb + 4])
	indices.append_array([vb + 1, vb + 5, vb + 6, vb + 1, vb + 6, vb + 2])
	return _array_mesh_from_tris(verts, uvs, indices)


## Create steering oar (styrror) on starboard: one continuous OarBody mesh + tiller, in the oar material.
static func create_steering_oar(design: ShipDesignParams, cd: ShipCurveData, mat: StandardMaterial3D) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "SteeringOar"
	var B: float = design.beam
	var uv_s: float = maxf(B, 0.15)

	var t_stern: float = 0.15
	var gunwale_pt: Vector3 = cd.get_gunwale_point(t_stern)
	var gunwale_at: Dictionary = cd.get_gunwale_at_t(t_stern)
	var raise_y: float = (cd.gunwale_y_center - cd.keel_center.y) * 0.10
	root.position = Vector3(gunwale_pt.x, gunwale_at["y"] + raise_y, gunwale_at["z"] * 1.02)
	root.rotation.z = deg_to_rad(-30)

	var body: MeshInstance3D = MeshInstance3D.new()
	body.name = "OarBody"
	body.mesh = _build_steering_oar_unified_mesh(B, uv_s)
	body.material_override = mat
	root.add_child(body)

	var tiller: MeshInstance3D = MeshInstance3D.new()
	tiller.name = "Tiller"
	var cyl: CylinderMesh = CylinderMesh.new()
	var tiller_len: float = B * 0.34
	cyl.height = tiller_len
	cyl.top_radius = B * 0.021
	cyl.bottom_radius = B * 0.021
	cyl.radial_segments = 10
	tiller.mesh = cyl
	tiller.material_override = mat
	# Cylinder default axis +Y → rotation.x = -π/2 gives axis along parent -Z (inn mot skipet på styrbord).
	# Sentrum forskjøvet -t_len/2 på Z slik at +Z-enden av sylinderen (ved skaftets topp, y≈0) er rotasjonspunkt mot åren.
	tiller.rotation = Vector3(-PI * 0.5, 0.0, 0.0)
	tiller.position = Vector3(0.0, B * 0.012, -tiller_len * 0.5)
	root.add_child(tiller)

	return root


## Create shields along the gunwale
static func create_shields(design: ShipDesignParams, cd: ShipCurveData) -> Node3D:
	var shields = Node3D.new()
	shields.name = "Shields"
	
	var dims = ShipDesignParams.calculate_dimensions(design.rib_count)
	var count: int = dims["oar_pairs"]
	
	var radius = 0.2 + design.rib_count * 0.008
	var colors = [Color(0.7, 0.15, 0.1), Color(0.8, 0.75, 0.2)]
	var color1 = colors[design.rib_count % 2]
	var color2 = colors[(design.rib_count + 1) % 2]
	
	for i in range(count):
		var t = lerp(0.1, 0.9, float(i + 1.0) / float(count + 1))
		var spine_pt = cd.get_spine_point(t)
		var gunwale = cd.get_gunwale_at_t(t)
		var x = spine_pt.x
		var y = gunwale.y * 1.05
		var half_width = gunwale.z
		var color = color1 if (i % 2 == 0) else color2
		
		var s_shield = _create_shield_mesh(radius, color)
		s_shield.position = Vector3(x, y, half_width + 0.05)  # styrbord = +Z
		s_shield.rotation.x = deg_to_rad(90)
		shields.add_child(s_shield)
		
		var p_shield = _create_shield_mesh(radius, color)
		p_shield.position = Vector3(x, y, -half_width - 0.05)  # babord = -Z
		p_shield.rotation.x = deg_to_rad(-90)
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
	
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.6
	shield.material_override = mat
	
	return shield
