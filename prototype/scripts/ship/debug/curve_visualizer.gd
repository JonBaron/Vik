class_name ShipCurveVisualizer
extends RefCounted
## Visualizes ship design curves for debugging and design


## Create debug visualization of all ship curves
static func create_design_curves(design: ShipDesignParams, cd: ShipCurveData) -> Node3D:
	var curves = Node3D.new()
	curves.name = "DesignCurves"
	
	var rib_count = design.rib_count
	
	# === SPINE CURVE (RED) ===
	# Draw the single continuous spine curve
	curves.add_child(_draw_spine_curve(cd, Color.RED, 0.04))
	
	# === KJØL KEY POINTS (Norwegian labels, Yellow) ===
	curves.add_child(_create_labeled_point(cd.stern_top, "AKTER_STAVN_TOPP", Color.YELLOW, 0.08))
	curves.add_child(_create_labeled_point(cd.keel_center, "KJOL_SENTER", Color.YELLOW, 0.08))
	curves.add_child(_create_labeled_point(cd.bow_top, "FORUT_STAVN_TOPP", Color.YELLOW, 0.08))
	
	# === KJØL CONTROL POINTS (Orange for stern, Cyan for bow) ===
	curves.add_child(_create_labeled_point(cd.stern_ctrl1, "KJOL_AKTER_C1", Color.ORANGE, 0.05))
	curves.add_child(_create_labeled_point(cd.stern_ctrl2, "KJOL_AKTER_C2", Color.ORANGE, 0.05))
	curves.add_child(_create_labeled_point(cd.bow_ctrl1, "KJOL_FORUT_C1", Color.CYAN, 0.05))
	curves.add_child(_create_labeled_point(cd.bow_ctrl2, "KJOL_FORUT_C2", Color.CYAN, 0.05))
	
	# === RIPE KEY POINTS (White/Light gray) ===
	curves.add_child(_create_labeled_point(cd.gunwale_stern, "RIPE_AKTER", Color(0.9, 0.9, 0.9), 0.06))
	curves.add_child(_create_labeled_point(cd.gunwale_center, "RIPE_SENTER", Color(0.9, 0.9, 0.9), 0.06))
	curves.add_child(_create_labeled_point(cd.gunwale_bow, "RIPE_FORUT", Color(0.9, 0.9, 0.9), 0.06))
	
	# === RIPE CONTROL POINTS (Light orange for stern, Light cyan for bow) ===
	curves.add_child(_create_labeled_point(cd.gunwale_stern_ctrl1, "RIPE_AKTER_C1", Color(1.0, 0.7, 0.5), 0.04))
	curves.add_child(_create_labeled_point(cd.gunwale_stern_ctrl2, "RIPE_AKTER_C2", Color(1.0, 0.7, 0.5), 0.04))
	curves.add_child(_create_labeled_point(cd.gunwale_bow_ctrl1, "RIPE_FORUT_C1", Color(0.5, 0.9, 1.0), 0.04))
	curves.add_child(_create_labeled_point(cd.gunwale_bow_ctrl2, "RIPE_FORUT_C2", Color(0.5, 0.9, 1.0), 0.04))
	
	# === KJØL TANGENT HANDLES ===
	curves.add_child(_create_handle_line(cd.stern_top, cd.stern_ctrl1, Color.ORANGE))
	curves.add_child(_create_handle_line(cd.keel_center, cd.stern_ctrl2, Color.ORANGE))
	curves.add_child(_create_handle_line(cd.keel_center, cd.bow_ctrl1, Color.CYAN))
	curves.add_child(_create_handle_line(cd.bow_top, cd.bow_ctrl2, Color.CYAN))
	
	# === RIPE TANGENT HANDLES ===
	curves.add_child(_create_handle_line(cd.gunwale_stern, cd.gunwale_stern_ctrl1, Color(1.0, 0.7, 0.5)))
	curves.add_child(_create_handle_line(cd.gunwale_center, cd.gunwale_stern_ctrl2, Color(1.0, 0.7, 0.5)))
	curves.add_child(_create_handle_line(cd.gunwale_center, cd.gunwale_bow_ctrl1, Color(0.5, 0.9, 1.0)))
	curves.add_child(_create_handle_line(cd.gunwale_bow, cd.gunwale_bow_ctrl2, Color(0.5, 0.9, 1.0)))
	
	# === RIBS (CYAN) ===
	for i in range(rib_count):
		var rib_t = lerp(cd.rib_start_t, cd.rib_end_t, float(i) / float(max(1, rib_count - 1)))
		var spine_pt = cd.get_spine_point(rib_t)
		var gunwale = cd.get_gunwale_at_t(rib_t)
		
		var rib_bottom = spine_pt + Vector3(0, design.beam * 0.05, 0)
		var rib_top_s = Vector3(spine_pt.x, gunwale.y, -gunwale.z)
		var rib_top_p = Vector3(spine_pt.x, gunwale.y, gunwale.z)
		var rib_height = gunwale.y - rib_bottom.y
		
		if rib_height < 0.1:
			continue
		
		# Starboard rib curve
		var bulge = 0.5
		curves.add_child(_draw_curve(
			rib_bottom,
			rib_bottom + Vector3(0, rib_height * 0.4, -gunwale.z * bulge),
			rib_top_s + Vector3(0, -rib_height * 0.2, -gunwale.z * 0.1),
			rib_top_s,
			Color.CYAN, 0.015))
		
		# Port rib curve
		curves.add_child(_draw_curve(
			rib_bottom,
			rib_bottom + Vector3(0, rib_height * 0.4, gunwale.z * bulge),
			rib_top_p + Vector3(0, -rib_height * 0.2, gunwale.z * 0.1),
			rib_top_p,
			Color.CYAN, 0.015))
	
	# === GUNWALE (WHITE) ===
	_add_gunwale_curve(curves, cd, design)
	
	# === XYZ AXIS ===
	_add_axis_indicator(curves, design.beam, cd.keel_center.y)
	
	return curves


