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
		var rib_top_s = Vector3(spine_pt.x, gunwale.y, gunwale.z)   # styrbord = +Z
		var rib_top_p = Vector3(spine_pt.x, gunwale.y, -gunwale.z)  # babord = -Z
		var rib_height = gunwale.y - rib_bottom.y
		
		if rib_height < 0.1:
			continue
		
		# Starboard rib curve (styrbord = +Z)
		var bulge = 0.5
		curves.add_child(_draw_curve(
			rib_bottom,
			rib_bottom + Vector3(0, rib_height * 0.4, gunwale.z * bulge),
			rib_top_s + Vector3(0, -rib_height * 0.2, gunwale.z * 0.1),
			rib_top_s,
			Color.CYAN, 0.015))
		
		# Port rib curve (babord = -Z)
		curves.add_child(_draw_curve(
			rib_bottom,
			rib_bottom + Vector3(0, rib_height * 0.4, -gunwale.z * bulge),
			rib_top_p + Vector3(0, -rib_height * 0.2, -gunwale.z * 0.1),
			rib_top_p,
			Color.CYAN, 0.015))
	
	# === RIPE (WHITE) ===
	_add_gunwale_curve(curves, cd, design)
	
	# === STEM POINT CURVES (MAGENTA) - From stem top down to stem point ===
	_add_stem_point_curves(curves, cd, Color.MAGENTA, 0.03)
	
	# === BORDGANGER (STRAKES) - Green curves between ripe and keel ===
	var strake_count: int = max(2, int(rib_count / 3.0))  # spant/3 bordganger
	_add_strake_curves(curves, cd, strake_count)
	
	# === XYZ AXIS ===
	_add_axis_indicator(curves, design.beam, cd.keel_center.y)
	
	# === DIMENSION ANNOTATIONS (byggetegning) ===
	_add_dimension_annotations(curves, design, cd)
	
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


## Draw strake curves between ripe and keel
static func _add_strake_curves(curves: Node3D, cd: ShipCurveData, strake_count: int) -> void:
	# Strakes are distributed evenly between ripe (top) and keel (bottom)
	# strake 0 = ripe (already drawn as white)
	# strake strake_count = at keel level
	
	var segments = 24
	var strake_colors = [
		Color(0.4, 0.8, 0.4),   # Light green
		Color(0.3, 0.7, 0.3),   # Medium green
		Color(0.2, 0.6, 0.2),   # Darker green
		Color(0.5, 0.9, 0.5),   # Bright green
	]
	
	for strake_i in range(1, strake_count):  # Skip 0 (that's the ripe)
		# Interpolation factor: 0 = at ripe, 1 = at keel
		var strake_t = float(strake_i) / float(strake_count)
		var color = strake_colors[strake_i % strake_colors.size()]
		
		for side in [1.0, -1.0]:  # Starboard (+Z), Port (-Z)
			var points: Array[Vector3] = []
			
			for i in range(segments + 1):
				var t = float(i) / float(segments)
				
				# Get ripe point at this t
				var ripe_pt = cd.get_gunwale_point(t)
				var ripe_data = cd.get_gunwale_at_t(t)
				var ripe_pos = Vector3(ripe_pt.x, ripe_pt.y, side * ripe_data.z)
				
				# Get keel point at this t
				var keel_pt = cd.get_spine_point(t)
				var keel_pos = Vector3(keel_pt.x, keel_pt.y, 0)  # Keel is at Z=0
				
				# Interpolate between ripe and keel
				# But strakes should bulge outward in Z, not go straight to keel
				var y_lerp = lerp(ripe_pos.y, keel_pos.y, strake_t)
				
				# Z follows a curve - max width in the middle of the strake
				var z_factor = 1.0 - strake_t * 0.8  # Reduce width as we go down
				var z_pos = side * ripe_data.z * z_factor
				
				points.append(Vector3(ripe_pos.x, y_lerp, z_pos))
			
			# Draw strake as connected line segments
			for i in range(segments):
				var p0 = points[i]
				var p3 = points[i + 1]
				var mid = (p0 + p3) * 0.5
				curves.add_child(_draw_curve(p0, p0.lerp(mid, 0.5), mid.lerp(p3, 0.5), p3, color, 0.02))
		
		# Add label for this strake at center
		var center_ripe = cd.get_gunwale_at_t(0.5)
		var center_keel = cd.get_spine_point(0.5)
		var label_y = lerp(cd.gunwale_center.y, center_keel.y, strake_t)
		var label_z = center_ripe.z * (1.0 - strake_t * 0.8)
		curves.add_child(_create_labeled_point(
			Vector3(0, label_y, label_z + 0.3),  # styrbord = +Z
			"BORDGANG_%d" % strake_i, color, 0.03))


