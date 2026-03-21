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


## Same hull plank material as UnifiedHull (texture + normal when available).
static func _steering_oar_hull_material(wood_id: int) -> StandardMaterial3D:
	if wood_id > 0:
		return ShipMaterials.hull_planks_variant(wood_id, "ships")
	return ShipMaterials.hull_planks()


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


## Trapezoidal prism: parallel edges along X at z = ±z_half; extruded from y_top to y_bottom (y_top > y_bottom).
static func _create_trapezoid_prism_mesh_y(
	y_top: float,
	y_bottom: float,
	z_half: float,
	half_w_neg_z_top: float,
	half_w_pos_z_top: float,
	half_w_neg_z_bottom: float,
	half_w_pos_z_bottom: float,
	uv_scale: float
) -> ArrayMesh:
	var zh: float = z_half
	var verts: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()
	verts.append(Vector3(-half_w_neg_z_top, y_top, -zh))
	verts.append(Vector3(half_w_neg_z_top, y_top, -zh))
	verts.append(Vector3(half_w_pos_z_top, y_top, zh))
	verts.append(Vector3(-half_w_pos_z_top, y_top, zh))
	verts.append(Vector3(-half_w_neg_z_bottom, y_bottom, -zh))
	verts.append(Vector3(half_w_neg_z_bottom, y_bottom, -zh))
	verts.append(Vector3(half_w_pos_z_bottom, y_bottom, zh))
	verts.append(Vector3(-half_w_pos_z_bottom, y_bottom, zh))
	for vi in range(verts.size()):
		var p: Vector3 = verts[vi]
		uvs.append(Vector2((p.x + p.z) * 0.35 / uv_scale, -p.y / uv_scale))
	# Top +Y
	indices.append_array([0, 2, 1, 0, 3, 2])
	# Bottom -Y
	indices.append_array([4, 5, 6, 4, 6, 7])
	# z = -zh
	indices.append_array([0, 4, 5, 0, 5, 1])
	# z = +zh
	indices.append_array([3, 2, 6, 3, 6, 7])
	# Slanted -X side
	indices.append_array([0, 3, 7, 0, 7, 4])
	# Slanted +X side
	indices.append_array([1, 5, 6, 1, 6, 2])
	return _array_mesh_from_tris(verts, uvs, indices)


## Trapezoidal prism extruded along Z: hull side z_lo (-Z), oar side z_hi (+Z). Parallel edges along X at y = y_lo and y = y_hi.
## W_* = half-width at y_lo; w_* = half-width at y_hi (top of trapezoid in +Y).
static func _create_trapezoid_prism_mesh_z(
	z_lo: float,
	z_hi: float,
	y_lo: float,
	y_hi: float,
	half_w_ylo_zlo: float,
	half_w_yhi_zlo: float,
	half_w_ylo_zhi: float,
	half_w_yhi_zhi: float,
	uv_scale: float
) -> ArrayMesh:
	var verts: PackedVector3Array = PackedVector3Array()
	var uvs: PackedVector2Array = PackedVector2Array()
	var indices: PackedInt32Array = PackedInt32Array()
	verts.append(Vector3(-half_w_ylo_zlo, y_lo, z_lo))
	verts.append(Vector3(half_w_ylo_zlo, y_lo, z_lo))
	verts.append(Vector3(half_w_yhi_zlo, y_hi, z_lo))
	verts.append(Vector3(-half_w_yhi_zlo, y_hi, z_lo))
	verts.append(Vector3(-half_w_ylo_zhi, y_lo, z_hi))
	verts.append(Vector3(half_w_ylo_zhi, y_lo, z_hi))
	verts.append(Vector3(half_w_yhi_zhi, y_hi, z_hi))
	verts.append(Vector3(-half_w_yhi_zhi, y_hi, z_hi))
	for vi in range(verts.size()):
		var p: Vector3 = verts[vi]
		uvs.append(Vector2((p.x + p.y) * 0.4 / uv_scale, p.z / uv_scale))
	# Face z = z_lo, outward -Z (toward hull)
	indices.append_array([0, 2, 1, 0, 3, 2])
	# Face z = z_hi, outward +Z (toward oar)
	indices.append_array([4, 5, 6, 4, 6, 7])
	# y = y_lo
	indices.append_array([0, 4, 5, 0, 5, 1])
	# y = y_hi
	indices.append_array([3, 2, 6, 3, 6, 7])
	# Slanted -X
	indices.append_array([0, 3, 7, 0, 7, 4])
	# Slanted +X
	indices.append_array([1, 5, 6, 1, 6, 2])
	return _array_mesh_from_tris(verts, uvs, indices)