static func _draw_spine_curve(cd: ShipCurveData, color: Color, thickness: float) -> Node3D:
	var root = Node3D.new()
	root.name = "SpineCurve"
	
	# Stern segment
	root.add_child(_draw_curve(
		cd.stern_top, cd.stern_ctrl1, cd.stern_ctrl2, cd.keel_center,
		color, thickness))
	
	# Bow segment
	root.add_child(_draw_curve(
		cd.keel_center, cd.bow_ctrl1, cd.bow_ctrl2, cd.bow_top,
		color, thickness))
	
	return root


static func _add_gunwale_curve(curves: Node3D, cd: ShipCurveData, _design: ShipDesignParams) -> void:
	# Draw ripe at the WIDTH of the ship (following spant tops in Z)
	# Sample along the curve and get width at each point
	var segments = 24
	
	for side in [-1.0, 1.0]:  # Starboard (-Z) and Port (+Z)
		var points: Array[Vector3] = []
		for i in range(segments + 1):
			var t = float(i) / float(segments)
			var gunwale_pt = cd.get_gunwale_point(t)
			var gunwale_data = cd.get_gunwale_at_t(t)
			points.append(Vector3(gunwale_pt.x, gunwale_pt.y, side * gunwale_data.z))
		
		# Draw as connected line segments
		for i in range(segments):
			var p0 = points[i]
			var p3 = points[i + 1]
			var mid = (p0 + p3) * 0.5
			curves.add_child(_draw_curve(p0, p0.lerp(mid, 0.5), mid.lerp(p3, 0.5), p3, Color.WHITE, 0.025))
	
	# Add "RIPE" label at center (at actual width)
	var center_width = cd.get_gunwale_at_t(0.5).z
	curves.add_child(_create_labeled_point(
		cd.gunwale_center + Vector3(0, 0.3, -center_width),
		"RIPE", Color.WHITE, 0.04))


