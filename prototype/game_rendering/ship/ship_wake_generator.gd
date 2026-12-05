class_name ShipWakeGenerator
extends RefCounted
## Wake meshes for ships built by ShipGenerator: oar splashes, waterline foam band and stern trail.
## All meshes are in ship local space (bow = +X, stern = -X) and follow ShipCurveData.


## Oar wake splashes using same positioning as ShipAccessoryGenerator.create_oars,
## so each splash aligns with an oar tip.
static func create_oar_wakes(design: ShipDesignParams, cd: ShipCurveData) -> Node3D:
	var wakes_root = Node3D.new()
	wakes_root.name = "OarWakes"
	var dims = ShipDesignParams.calculate_dimensions(design.rib_count)
	var oar_pairs: int = dims["oar_pairs"]
	var oar_length = design.beam * 1.5
	var oar_inboard = oar_length * 0.3
	var outboard = oar_length - oar_inboard  # tip distance from gunwale edge
	var stern_x = cd.stern_top.x
	var bow_x = cd.bow_top.x
	var center_x = (stern_x + bow_x) * 0.5
	var oar_start_x = lerp(stern_x * 0.85, center_x, 0.1)
	var oar_end_x = lerp(bow_x * 0.85, center_x, 0.1)
	var wake_mat = _create_wake_material()
	var water_y = -0.1
	var wake_radius = 0.15 + design.rib_count * 0.01
	for i in range(oar_pairs):
		var t = float(i + 0.5) / float(oar_pairs)
		var x = lerp(oar_start_x, oar_end_x, t)
		var ship_t = lerp(0.15, 0.85, t)
		var gunwale = cd.get_gunwale_at_t(ship_t)
		var half_width = gunwale.z
		var starboard_tip_z = half_width + outboard
		var port_tip_z = -(half_width + outboard)
		var starboard_wake = _create_wake_circle(wake_radius, wake_mat)
		starboard_wake.position = Vector3(x, water_y, starboard_tip_z)
		wakes_root.add_child(starboard_wake)
		var port_wake = _create_wake_circle(wake_radius, wake_mat)
		port_wake.position = Vector3(x, water_y, port_tip_z)
		wakes_root.add_child(port_wake)
	return wakes_root


## Waterline wake band around hull where it meets water (animated foam).
## Uses same curve data as hull so the band follows the ship shape.
static func create_hull_waterline_wake(design: ShipDesignParams, cd: ShipCurveData) -> MeshInstance3D:
	var band_width = 0.08 + design.beam * 0.02
	var water_y = -0.05
	var waterline_scale = 0.92
	var segments = 32
	var verts = PackedVector3Array()
	var uvs = PackedVector2Array()
	var indices = PackedInt32Array()
	# Build closed waterline contour: stern -> starboard -> bow -> port -> stern
	var inner: PackedVector3Array = PackedVector3Array()
	var outer: PackedVector3Array = PackedVector3Array()
	for i in range(segments + 1):
		var t = float(i) / float(segments)
		var gp = cd.get_gunwale_point(t)
		var half_w = cd.get_width_at_t(t) * waterline_scale
		var x = gp.x
		# Starboard side: z positive
		var z = half_w
		var pt_inner = Vector3(x, water_y, z)
		var pt_outer = pt_inner + Vector3(x, 0, z).normalized() * band_width
		inner.append(pt_inner)
		outer.append(pt_outer)
	for i in range(segments + 1):
		var t = 1.0 - float(i) / float(segments)
		var gp = cd.get_gunwale_point(t)
		var half_w = cd.get_width_at_t(t) * waterline_scale
		var x = gp.x
		var z = -half_w
		var pt_inner = Vector3(x, water_y, z)
		var pt_outer = pt_inner + Vector3(x, 0, z).normalized() * band_width
		inner.append(pt_inner)
		outer.append(pt_outer)
	# Build ribbon: two rows (inner, outer) with UV.x along strip; top face = +Y for visibility from above
	var n = inner.size()
	var normals = PackedVector3Array()
	for i in range(n):
		var u = float(i) / float(n - 1) if n > 1 else 0.0
		verts.append(inner[i])
		uvs.append(Vector2(u, 0.0))
		normals.append(Vector3(0, 1, 0))
		verts.append(outer[i])
		uvs.append(Vector2(u, 1.0))
		normals.append(Vector3(0, 1, 0))
	for i in range(n):
		var next_i = (i + 1) % n
		var a = i * 2
		var b = a + 1
		var c = next_i * 2
		var d = c + 1
		# Winding so top face (normal +Y) is front face when viewed from above
		indices.append(a)
		indices.append(b)
		indices.append(c)
		indices.append(b)
		indices.append(d)
		indices.append(c)
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var wake_mi = MeshInstance3D.new()
	wake_mi.name = "HullWaterlineWake"
	wake_mi.mesh = mesh
	var shader = load("res://game_rendering/shaders/hull_waterline_wake.gdshader") as Shader
	if shader:
		var mat = ShaderMaterial.new()
		mat.shader = shader
		mat.render_priority = 1
		wake_mi.material_override = mat
	else:
		var fallback = StandardMaterial3D.new()
		fallback.albedo_color = Color(0.95, 0.97, 1.0, 0.5)
		fallback.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fallback.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		wake_mi.material_override = fallback
	return wake_mi