## Add stem point curves visualization
static func _add_stem_point_curves(curves: Node3D, cd: ShipCurveData, color: Color, thickness: float) -> void:
	# Stern stem curve (from stern_top to stern_stem_point)
	curves.add_child(_draw_curve(
		cd.stern_top, cd.stern_stem_ctrl1, cd.stern_stem_ctrl2, cd.stern_stem_point,
		color, thickness))
	
	# Bow stem curve (from bow_top to bow_stem_point)
	curves.add_child(_draw_curve(
		cd.bow_top, cd.bow_stem_ctrl1, cd.bow_stem_ctrl2, cd.bow_stem_point,
		color, thickness))
	
	# Add labeled points for stem points
	curves.add_child(_create_labeled_point(cd.stern_stem_point, "AKTER_STAVN_PYNT", Color.MAGENTA, 0.06))
	curves.add_child(_create_labeled_point(cd.bow_stem_point, "FORUT_STAVN_PYNT", Color.MAGENTA, 0.06))
	
	# Add control point labels
	curves.add_child(_create_labeled_point(cd.stern_stem_ctrl1, "AKTER_STEM_C1", Color(1.0, 0.5, 1.0), 0.04))
	curves.add_child(_create_labeled_point(cd.stern_stem_ctrl2, "AKTER_STEM_C2", Color(1.0, 0.5, 1.0), 0.04))
	curves.add_child(_create_labeled_point(cd.bow_stem_ctrl1, "FORUT_STEM_C1", Color(1.0, 0.5, 1.0), 0.04))
	curves.add_child(_create_labeled_point(cd.bow_stem_ctrl2, "FORUT_STEM_C2", Color(1.0, 0.5, 1.0), 0.04))
	
	# Add tangent handles
	curves.add_child(_create_handle_line(cd.stern_top, cd.stern_stem_ctrl1, Color(1.0, 0.5, 1.0)))
	curves.add_child(_create_handle_line(cd.stern_stem_point, cd.stern_stem_ctrl2, Color(1.0, 0.5, 1.0)))
	curves.add_child(_create_handle_line(cd.bow_top, cd.bow_stem_ctrl1, Color(1.0, 0.5, 1.0)))
	curves.add_child(_create_handle_line(cd.bow_stem_point, cd.bow_stem_ctrl2, Color(1.0, 0.5, 1.0)))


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


