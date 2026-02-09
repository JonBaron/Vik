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
	
	var mast_top = Vector3(0, deck_y + mast_height, 0)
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
	
	# Sail – directly under the yard, same X offset (commented out for now)
	# var sail_height = mast_height * 0.55
	# var sail_mesh_instance = _create_sail(yard_height, yard_length, sail_height, yard_forward_offset)
	# mast_root.add_child(sail_mesh_instance)
	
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


static func _create_sail(yard_height: float, yard_length: float, sail_height: float, yard_forward_offset: float = 0.0) -> MeshInstance3D:
	var sail = MeshInstance3D.new()
	sail.name = "Sail"
	var plane = PlaneMesh.new()
	# PlaneMesh default is XZ (horizontal, FACE_Y); size is (X, Z). We want yard along Z, height along Y.
	# Use size (sail_height, yard_length) = (X, Z); then rotate 90° around Z so X -> Y → vertical YZ plane
	plane.size = Vector2(sail_height, yard_length)
	sail.mesh = plane
	sail.material_override = ShipMaterials.sail()
	# Stand up horizontal plane to vertical (YZ): rotate 90° around Z
	sail.rotation.z = deg_to_rad(90)
	# Directly under yard: same X as yard, top edge at yard_height
	sail.position = Vector3(yard_forward_offset, yard_height - sail_height * 0.5, 0)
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
