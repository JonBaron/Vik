class_name MastRiggingGenerator
extends RefCounted
## Generates mast, yard, and rigging (ropes) for ships.
## Sail is created here as well; see create_mast().


## Create mast with rigging. flag_color: color for the flag at mast top (null = no flag).
static func create_mast(design: ShipDesignParams, cd: ShipCurveData, flag_color: Color = Color(0.8, 0.1, 0.1)) -> Node3D:
	var mast_root = Node3D.new()
	mast_root.name = "MastAndRigging"
	
	var mast_height := design.length * 0.75  # mast total height = 85% of ship length
	var mast_radius = 0.05 + design.rib_count * 0.003
	
	var gunwale_y = cd.gunwale_y_center
	# Slightly lower so rigging meets bordgang
	var rigging_drop = design.beam * 0.03
	var attach_y = gunwale_y - rigging_drop
	# Same deck level as hull mesh (0.5 m below gunwale at midship)
	var deck_y = gunwale_y - HullMeshGenerator.DECK_OFFSET_BELOW_GUNWALE_M
	
	var _mast_top = Vector3(0, deck_y + mast_height, 0)
	# Rigging attaches ~10% below mast top (yard, stays, shrouds)
	var rigging_top = Vector3(0, deck_y + mast_height * 0.90, 0)
	var yard_height = deck_y + mast_height * 0.75
	# Yard and sail close to the mast but slightly forward (toward bow); bow is +X
	var yard_forward_offset = design.beam * 0.12
	
	var wood_mat = ShipMaterials.oar_wood()
	var rope_mat = ShipMaterials.rope()
	
	# Mast pole
	var pole = MeshInstance3D.new()
	pole.name = "MastPole"
	var cylinder = CylinderMesh.new()
	cylinder.height = mast_height
	cylinder.top_radius = mast_radius * 0.6
	cylinder.bottom_radius = mast_radius
	pole.mesh = cylinder
	pole.position = Vector3(0, deck_y + mast_height * 0.5, 0)
	pole.material_override = wood_mat
	mast_root.add_child(pole)
	
	# Yard (horizontal beam) – forward of mast; 30% wider than base
	var yard_length = design.beam * 1.5 * 1.3
	var yard = MeshInstance3D.new()
	yard.name = "Yard"
	var yard_mesh = CylinderMesh.new()
	yard_mesh.height = yard_length
	yard_mesh.top_radius = mast_radius * 0.35
	yard_mesh.bottom_radius = mast_radius * 0.35
	yard.mesh = yard_mesh
	yard.position = Vector3(yard_forward_offset, yard_height, 0)
	yard.rotation.x = deg_to_rad(90)
	yard.material_override = wood_mat
	mast_root.add_child(yard)
	
	# Sail – 7x8 grid under the yard, bulged; 50% solid color, 50% alternating columns (two colors)
	var sail_height: float = mast_height * 0.55
	var sail_color_1 := ShipMaterials.get_random_top_strake_color()
	var sail_color_2: Color = sail_color_1 if randf() < 0.5 else ShipMaterials.get_random_top_strake_color()
	var sail_mesh_instance := _create_sail(yard_height, yard_length, sail_height, yard_forward_offset, sail_color_1, sail_color_2)
	mast_root.add_child(sail_mesh_instance)
	
	# Flag at mast top
	var flag_mesh := _create_flag(deck_y + mast_height, design.beam, flag_color)
	mast_root.add_child(flag_mesh)
	
	# Forestay - to bow (attachment slightly down toward bordgang)
	var bow_gunwale = cd.get_gunwale_at_t(0.95)
	var bow_attachment = Vector3(cd.bow_top.x * 0.9, bow_gunwale.y - rigging_drop, 0)
	mast_root.add_child(_create_rope(rigging_top, bow_attachment, rope_mat, 0.02))
	
	# Backstay - to stern
	var stern_gunwale = cd.get_gunwale_at_t(0.05)
	var stern_attachment = Vector3(cd.stern_top.x * 0.9, stern_gunwale.y - rigging_drop, 0)
	mast_root.add_child(_create_rope(rigging_top, stern_attachment, rope_mat, 0.02))
	
	# Shrouds
	var shroud_count = 3
	for i in range(shroud_count):
		var t = float(i) / float(shroud_count - 1) if shroud_count > 1 else 0.5
		var x_offset = lerp(-design.length * 0.15, design.length * 0.15, t)
		
		var starboard_attach = Vector3(x_offset, attach_y, cd.half_beam_max)   # styrbord = +Z
		mast_root.add_child(_create_rope(rigging_top, starboard_attach, rope_mat, 0.015))
		
		var port_attach = Vector3(x_offset, attach_y, -cd.half_beam_max)  # babord = -Z
		mast_root.add_child(_create_rope(rigging_top, port_attach, rope_mat, 0.015))
	
	# Yard lifts (yard ends are forward of mast with the yard)
	var yard_end_starboard = Vector3(yard_forward_offset, yard_height, yard_length * 0.5)   # styrbord = +Z
	var yard_end_port = Vector3(yard_forward_offset, yard_height, -yard_length * 0.5)  # babord = -Z
	mast_root.add_child(_create_rope(rigging_top, yard_end_starboard, rope_mat, 0.012))
	mast_root.add_child(_create_rope(rigging_top, yard_end_port, rope_mat, 0.012))
	
	# Braces
	var brace_starboard = Vector3(cd.stern_top.x * 0.5, deck_y, cd.half_beam_max * 0.8)   # styrbord = +Z
	mast_root.add_child(_create_rope(yard_end_starboard, brace_starboard, rope_mat, 0.012))
	
	var brace_port = Vector3(cd.stern_top.x * 0.5, deck_y, -cd.half_beam_max * 0.8)  # babord = -Z
	mast_root.add_child(_create_rope(yard_end_port, brace_port, rope_mat, 0.012))
	
	return mast_root