## Dimension annotations like on a technical drawing (byggetegning)
static func _add_dimension_annotations(curves: Node3D, design: ShipDesignParams, cd: ShipCurveData) -> void:
	var dim_color = Color(0.85, 0.85, 0.9)
	var offset_y = cd.keel_center.y - design.beam * 0.5  # Below keel
	var half_beam = cd.half_beam_max
	
	# --- LENGDE (Length) ---
	# Line from stern to bow below the ship, with end ticks
	var stern_x = cd.stern_top.x
	var bow_x = cd.bow_top.x
	var len_mid_x = (stern_x + bow_x) * 0.5
	
	curves.add_child(_draw_dimension_line(
		Vector3(stern_x, offset_y, 0), Vector3(bow_x, offset_y, 0), 0.02, dim_color))
	curves.add_child(_draw_dimension_tick(Vector3(stern_x, offset_y, 0), Vector3(0, 1, 0), 0.15, dim_color))
	curves.add_child(_draw_dimension_tick(Vector3(bow_x, offset_y, 0), Vector3(0, 1, 0), 0.15, dim_color))
	curves.add_child(_create_dimension_label(
		Vector3(len_mid_x, offset_y - 0.25, 0), "L = %s m" % _fmt(design.length), dim_color))
	
	# --- BREDDE (Beam) ---
	# Line at midship (X=0) from port to starboard (styrbord = +Z, babord = -Z)
	var beam_y = cd.keel_center.y - design.beam * 0.35  # Slightly below keel
	var port_z = -half_beam      # babord = -Z
	var starboard_z = half_beam  # styrbord = +Z
	
	curves.add_child(_draw_dimension_line(
		Vector3(0, beam_y, starboard_z), Vector3(0, beam_y, port_z), 0.02, dim_color))
	curves.add_child(_draw_dimension_tick(Vector3(0, beam_y, starboard_z), Vector3(0, 0, 1), 0.15, dim_color))
	curves.add_child(_draw_dimension_tick(Vector3(0, beam_y, port_z), Vector3(0, 0, -1), 0.15, dim_color))
	curves.add_child(_create_dimension_label(
		Vector3(0.4, beam_y, 0), "B = %s m" % _fmt(design.beam), dim_color))
	
	# --- HØYDE (Height: keel to gunwale at center) ---
	# Vertical line at stern or bow side
	var height_bottom = cd.keel_center.y
	var height_top = cd.gunwale_center.y
	var height_m = height_top - height_bottom
	var h_x = stern_x + design.length * 0.12  # Slightly inboard from stern
	var h_z = half_beam + 0.4  # Outside hull
	
	curves.add_child(_draw_dimension_line(
		Vector3(h_x, height_bottom, h_z), Vector3(h_x, height_top, h_z), 0.02, dim_color))
	curves.add_child(_draw_dimension_tick(Vector3(h_x, height_bottom, h_z), Vector3(0, 0, 1), 0.12, dim_color))
	curves.add_child(_draw_dimension_tick(Vector3(h_x, height_top, h_z), Vector3(0, 0, 1), 0.12, dim_color))
	curves.add_child(_create_dimension_label(
		Vector3(h_x + 0.35, (height_bottom + height_top) * 0.5, h_z), "H = %s m" % _fmt(height_m), dim_color))


static func _fmt(v: float) -> String:
	if v >= 10.0:
		return "%.1f" % v
	elif v >= 1.0:
		return "%.2f" % v
	else:
		return "%.2f" % v


static func _draw_dimension_line(from_pos: Vector3, to_pos: Vector3, thickness: float, color: Color) -> MeshInstance3D:
	var mid1 = from_pos.lerp(to_pos, 0.33)
	var mid2 = from_pos.lerp(to_pos, 0.66)
	return _draw_curve(from_pos, mid1, mid2, to_pos, color, thickness)


static func _draw_dimension_tick(pos: Vector3, perpendicular: Vector3, length: float, color: Color) -> MeshInstance3D:
	var end = pos + perpendicular * length
	return _draw_curve(pos, pos.lerp(end, 0.5), end.lerp(pos, 0.5), end, color, 0.025)


static func _create_dimension_label(pos: Vector3, text: String, color: Color) -> Node3D:
	var root = Node3D.new()
	root.position = pos
	var label3d = Label3D.new()
	label3d.text = text
	label3d.font_size = 40
	label3d.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label3d.modulate = color
	label3d.outline_size = 8
	label3d.outline_modulate = Color(0.1, 0.1, 0.15)
	root.add_child(label3d)
	return root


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
	
	# Orient to point from → to (using basis instead of look_at since node not in tree yet)
	var direction = (to - from).normalized()
	if direction.length() > 0.001:
		var up = Vector3.UP
		if abs(direction.dot(up)) > 0.99:
			up = Vector3.FORWARD
		# Calculate basis manually - cylinder points along Y by default
		var z_axis = direction
		var x_axis = up.cross(z_axis).normalized()
		var y_axis = z_axis.cross(x_axis).normalized()
		line.basis = Basis(x_axis, z_axis, y_axis)  # Y-axis of cylinder aligned with direction
	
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
	
	# Orient arrow to point in direction of handle (using basis since node not in tree yet)
	if direction.length() > 0.001:
		var up = Vector3.UP
		if abs(direction.dot(up)) > 0.99:
			up = Vector3.FORWARD
		# Calculate basis manually - cone points along Y by default, we want it along -direction
		var z_axis = -direction
		var x_axis = up.cross(z_axis).normalized()
		var y_axis = z_axis.cross(x_axis).normalized()
		arrow.basis = Basis(x_axis, z_axis, y_axis)
	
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