## Create steering oar (styrror) on starboard: tiller + three stacked Y-trapezoids + Z-trapezoid boss; hull plank texture.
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

	# Boss: wide at z_lo (toward hull -Z), narrower at z_hi toward oar (slim Y/Z = 1/4 prior thickness)
	var thick_scale: float = 0.25
	var z_lo: float = -B * 0.12 * thick_scale
	var z_hi: float = B * 0.038 * thick_scale
	var y_lo_b: float = -B * 0.045 * thick_scale
	var y_hi_b: float = B * 0.045 * thick_scale
	var boss: MeshInstance3D = MeshInstance3D.new()
	boss.name = "Boss"
	boss.mesh = _create_trapezoid_prism_mesh_z(
		z_lo, z_hi, y_lo_b, y_hi_b,
		B * 0.095, B * 0.058,
		B * 0.048, B * 0.030,
		uv_s
	)
	boss.material_override = mat
	boss.position = Vector3(0, -B * 0.055, 0)
	root.add_child(boss)

	# Three oar segments along -Y; trapezoid half-widths at -Z / +Z edges grow toward blade
	var n0: float = B * 0.027
	var p0: float = B * 0.033
	var n3: float = B * 0.058
	var p3: float = B * 0.092
	var n1: float = lerpf(n0, n3, 0.34)
	var p1: float = lerpf(p0, p3, 0.34)
	var n2: float = lerpf(n0, n3, 0.67)
	var p2: float = lerpf(p0, p3, 0.67)
	var h1: float = B * 0.11
	var h2: float = B * 0.13
	var h3: float = B * 0.19
	var y0: float = 0.0
	var y1: float = y0 - h1
	var y2: float = y1 - h2
	var y3: float = y2 - h3
	var zt1: float = lerpf(B * 0.041, B * 0.063, 0.25)
	var zt2: float = lerpf(B * 0.041, B * 0.063, 0.55)
	var zt3: float = lerpf(B * 0.041, B * 0.063, 0.88)

	var seg1: MeshInstance3D = MeshInstance3D.new()
	seg1.name = "OarSegment1"
	seg1.mesh = _create_trapezoid_prism_mesh_y(y0, y1, zt1, n0, p0, n1, p1, uv_s)
	seg1.material_override = mat
	root.add_child(seg1)

	var seg2: MeshInstance3D = MeshInstance3D.new()
	seg2.name = "OarSegment2"
	seg2.mesh = _create_trapezoid_prism_mesh_y(y1, y2, zt2, n1, p1, n2, p2, uv_s)
	seg2.material_override = mat
	root.add_child(seg2)

	var seg3: MeshInstance3D = MeshInstance3D.new()
	seg3.name = "OarSegment3"
	seg3.mesh = _create_trapezoid_prism_mesh_y(y2, y3, zt3, n2, p2, n3, p3, uv_s)
	seg3.material_override = mat
	root.add_child(seg3)

	var tiller: MeshInstance3D = MeshInstance3D.new()
	tiller.name = "Tiller"
	var cyl: CylinderMesh = CylinderMesh.new()
	cyl.height = B * 0.34
	cyl.top_radius = B * 0.021
	cyl.bottom_radius = B * 0.021
	cyl.radial_segments = 10
	tiller.mesh = cyl
	tiller.material_override = mat
	# Cylinder default axis +Y; z=π → handle along -X (90° more than previous π/2 along +X)
	tiller.rotation.z = PI
	tiller.position = Vector3(0, B * 0.032, 0)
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