## 7x8 grid sail hanging from yard; four surfaces (front/back × even/odd columns). Alternating columns use color1/color2.
static func _create_sail(yard_height: float, yard_length: float, sail_height: float, yard_forward_offset: float, color1: Color, color2: Color) -> MeshInstance3D:
	const GRID_ROWS := 7
	const GRID_COLS := 8
	var sail = MeshInstance3D.new()
	sail.name = "Sail"
	# Local: Y = down from yard (0 to -sail_height), Z = across (-yard_length/2 .. +yard_length/2), X = bulge (wind)
	# Deeper bulge like reference: max around mid-height, curved foot, rounded cross-section
	var bulge_amplitude := yard_length * 0.19  # half of previous (0.38)
	var verts_front := PackedVector3Array()
	var normals_front := PackedVector3Array()
	for i in GRID_ROWS:
		for j in GRID_COLS:
			var y := lerpf(0.0, -sail_height, float(i) / float(GRID_ROWS - 1))
			var z := lerpf(-yard_length * 0.5, yard_length * 0.5, float(j) / float(GRID_COLS - 1))
			var from_top: float = float(i) / float(GRID_ROWS - 1)  # 0 at yard, 1 at bottom
			var from_center_z: float = 1.0 - abs(2.0 * float(j) / float(GRID_COLS - 1) - 1.0)  # 1 at center, 0 at edges
			# Height profile: peak at mid-height (sin), plus some at foot so bottom edge curves
			var height_factor: float = (sin(PI * from_top) + 0.3 * from_top) / 1.2
			# Cross-section: round pocket, strongest in center
			var bulge: float = bulge_amplitude * height_factor * (0.25 + 0.75 * from_center_z)
			var x: float = bulge
			verts_front.append(Vector3(x, y, z))
			normals_front.append(Vector3(1, 0, 0))
	var verts_back := PackedVector3Array()
	var normals_back := PackedVector3Array()
	for k in verts_front.size():
		verts_back.append(verts_front[k])
		normals_back.append(Vector3(-1, 0, 0))
	# Column j: alternating color. Quads have j in 0..GRID_COLS-2; quad at j uses color for column j.
	var indices_front_even := PackedInt32Array()
	var indices_front_odd := PackedInt32Array()
	var indices_back_even := PackedInt32Array()
	var indices_back_odd := PackedInt32Array()
	for i in GRID_ROWS - 1:
		for j in GRID_COLS - 1:
			var i0 := i * GRID_COLS + j
			var i1 := i * GRID_COLS + (j + 1)
			var i2 := (i + 1) * GRID_COLS + (j + 1)
			var i3 := (i + 1) * GRID_COLS + j
			if j % 2 == 0:
				indices_front_even.append_array([i0, i1, i2, i0, i2, i3])
				indices_back_even.append_array([i0, i2, i1, i0, i3, i2])
			else:
				indices_front_odd.append_array([i0, i1, i2, i0, i2, i3])
				indices_back_odd.append_array([i0, i2, i1, i0, i3, i2])
	var arr_mesh := ArrayMesh.new()
	var surfaces := [
		[verts_front, normals_front, indices_front_even],
		[verts_front, normals_front, indices_front_odd],
		[verts_back, normals_back, indices_back_even],
		[verts_back, normals_back, indices_back_odd],
	]
	for s in surfaces:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = s[0]
		arr[Mesh.ARRAY_NORMAL] = s[1]
		arr[Mesh.ARRAY_INDEX] = s[2]
		arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	sail.mesh = arr_mesh
	var mat1: StandardMaterial3D = ShipMaterials.sail_colored(color1)
	var mat2: StandardMaterial3D = ShipMaterials.sail_colored(color2)
	sail.set_surface_override_material(0, mat1)
	sail.set_surface_override_material(1, mat2)
	sail.set_surface_override_material(2, mat1)
	sail.set_surface_override_material(3, mat2)
	# Top edge at yard; sail hangs down. Center X already in mesh (bulge), position so top at yard_height
	sail.position = Vector3(yard_forward_offset, yard_height, 0)
	return sail