static func _add_axis_indicator(curves: Node3D, beam: float, keel_y: float) -> void:
	var axis_length = beam * 0.5
	var axis_origin = Vector3(0, keel_y - beam * 0.3, 0)
	
	curves.add_child(_draw_curve(axis_origin, axis_origin + Vector3(axis_length * 0.33, 0, 0),
		axis_origin + Vector3(axis_length * 0.66, 0, 0), axis_origin + Vector3(axis_length, 0, 0), Color.RED, 0.02))
	curves.add_child(_create_labeled_point(axis_origin + Vector3(axis_length, 0, 0), "X", Color.RED, 0.04))
	
	curves.add_child(_draw_curve(axis_origin, axis_origin + Vector3(0, axis_length * 0.33, 0),
		axis_origin + Vector3(0, axis_length * 0.66, 0), axis_origin + Vector3(0, axis_length, 0), Color.GREEN, 0.02))
	curves.add_child(_create_labeled_point(axis_origin + Vector3(0, axis_length, 0), "Y", Color.GREEN, 0.04))
	
	curves.add_child(_draw_curve(axis_origin, axis_origin + Vector3(0, 0, axis_length * 0.33),
		axis_origin + Vector3(0, 0, axis_length * 0.66), axis_origin + Vector3(0, 0, axis_length), Color.BLUE, 0.02))
	curves.add_child(_create_labeled_point(axis_origin + Vector3(0, 0, axis_length), "Z", Color.BLUE, 0.04))


static func _draw_curve(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, color: Color, thickness: float) -> MeshInstance3D:
	var curve_mesh = MeshInstance3D.new()
	curve_mesh.name = "Curve"
	
	var vertices = PackedVector3Array()
	var indices = PackedInt32Array()
	var segments = 16
	var radial = 4
	
	for i in range(segments + 1):
		var t = float(i) / float(segments)
		var pos = BezierUtils.point(p0, p1, p2, p3, t)
		var tangent = BezierUtils.tangent(p0, p1, p2, p3, t).normalized()
		
		var up = Vector3(0, 1, 0)
		var right = tangent.cross(up).normalized()
		if right.length() < 0.01:
			right = Vector3(1, 0, 0)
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
	
	var mesh = BezierUtils.create_mesh_from_arrays(vertices, indices)
	curve_mesh.mesh = mesh
	
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	curve_mesh.material_override = mat
	
	return curve_mesh


## Create a dashed line showing tangent handle direction
static func _create_handle_line(from: Vector3, to: Vector3, color: Color) -> Node3D:
	var handle = Node3D.new()
	handle.name = "Handle"
	
	# Create a thin cylinder as the handle line
	var line = MeshInstance3D.new()
	var cyl = CylinderMesh.new()
	var length = from.distance_to(to)
	cyl.height = length
	cyl.top_radius = 0.02
	cyl.bottom_radius = 0.02
	cyl.radial_segments = 4
	line.mesh = cyl
	
	# Position at midpoint
	line.position = (from + to) / 2.0
	
	# Orient to point from → to
	var direction = (to - from).normalized()
	if direction.length() > 0.001:
		var up = Vector3.UP
		if abs(direction.dot(up)) > 0.99:
			up = Vector3.FORWARD
		line.look_at(line.position + direction, up)
		line.rotate_object_local(Vector3(1, 0, 0), deg_to_rad(90))
	
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color.a = 0.7  # Semi-transparent
	line.material_override = mat
	
	handle.add_child(line)
	
	# Add arrow head at the control point end
	var arrow = MeshInstance3D.new()
	var cone = CylinderMesh.new()
	cone.height = 0.15
	cone.top_radius = 0.0
	cone.bottom_radius = 0.06
	cone.radial_segments = 6
	arrow.mesh = cone
	arrow.position = to
	
	# Orient arrow to point in direction of handle
	if direction.length() > 0.001:
		var up = Vector3.UP
		if abs(direction.dot(up)) > 0.99:
			up = Vector3.FORWARD
		arrow.look_at(arrow.position + direction, up)
		arrow.rotate_object_local(Vector3(1, 0, 0), deg_to_rad(-90))
	
	arrow.material_override = mat
	handle.add_child(arrow)
	
	return handle


static func _create_labeled_point(pos: Vector3, label: String, color: Color, size: float = 0.1) -> Node3D:
	var point_root = Node3D.new()
	point_root.name = label
	
	var sphere = MeshInstance3D.new()
	var sphere_mesh = SphereMesh.new()
	sphere_mesh.radius = size
	sphere_mesh.height = size * 2
	sphere.mesh = sphere_mesh
	sphere.position = pos
	
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sphere.material_override = mat
	
	point_root.add_child(sphere)
	
	var label3d = Label3D.new()
	label3d.text = label
	label3d.font_size = 48
	label3d.position = pos + Vector3(0, size * 1.5, 0)
	label3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label3d.modulate = color
	point_root.add_child(label3d)
	
	return point_root
