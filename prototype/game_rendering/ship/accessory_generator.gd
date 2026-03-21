class_name ShipAccessoryGenerator
extends RefCounted
## Generates ship accessories: oars, shields, steering oar.
## Mast and rigging: see MastRiggingGenerator.
## Crew/figures: see scripts/people/ (FigureGenerator, ShipCrewPlacer).


## Create oars for the ship
static func create_oars(design: ShipDesignParams, cd: ShipCurveData) -> Node3D:
	var oars = Node3D.new()
	oars.name = "Oars"
	
	var dims = ShipDesignParams.calculate_dimensions(design.rib_count)
	var oar_pairs: int = dims["oar_pairs"]
	
	var oar_length = design.beam * 1.5
	var oar_inboard = oar_length * 0.3
	var oar_mat = ShipMaterials.oar_wood()
	
	# Use spine points for positioning; compress 10% toward mast (center)
	var stern_x = cd.stern_top.x
	var bow_x = cd.bow_top.x
	var center_x = (stern_x + bow_x) * 0.5
	var oar_start_x = lerp(stern_x * 0.85, center_x, 0.1)
	var oar_end_x = lerp(bow_x * 0.85, center_x, 0.1)
	
	for i in range(oar_pairs):
		var t = float(i + 0.5) / float(oar_pairs)
		var x = lerp(oar_start_x, oar_end_x, t)
		# Oar t along ship: 0.15..0.85 (compressed 10% toward center from 0.1..0.9)
		var ship_t = lerp(0.15, 0.85, t)
		var gunwale = cd.get_gunwale_at_t(ship_t)
		var gunwale_y = gunwale.y
		var half_width = gunwale.z
		
		var s_oar = _create_single_oar(oar_length, oar_inboard, oar_mat, true)
		s_oar.position = Vector3(x, gunwale_y, half_width)   # styrbord = +Z
		oars.add_child(s_oar)
		
		var p_oar = _create_single_oar(oar_length, oar_inboard, oar_mat, false)
		p_oar.position = Vector3(x, gunwale_y, -half_width)  # babord = -Z
		oars.add_child(p_oar)
	
	return oars


static func _create_single_oar(total_length: float, inboard: float, mat: StandardMaterial3D, is_starboard: bool) -> Node3D:
	var oar_root = Node3D.new()
	oar_root.name = "Oar"
	
	var outboard = total_length - inboard
	var z_dir = 1.0 if is_starboard else -1.0  # styrbord +Z, babord -Z
	var tilt_angle = deg_to_rad(25)
	
	var shaft = MeshInstance3D.new()
	var shaft_mesh = CylinderMesh.new()
	shaft_mesh.height = total_length
	shaft_mesh.top_radius = 0.025
	shaft_mesh.bottom_radius = 0.035
	shaft_mesh.radial_segments = 6
	shaft.mesh = shaft_mesh
	shaft.material_override = mat
	shaft.rotation.x = deg_to_rad(90)
	
	var shaft_center_offset = (total_length / 2.0 - inboard)
	shaft.position.z = z_dir * shaft_center_offset
	oar_root.add_child(shaft)
	
	var blade = MeshInstance3D.new()
	var blade_mesh = BoxMesh.new()
	blade_mesh.size = Vector3(0.12, 0.02, 0.5)
	blade.mesh = blade_mesh
	blade.material_override = mat
	blade.position.z = z_dir * (outboard - 0.25)
	oar_root.add_child(blade)
	
	oar_root.rotation.x = tilt_angle * z_dir
	return oar_root


## Plank color/AO like hull, but no normal/height maps: procedural UV breaks tangent space,
## which inverts lighting (bright in shadow, dark in sun) when T_Wood_Normal is sampled.
static func _steering_oar_hull_material(wood_id: int) -> StandardMaterial3D:
	var base: StandardMaterial3D
	if wood_id > 0:
		base = ShipMaterials.hull_planks_variant(wood_id, "ships")
	else:
		base = ShipMaterials.hull_planks()
	var mat: StandardMaterial3D = base.duplicate()
	mat.normal_enabled = false
	mat.heightmap_enabled = false
	return mat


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


## Create steering oar (styrror) on starboard: one continuous OarBody mesh + tiller; hull plank texture.
static func create_steering_oar(design: ShipDesignParams, cd: ShipCurveData, wood_id: int = 0) -> Node3D:
	var root: Node3D = Node3D.new()
	root.name = "SteeringOar"
	var mat: StandardMaterial3D = _steering_oar_hull_material(wood_id)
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