## Small flag at mast top. Hangs from mast toward starboard (+Z); one edge at mast center.
static func _create_flag(mast_top_y: float, beam: float, flag_color: Color) -> MeshInstance3D:
	var flag = MeshInstance3D.new()
	flag.name = "Flag"
	var w := beam * 0.40  # Width (Z) – extends from mast to one side
	var h := beam * 0.20  # Height (hangs down in -Y)
	# Vertices: left edge at mast (Z=0), right edge at +Z
	var verts := PackedVector3Array([
		Vector3(0, 0, 0),    # Top left (at mast)
		Vector3(0, 0, w),    # Top right
		Vector3(0, -h, w),   # Bottom right
		Vector3(0, -h, 0),   # Bottom left (at mast)
	])
	var normals := PackedVector3Array([
		Vector3(1, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 0), Vector3(1, 0, 0),
	])
	var indices := PackedInt32Array([0, 1, 2, 0, 2, 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_INDEX] = indices
	var arr_mesh := ArrayMesh.new()
	arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	flag.mesh = arr_mesh
	flag.material_override = ShipMaterials.sail_colored(flag_color)
	flag.position = Vector3(0, mast_top_y, 0)
	return flag


static func _create_rope(start: Vector3, end: Vector3, mat: StandardMaterial3D, radius: float) -> MeshInstance3D:
	var rope = MeshInstance3D.new()
	rope.name = "Rope"
	
	var length = start.distance_to(end)
	var midpoint = (start + end) * 0.5
	
	var rope_mesh = CylinderMesh.new()
	rope_mesh.height = length
	rope_mesh.top_radius = radius
	rope_mesh.bottom_radius = radius
	rope_mesh.radial_segments = 6
	rope.mesh = rope_mesh
	rope.material_override = mat
	rope.position = midpoint
	
	var direction = (end - start).normalized()
	if direction.length() > 0.001:
		var up = Vector3.UP
		if abs(direction.dot(up)) > 0.99:
			up = Vector3.FORWARD
		var z_axis = direction.cross(up).normalized()
		var x_axis = z_axis.cross(direction).normalized()
		rope.basis = Basis(x_axis, direction, z_axis)
	
	return rope