## Stern wake (kjølvann): tapered trail behind the stern.
## Shown only when ship is moving; when stationary hull foam comes from water shader (shoreline foam).
static func create_stern_wake(design: ShipDesignParams, cd: ShipCurveData) -> MeshInstance3D:
	var water_y = -0.05
	var trail_length = design.length * 0.6
	var stern_x = cd.stern_top.x
	var far_x = stern_x - trail_length
	var half_w_stern = cd.get_width_at_t(0.0) * 0.85
	var half_w_end = 0.02
	var verts = PackedVector3Array()
	var uvs = PackedVector2Array()
	var normals = PackedVector3Array()
	# Quad: stern port, stern starboard, far starboard, far port (top face +Y)
	verts.append(Vector3(stern_x, water_y, -half_w_stern))
	verts.append(Vector3(stern_x, water_y, half_w_stern))
	verts.append(Vector3(far_x, water_y, half_w_end))
	verts.append(Vector3(far_x, water_y, -half_w_end))
	for _i in range(4):
		normals.append(Vector3(0, 1, 0))
	uvs.append(Vector2(0, 0))
	uvs.append(Vector2(1, 0))
	uvs.append(Vector2(1, 1))
	uvs.append(Vector2(0, 1))
	var indices = PackedInt32Array([0, 1, 2, 0, 2, 3])
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi = MeshInstance3D.new()
	mi.name = "SternWake"
	mi.mesh = mesh
	mi.visible = false
	var mat = _create_wake_material()
	mat.albedo_color = Color(1.0, 1.0, 1.0, 0.5)
	mi.material_override = mat
	return mi


static func _create_wake_material() -> StandardMaterial3D:
	var wake_mat = StandardMaterial3D.new()
	wake_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.6)
	wake_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wake_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wake_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return wake_mat


## Flat disc mesh used for a single oar splash.
static func _create_wake_circle(radius: float, mat: StandardMaterial3D) -> MeshInstance3D:
	var wake = MeshInstance3D.new()
	wake.name = "WakeSplash"
	var vertices = PackedVector3Array()
	var indices = PackedInt32Array()
	var segments = 12
	vertices.append(Vector3(0, 0, 0))
	for i in range(segments):
		var angle = float(i) / float(segments) * TAU
		vertices.append(Vector3(cos(angle) * radius, 0, sin(angle) * radius))
	for i in range(segments):
		indices.append(0)
		indices.append(i + 1)
		indices.append(((i + 1) % segments) + 1)
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	wake.mesh = mesh
	wake.material_override = mat
	return wake
