class_name MastRiggingGenerator
extends RefCounted
## Generates mast, yard, and rigging (ropes) for ships.
## Sail is created here as well; see create_mast().


## Create mast with rigging
static func create_mast(design: ShipDesignParams, cd: ShipCurveData) -> Node3D:
	var mast_root = Node3D.new()
	mast_root.name = "MastAndRigging"
	
	var mast_height = design.length * 0.48 * 1.2  # ~20% taller mast
	var mast_radius = 0.05 + design.rib_count * 0.002
	
	var keel_y = cd.keel_center.y
	var gunwale_y = cd.gunwale_y_center
	# Slightly lower so rigging meets bordgang
	var rigging_drop = design.beam * 0.03
	var attach_y = gunwale_y - rigging_drop
	var deck_height_ratio = 0.60
	var deck_y = keel_y + (gunwale_y - keel_y) * deck_height_ratio
	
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
	
	# Sail – 7x7 grid under the yard, bulged as if filled with wind (front + back surfaces)
	var sail_height: float = mast_height * 0.55
	var sail_mesh_instance := _create_sail(yard_height, yard_length, sail_height, yard_forward_offset)
	mast_root.add_child(sail_mesh_instance)
	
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


## 7x7 grid sail hanging from yard; two surfaces (front + back). Bulges in +X as if filled with wind.
static func _create_sail(yard_height: float, yard_length: float, sail_height: float, yard_forward_offset: float = 0.0) -> MeshInstance3D:
	const GRID_SIZE := 7
	var sail = MeshInstance3D.new()
	sail.name = "Sail"
	# Local: Y = down from yard (0 to -sail_height), Z = across (-yard_length/2 .. +yard_length/2), X = bulge (wind)
	var bulge_amplitude := yard_length * 0.18
	var verts_front := PackedVector3Array()
	var normals_front := PackedVector3Array()
	for i in GRID_SIZE:
		for j in GRID_SIZE:
			var y := lerpf(0.0, -sail_height, float(i) / float(GRID_SIZE - 1))
			var z := lerpf(-yard_length * 0.5, yard_length * 0.5, float(j) / float(GRID_SIZE - 1))
			var from_top: float = float(i) / float(GRID_SIZE - 1)  # 0 at yard, 1 at bottom
			var from_center_z: float = 1.0 - abs(2.0 * float(j) / float(GRID_SIZE - 1) - 1.0)  # 1 at center, 0 at edges
			var bulge: float = bulge_amplitude * from_top * (0.4 + 0.6 * from_center_z)  # zero at yard, max toward center
			var x: float = bulge
			verts_front.append(Vector3(x, y, z))
			normals_front.append(Vector3(1, 0, 0))
	var verts_back := PackedVector3Array()
	var normals_back := PackedVector3Array()
	for k in verts_front.size():
		verts_back.append(verts_front[k])
		normals_back.append(Vector3(-1, 0, 0))
	var indices_front := PackedInt32Array()
	var indices_back := PackedInt32Array()
	for i in GRID_SIZE - 1:
		for j in GRID_SIZE - 1:
			var i0 := i * GRID_SIZE + j
			var i1 := i * GRID_SIZE + (j + 1)
			var i2 := (i + 1) * GRID_SIZE + (j + 1)
			var i3 := (i + 1) * GRID_SIZE + j
			# Front (normal +X): CCW when viewed from +X
			indices_front.append_array([i0, i1, i2, i0, i2, i3])
			# Back (normal -X): opposite winding
			indices_back.append_array([i0, i2, i1, i0, i3, i2])
	var arrays_front := []
	arrays_front.resize(Mesh.ARRAY_MAX)
	arrays_front[Mesh.ARRAY_VERTEX] = verts_front
	arrays_front[Mesh.ARRAY_NORMAL] = normals_front
	arrays_front[Mesh.ARRAY_INDEX] = indices_front
	var arrays_back := []
	arrays_back.resize(Mesh.ARRAY_MAX)
	arrays_back[Mesh.ARRAY_VERTEX] = verts_back
	arrays_back[Mesh.ARRAY_NORMAL] = normals_back
	arrays_back[Mesh.ARRAY_INDEX] = indices_back
	var arr_mesh := ArrayMesh.new()
	arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays_front)
	arr_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays_back)
	sail.mesh = arr_mesh
	sail.material_override = ShipMaterials.sail()
	# Top edge at yard; sail hangs down. Center X already in mesh (bulge), position so top at yard_height
	sail.position = Vector3(yard_forward_offset, yard_height, 0)
	return sail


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
