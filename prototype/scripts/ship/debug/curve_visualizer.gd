class_name ShipCurveVisualizer
extends RefCounted
## Visualizes ship design curves for debugging and design


## Create debug visualization of all ship curves
static func create_design_curves(design: ShipDesignParams, cd: ShipCurveData) -> Node3D:
	var curves = Node3D.new()
	curves.name = "DesignCurves"
	
	var rib_count = design.rib_count
	var keel_bottom_y = cd.keel_y
	
	# SPINE CURVES (RED)
	var keel_p0 = cd.stern_keel
	var keel_p1 = cd.stern_keel.lerp(cd.bow_keel, 0.33)
	var keel_p2 = cd.stern_keel.lerp(cd.bow_keel, 0.66)
	var keel_p3 = cd.bow_keel
	
	curves.add_child(_draw_curve(keel_p0, keel_p1, keel_p2, keel_p3, Color.RED, 0.05))
	curves.add_child(_draw_curve(cd.stern_s_p0, cd.stern_s_p1, cd.stern_s_p2, cd.stern_s_p3, Color.RED, 0.05))
	curves.add_child(_draw_curve(cd.bow_s_p0, cd.bow_s_p1, cd.bow_s_p2, cd.bow_s_p3, Color.RED, 0.05))
	
	# LABELED CONTROL POINTS
	curves.add_child(_create_labeled_point_with_meters(cd.stern_keel, "STERN_KEEL", Color.YELLOW, keel_bottom_y))
	curves.add_child(_create_labeled_point_with_meters(cd.bow_keel, "BOW_KEEL", Color.YELLOW, keel_bottom_y))
	curves.add_child(_create_labeled_point_with_meters(cd.stern_top, "STERN_TOP", Color.MAGENTA, keel_bottom_y))
	curves.add_child(_create_labeled_point_with_meters(cd.bow_top, "BOW_TOP", Color.MAGENTA, keel_bottom_y))
	
	curves.add_child(_create_labeled_point_with_meters(cd.stern_s_p1, "S1", Color.ORANGE, keel_bottom_y, 0.06))
	curves.add_child(_create_labeled_point_with_meters(cd.stern_s_p2, "S2", Color.ORANGE, keel_bottom_y, 0.06))
	curves.add_child(_create_labeled_point_with_meters(cd.bow_s_p1, "B1", Color.CYAN, keel_bottom_y, 0.06))
	curves.add_child(_create_labeled_point_with_meters(cd.bow_s_p2, "B2", Color.CYAN, keel_bottom_y, 0.06))
	
	# GUNWALE CURVES (WHITE)
	_add_gunwale_curves(curves, cd)
	
	# RIBS (CYAN)
	var rib_start_x = cd.rib_start_x
	var rib_end_x = cd.rib_end_x
	
	for i in range(rib_count):
		var t = float(i) / float(max(1, rib_count - 1))
		var x = lerp(rib_start_x, rib_end_x, t)
		
		var spine_y = cd.get_spine_y(x)
		var gunwale = cd.get_gunwale_at_x(x)
		var rib_top_y = gunwale.y
		var rib_top_z = gunwale.z
		
		var rib_bottom = Vector3(x, spine_y, 0)
		var rib_top_s = Vector3(x, rib_top_y, -rib_top_z)
		var rib_top_p = Vector3(x, rib_top_y, rib_top_z)
		var rib_height = rib_top_y - spine_y
		
		curves.add_child(_draw_curve(rib_bottom, 
			rib_bottom + Vector3(0, rib_height * 0.5, -rib_top_z * 0.5),
			rib_top_s + Vector3(0, -rib_height * 0.3, 0),
			rib_top_s, Color.CYAN, 0.02))
		curves.add_child(_draw_curve(rib_bottom,
			rib_bottom + Vector3(0, rib_height * 0.5, rib_top_z * 0.5),
			rib_top_p + Vector3(0, -rib_height * 0.3, 0),
			rib_top_p, Color.CYAN, 0.02))
	
	# STRAKES (ORANGE)
	_add_strake_curves(curves, design, cd)
	
	# XYZ AXIS INDICATOR
	_add_axis_indicator(curves, design.beam, cd.keel_y)
	
	return curves


static func _add_gunwale_curves(curves: Node3D, cd: ShipCurveData) -> void:
	# Starboard gunwale
	curves.add_child(_draw_curve(cd.gun_stern,
		Vector3(cd.gun_stern.x + (cd.flat_start_x - cd.gun_stern.x) * 0.3, cd.gunwale_y + cd.height_diff * 0.3, cd.gun_stern.z - cd.half_beam_max * 0.2),
		Vector3(cd.flat_start_x + (cd.gun_stern.x - cd.flat_start_x) * 0.5, cd.gunwale_y, cd.gun_flat_start.z),
		cd.gun_flat_start, Color.WHITE, 0.03))
	
	curves.add_child(_draw_curve(cd.gun_flat_start,
		cd.gun_flat_start + Vector3((cd.flat_end_x - cd.flat_start_x) * 0.4, 0, 0),
		cd.gun_flat_end + Vector3((cd.flat_start_x - cd.flat_end_x) * 0.4, 0, 0),
		cd.gun_flat_end, Color.WHITE, 0.03))
	
	curves.add_child(_draw_curve(cd.gun_flat_end,
		Vector3(cd.flat_end_x + (cd.gun_bow.x - cd.flat_end_x) * 0.5, cd.gunwale_y, cd.gun_flat_end.z),
		Vector3(cd.gun_bow.x + (cd.flat_end_x - cd.gun_bow.x) * 0.3, cd.gunwale_y + cd.height_diff_bow * 0.3, cd.gun_bow.z - cd.half_beam_max * 0.2),
		cd.gun_bow, Color.WHITE, 0.03))
	
	# Port gunwale
	curves.add_child(_draw_curve(cd.gun_stern_p,
		Vector3(cd.gun_stern_p.x + (cd.flat_start_x - cd.gun_stern_p.x) * 0.3, cd.gunwale_y + cd.height_diff * 0.3, cd.gun_stern_p.z + cd.half_beam_max * 0.2),
		Vector3(cd.flat_start_x + (cd.gun_stern_p.x - cd.flat_start_x) * 0.5, cd.gunwale_y, cd.gun_flat_start_p.z),
		cd.gun_flat_start_p, Color.WHITE, 0.03))
	
	curves.add_child(_draw_curve(cd.gun_flat_start_p,
		cd.gun_flat_start_p + Vector3((cd.flat_end_x - cd.flat_start_x) * 0.4, 0, 0),
		cd.gun_flat_end_p + Vector3((cd.flat_start_x - cd.flat_end_x) * 0.4, 0, 0),
		cd.gun_flat_end_p, Color.WHITE, 0.03))
	
	curves.add_child(_draw_curve(cd.gun_flat_end_p,
		Vector3(cd.flat_end_x + (cd.gun_bow_p.x - cd.flat_end_x) * 0.5, cd.gunwale_y, cd.gun_flat_end_p.z),
		Vector3(cd.gun_bow_p.x + (cd.flat_end_x - cd.gun_bow_p.x) * 0.3, cd.gunwale_y + cd.height_diff_bow * 0.3, cd.gun_bow_p.z + cd.half_beam_max * 0.2),
		cd.gun_bow_p, Color.WHITE, 0.03))


static func _add_strake_curves(curves: Node3D, design: ShipDesignParams, cd: ShipCurveData) -> void:
	var strake_count = 5
	var strake_color = Color.ORANGE
	var rib_count = design.rib_count
	var rib_start_x = cd.rib_start_x
	var rib_end_x = cd.rib_end_x
	
	for s in range(1, strake_count + 1):
		var strake_t = float(s) / float(strake_count + 1)
		
		var strake_points_s: Array[Vector3] = []
		var strake_points_p: Array[Vector3] = []
		
		var stern_strake_point = BezierUtils.point(cd.stern_s_p0, cd.stern_s_p1, cd.stern_s_p2, cd.stern_s_p3, strake_t)
		strake_points_s.append(stern_strake_point)
		strake_points_p.append(stern_strake_point)
		
		for i in range(rib_count):
			var t = float(i) / float(max(1, rib_count - 1))
			var x = lerp(rib_start_x, rib_end_x, t)
			
			var spine_y = cd.get_spine_y(x)
			var gunwale = cd.get_gunwale_at_x(x)
			var rib_top_y = gunwale.y
			var rib_top_z = gunwale.z
			
			var rib_bottom = Vector3(x, spine_y, 0)
			var rib_top_s = Vector3(x, rib_top_y, -rib_top_z)
			var rib_top_p = Vector3(x, rib_top_y, rib_top_z)
			var rib_height = rib_top_y - spine_y
			
			var rib_p1_s = rib_bottom + Vector3(0, rib_height * 0.5, -rib_top_z * 0.5)
			var rib_p2_s = rib_top_s + Vector3(0, -rib_height * 0.3, 0)
			strake_points_s.append(BezierUtils.point(rib_bottom, rib_p1_s, rib_p2_s, rib_top_s, strake_t))
			
			var rib_p1_p = rib_bottom + Vector3(0, rib_height * 0.5, rib_top_z * 0.5)
			var rib_p2_p = rib_top_p + Vector3(0, -rib_height * 0.3, 0)
			strake_points_p.append(BezierUtils.point(rib_bottom, rib_p1_p, rib_p2_p, rib_top_p, strake_t))
		
		var bow_strake_point = BezierUtils.point(cd.bow_s_p0, cd.bow_s_p1, cd.bow_s_p2, cd.bow_s_p3, strake_t)
		strake_points_s.append(bow_strake_point)
		strake_points_p.append(bow_strake_point)
		
		for i in range(strake_points_s.size() - 1):
			var p0_s = strake_points_s[i]
			var p3_s = strake_points_s[i + 1]
			var mid_s = (p0_s + p3_s) * 0.5
			curves.add_child(_draw_curve(p0_s, p0_s.lerp(mid_s, 0.5), mid_s.lerp(p3_s, 0.5), p3_s, strake_color, 0.015))
			
			var p0_p = strake_points_p[i]
			var p3_p = strake_points_p[i + 1]
			var mid_p = (p0_p + p3_p) * 0.5
			curves.add_child(_draw_curve(p0_p, p0_p.lerp(mid_p, 0.5), mid_p.lerp(p3_p, 0.5), p3_p, strake_color, 0.015))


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


static func _create_labeled_point_with_meters(pos: Vector3, label: String, color: Color, keel_bottom_y: float, size: float = 0.1) -> Node3D:
	var height_above_keel = pos.y - keel_bottom_y
	var full_label = "%s (%.1fm)" % [label, height_above_keel]
	return _create_labeled_point(pos, full_label, color, size)
