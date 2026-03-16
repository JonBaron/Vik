extends Node3D
class_name ShipMeshGenerator
## Generates procedural 3D ship meshes using Bezier curves
## Based on hull parameters from GameData/ships.json

# Hull parameters (from JSON)
var ship_length: float = 10.0
var ship_beam: float = 2.5
var ship_depth: float = 0.8  # Height from keel to gunwale
var hull_fullness: float = 0.85
var stem_height_ratio: float = 0.6
var stem_curve: float = 0.5
var beam_position: float = 0.0
var strake_count: int = 8

# Generated mesh
var hull_mesh: MeshInstance3D
var material: StandardMaterial3D


func _ready() -> void:
	_create_material()


func _create_material() -> void:
	material = StandardMaterial3D.new()
	material.albedo_color = Color(0.45, 0.30, 0.18)  # Wood color
	material.roughness = 0.8
	material.metallic = 0.0


## Generate ship from hull parameters dictionary
func generate_from_params(params: Dictionary) -> void:
	if params.has("length_m"):
		ship_length = params.length_m
	if params.has("breadth_m") or params.has("beam_m"):
		ship_beam = params.get("breadth_m", params.get("beam_m", 2.5))
	if params.has("hull_fullness"):
		hull_fullness = params.hull_fullness
	if params.has("stem_height_ratio"):
		stem_height_ratio = params.stem_height_ratio
	if params.has("stem_curve"):
		stem_curve = params.stem_curve
	if params.has("beam_position"):
		beam_position = params.beam_position
	if params.has("strake_count"):
		strake_count = params.strake_count
	if params.has("keel_depth_ratio"):
		ship_depth = ship_beam * params.keel_depth_ratio * 2.5
	
	generate_mesh()


## Generate the 3D ship mesh (instance method)
func generate_mesh() -> void:
	# Remove old mesh if exists
	if hull_mesh:
		hull_mesh.queue_free()
	
	hull_mesh = MeshInstance3D.new()
	hull_mesh.mesh = _create_instance_hull_mesh()
	hull_mesh.material_override = material
	add_child(hull_mesh)


func _create_instance_hull_mesh() -> ArrayMesh:
	var mesh = ArrayMesh.new()
	var vertices = PackedVector3Array()
	var indices = PackedInt32Array()
	var normals = PackedVector3Array()
	
	var segments_length = 24  # Along ship length
	var segments_height = 6   # From keel to gunwale
	
	var half_length = ship_length * 0.5
	var half_beam = ship_beam * 0.5
	
	# Generate hull vertices
	# The hull is a 3D surface defined by:
	# - Bezier curve along length (same as 2D)
	# - Cross-section shape (V-hull with rounded bottom)
	
	for i in range(segments_length + 1):
		var t = float(i) / float(segments_length)  # 0 = bow, 1 = stern
		
		# X position along ship
		var x = half_length * (1.0 - 2.0 * t)
		
		# Hull width at this position (from 2D Bezier)
		var width_factor = _hull_width_factor(t)
		var local_half_beam = half_beam * width_factor
		
		# Generate cross-section at this position
		for j in range(segments_height + 1):
			var h = float(j) / float(segments_height)  # 0 = keel, 1 = gunwale
			
			# Cross-section shape: V-hull with slight curve
			# At keel (h=0): width = 0
			# At gunwale (h=1): width = local_half_beam
			var cross_width = local_half_beam * pow(h, 0.7)  # Slight V-shape
			var y = h * ship_depth - ship_depth * 0.3  # Keel below waterline
			
			# Add vertices for both sides (starboard and port)
			vertices.append(Vector3(x, y, -cross_width))  # Starboard
	
	# Now add port side vertices
	for i in range(segments_length + 1):
		var t = float(i) / float(segments_length)
		var x = half_length * (1.0 - 2.0 * t)
		var width_factor = _hull_width_factor(t)
		var local_half_beam = half_beam * width_factor
		
		for j in range(segments_height + 1):
			var h = float(j) / float(segments_height)
			var cross_width = local_half_beam * pow(h, 0.7)
			var y = h * ship_depth - ship_depth * 0.3
			vertices.append(Vector3(x, y, cross_width))  # Port
	
	# Generate indices for starboard side
	var verts_per_section = segments_height + 1
	for i in range(segments_length):
		for j in range(segments_height):
			var v0 = i * verts_per_section + j
			var v1 = v0 + 1
			var v2 = (i + 1) * verts_per_section + j
			var v3 = v2 + 1
			
			# Two triangles per quad
			indices.append(v0)
			indices.append(v2)
			indices.append(v1)
			
			indices.append(v1)
			indices.append(v2)
			indices.append(v3)
	
	# Generate indices for port side
	var port_offset = (segments_length + 1) * verts_per_section
	for i in range(segments_length):
		for j in range(segments_height):
			var v0 = port_offset + i * verts_per_section + j
			var v1 = v0 + 1
			var v2 = port_offset + (i + 1) * verts_per_section + j
			var v3 = v2 + 1
			
			# Reverse winding for port side
			indices.append(v0)
			indices.append(v1)
			indices.append(v2)
			
			indices.append(v1)
			indices.append(v3)
			indices.append(v2)
	
	# Connect keel (bottom vertices)
	for i in range(segments_length):
		var starboard_keel = i * verts_per_section
		var port_keel = port_offset + i * verts_per_section
		var next_starboard = (i + 1) * verts_per_section
		var next_port = port_offset + (i + 1) * verts_per_section
		
		indices.append(starboard_keel)
		indices.append(next_starboard)
		indices.append(port_keel)
		
		indices.append(port_keel)
		indices.append(next_starboard)
		indices.append(next_port)
	
	# Calculate normals (simple approximation)
	normals.resize(vertices.size())
	for idx in range(normals.size()):
		normals[idx] = Vector3.UP  # Will be recalculated
	
	# Create mesh arrays
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	arrays[Mesh.ARRAY_NORMAL] = normals
	
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	
	return mesh


func _hull_width_factor(t: float) -> float:
	# Same Bezier curve as 2D preview
	var t_shifted = t - beam_position
	var width_factor = sin(clamp(t_shifted, 0.0, 1.0) * PI)
	var exponent = 1.0 / hull_fullness * 0.85
	return pow(width_factor, exponent)


## Create a detailed ship with hull, oars, and accessories
## rib_count determines the number of oar pairs (1 pair per rib - 1)
static func create_ship_with_oars(length: float, beam: float, rib_count: int) -> Node3D:
	var ship_root = Node3D.new()
	ship_root.name = "Ship"
	
	# Create hull (pass rib_count for shape calculation)
	var hull = _create_hull_mesh(length, beam, rib_count)
	ship_root.add_child(hull)
	
	# Create curved stem/stern posts (stavner)
	var bow_stem = _create_stem(length, beam, rib_count, true)  # Bow (forward)
	ship_root.add_child(bow_stem)
	var stern_stem = _create_stem(length, beam, rib_count, false)  # Stern (aft)
	ship_root.add_child(stern_stem)
	
	# Create oars (1 pair per rib - 1)
	var oars = _create_oars(length, beam, rib_count)
	ship_root.add_child(oars)
	
	# Create shields along the gunwale (between oars)
	var shields = _create_shields(length, beam, rib_count)
	ship_root.add_child(shields)
	
	var oar_pairs = max(1, rib_count - 1)
	
	# Add steering oar (styreåre) for 3+ oar pairs (4+ ribs)
	if oar_pairs >= 3:
		var steering_oar = _create_steering_oar(length, beam)
		ship_root.add_child(steering_oar)
	
	# Add mast step (mastefot) for 4+ oar pairs (5+ ribs)
	if oar_pairs >= 4:
		var mast_step = _create_mast_step(length, beam)
		ship_root.add_child(mast_step)
	
	# Add mast for ships with 5+ ribs (4+ oar pairs)
	if rib_count >= 5:
		var mast = _create_mast(length, beam, rib_count)
		ship_root.add_child(mast)
	
	# Add wake effects (oar splashes and hull wake)
	var oar_wakes = _create_oar_wakes(length, beam, rib_count)
	ship_root.add_child(oar_wakes)
	
	# Hull wake disabled - ships are stationary/bobbing
	#var hull_wake = _create_hull_wake(length, beam)
	#ship_root.add_child(hull_wake)
	
	return ship_root


## Create a detailed ship mesh using Bezier curves
static func create_simple_ship(length: float, beam: float, rib_count: int = 5) -> MeshInstance3D:
	return _create_hull_mesh(length, beam, rib_count)


static func _create_hull_mesh(length: float, beam: float, rib_count: int = 5) -> MeshInstance3D:
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "Hull"
	
	var half_l = length * 0.5
	var half_b = beam * 0.5
	var depth = beam * 0.35
	
	# Higher detail segments
	var segments_length = 32  # Along ship length
	var segments_cross = 8    # Around cross-section (half, mirrored)
	
	var vertices = PackedVector3Array()
	var normals = PackedVector3Array()
	var indices = PackedInt32Array()
	
	# Calculate hull shape exponent based on ship size
	# Larger ships are more elongated/slim
	var size_factor = clamp(float(rib_count - 2) / 28.0, 0.0, 1.0)  # 0 for 2 ribs, 1 for 30 ribs
	var hull_exponent = 1.0 + size_factor * 0.5  # 1.0 to 1.5
	
	# Generate hull vertices using Bezier curves
	# Starboard side (negative Z)
	for i in range(segments_length + 1):
		var t = float(i) / float(segments_length)  # 0 = bow, 1 = stern
		var x = half_l * (1.0 - 2.0 * t)
		
		# Hull width using sin curve - more elongated for larger ships
		var base_width = sin(t * PI)
		var width_factor = pow(base_width, hull_exponent)
		var local_half_beam = half_b * width_factor
		
		# Generate cross-section points
		for j in range(segments_cross + 1):
			var h = float(j) / float(segments_cross)  # 0 = keel, 1 = gunwale
			
			# V-hull cross-section with curve
			var cross_width = local_half_beam * pow(h, 0.6)
			var y = h * depth - depth * 0.4  # Keel below waterline
			
			# Add slight outward curve to hull sides
			var hull_curve = sin(h * PI * 0.5) * 0.1 * local_half_beam
			cross_width += hull_curve
			
			vertices.append(Vector3(x, y, -cross_width))
	
	# Port side (positive Z) - mirror
	for i in range(segments_length + 1):
		var t = float(i) / float(segments_length)
		var x = half_l * (1.0 - 2.0 * t)
		
		var base_width = sin(t * PI)
		var width_factor = pow(base_width, hull_exponent)
		var local_half_beam = half_b * width_factor
		
		for j in range(segments_cross + 1):
			var h = float(j) / float(segments_cross)
			var cross_width = local_half_beam * pow(h, 0.6)
			var y = h * depth - depth * 0.4
			var hull_curve = sin(h * PI * 0.5) * 0.1 * local_half_beam
			cross_width += hull_curve
			
			vertices.append(Vector3(x, y, cross_width))
	
	# Generate indices for starboard side
	var verts_per_section = segments_cross + 1
	for i in range(segments_length):
		for j in range(segments_cross):
			var v0 = i * verts_per_section + j
			var v1 = v0 + 1
			var v2 = (i + 1) * verts_per_section + j
			var v3 = v2 + 1
			
			indices.append(v0)
			indices.append(v2)
			indices.append(v1)
			
			indices.append(v1)
			indices.append(v2)
			indices.append(v3)
	
	# Generate indices for port side
	var port_offset = (segments_length + 1) * verts_per_section
	for i in range(segments_length):
		for j in range(segments_cross):
			var v0 = port_offset + i * verts_per_section + j
			var v1 = v0 + 1
			var v2 = port_offset + (i + 1) * verts_per_section + j
			var v3 = v2 + 1
			
			# Reverse winding for port side
			indices.append(v0)
			indices.append(v1)
			indices.append(v2)
			
			indices.append(v1)
			indices.append(v3)
			indices.append(v2)
	
	# Connect keel (bottom vertices)
	for i in range(segments_length):
		var starboard_keel = i * verts_per_section
		var port_keel = port_offset + i * verts_per_section
		var next_starboard = (i + 1) * verts_per_section
		var next_port = port_offset + (i + 1) * verts_per_section
		
		indices.append(starboard_keel)
		indices.append(next_starboard)
		indices.append(port_keel)
		
		indices.append(port_keel)
		indices.append(next_starboard)
		indices.append(next_port)
	
	# Connect gunwale (top edge) - create deck/inside
	for i in range(segments_length):
		var starboard_top = i * verts_per_section + segments_cross
		var port_top = port_offset + i * verts_per_section + segments_cross
		var next_starboard_top = (i + 1) * verts_per_section + segments_cross
		var next_port_top = port_offset + (i + 1) * verts_per_section + segments_cross
		
		# Deck surface
		indices.append(starboard_top)
		indices.append(port_top)
		indices.append(next_starboard_top)
		
		indices.append(port_top)
		indices.append(next_port_top)
		indices.append(next_starboard_top)
	
	# Calculate smooth normals
	normals.resize(vertices.size())
	for idx in range(vertices.size()):
		normals[idx] = Vector3.ZERO
	
	# Accumulate face normals to vertices
	for idx in range(0, indices.size(), 3):
		var i0 = indices[idx]
		var i1 = indices[idx + 1]
		var i2 = indices[idx + 2]
		
		var v0_pos = vertices[i0]
		var v1_pos = vertices[i1]
		var v2_pos = vertices[i2]
		
		var edge1 = v1_pos - v0_pos
		var edge2 = v2_pos - v0_pos
		var face_normal = edge1.cross(edge2).normalized()
		
		normals[i0] += face_normal
		normals[i1] += face_normal
		normals[i2] += face_normal
	
	# Normalize all vertex normals
	for idx in range(normals.size()):
		normals[idx] = normals[idx].normalized()
	
	# Create mesh arrays
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	
	var mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	
	mesh_instance.mesh = mesh
	
	# Create wood material - warm golden brown like Gokstad
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.40, 0.25)  # Golden oak color
	mat.roughness = 0.7
	mat.metallic = 0.0
	mesh_instance.material_override = mat
	
	return mesh_instance


## Create oars for the ship (1 pair per rib - 1, so oars fit between ribs)
static func _create_oars(length: float, beam: float, rib_count: int) -> Node3D:
	var oars_root = Node3D.new()
	oars_root.name = "Oars"
	
	var half_l = length * 0.5
	var half_b = beam * 0.5
	var depth = beam * 0.35
	
	# Number of oar pairs = ribs - 1 (oars sit between ribs)
	var oar_pairs = max(1, rib_count - 1)
	
	# Oar dimensions scale with ship size
	var oar_length = beam * 1.8  # Oars extend past the beam
	var oar_thickness = 0.04 + (rib_count * 0.002)  # Thicker oars for larger ships
	
	# Oar material - slightly lighter wood
	var oar_mat = StandardMaterial3D.new()
	oar_mat.albedo_color = Color(0.6, 0.48, 0.32)  # Lighter ash/pine color
	oar_mat.roughness = 0.65
	
	# Place oars along the ship (between ribs, compressed towards center)
	for i in range(oar_pairs):
		# Position along ship (25% to 75% of length, compressed towards center)
		var t = 0.25 + (float(i) / float(max(1, oar_pairs - 1))) * 0.5 if oar_pairs > 1 else 0.5
		var x = half_l * (1.0 - 2.0 * t)
		
		# Hull width at this position - place oars well outside hull edge
		var width_factor = pow(sin(t * PI), 0.85)
		var local_half_beam = half_b * width_factor
		var _oar_offset = local_half_beam + beam * 0.3  # Place oars 30% of beam outside hull edge
		
		# Gunwale height
		var gunwale_y = depth * 0.6
		
		# Starboard oar (negative Z side, pointing outward in -Z direction)
		var starboard_oar = _create_single_oar(oar_length, oar_thickness, oar_mat)
		starboard_oar.position = Vector3(x, gunwale_y, -local_half_beam)
		starboard_oar.rotation.y = deg_to_rad(180)  # Rotate to point outward (-Z)
		starboard_oar.rotation.x = deg_to_rad(20)  # Angle down into water
		oars_root.add_child(starboard_oar)
		
		# Port oar (positive Z side, pointing outward in +Z direction)
		var port_oar = _create_single_oar(oar_length, oar_thickness, oar_mat)
		port_oar.position = Vector3(x, gunwale_y, local_half_beam)
		port_oar.rotation.x = deg_to_rad(20)  # Angle down into water
		oars_root.add_child(port_oar)
	
	return oars_root


## Create a single oar mesh
static func _create_single_oar(oar_length: float, thickness: float, oar_mat: StandardMaterial3D) -> MeshInstance3D:
	var oar = MeshInstance3D.new()
	oar.name = "Oar"
	
	# Create oar as a tapered cylinder
	var vertices = PackedVector3Array()
	var indices = PackedInt32Array()
	var segments = 6  # Hexagonal cross-section
	var length_segments = 4
	
	# Oar tapers from handle to blade
	# Offset so 90% extends outward, 10% inward (towards ship center)
	var inward_offset = oar_length * 0.1
	
	for li in range(length_segments + 1):
		var lt = float(li) / float(length_segments)
		var z = lt * oar_length - inward_offset  # Shift so handle is slightly inside
		
		# Taper: thick at handle (0), thin at middle, wider at blade (1)
		var radius: float
		if lt < 0.7:
			radius = thickness * (1.0 - lt * 0.5)  # Taper to middle
		else:
			radius = thickness * (0.65 + (lt - 0.7) * 1.5)  # Widen for blade
		
		for si in range(segments):
			var angle = float(si) / float(segments) * TAU
			var x = cos(angle) * radius
			var y = sin(angle) * radius
			vertices.append(Vector3(x, y, z))
	
	# Generate indices
	for li in range(length_segments):
		for si in range(segments):
			var v0 = li * segments + si
			var v1 = li * segments + ((si + 1) % segments)
			var v2 = (li + 1) * segments + si
			var v3 = (li + 1) * segments + ((si + 1) % segments)
			
			indices.append(v0)
			indices.append(v1)
			indices.append(v2)
			
			indices.append(v1)
			indices.append(v3)
			indices.append(v2)
	
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	
	var mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	
	oar.mesh = mesh
	oar.material_override = oar_mat
	
	return oar


## Create viking shields along the gunwale
static func _create_shields(length: float, beam: float, rib_count: int) -> Node3D:
	var shields_root = Node3D.new()
	shields_root.name = "Shields"
	
	var half_l = length * 0.5
	var half_b = beam * 0.5
	var depth = beam * 0.35
	var oar_pairs = max(1, rib_count - 1)
	
	# Shield size scales with ship (15% larger)
	var shield_radius = (0.15 + rib_count * 0.008) * 1.15
	
	# Available shield colors
	var all_colors = [
		Color(0.7, 0.15, 0.1),   # Red
		Color(0.8, 0.75, 0.2),   # Yellow/gold
		Color(0.15, 0.15, 0.6),  # Blue
		Color(0.2, 0.5, 0.2),    # Green
		Color(0.1, 0.1, 0.1),    # Black
	]
	
	# Pick 2 colors for this ship based on rib_count (deterministic)
	var color1 = all_colors[rib_count % all_colors.size()]
	var color2 = all_colors[(rib_count + 2) % all_colors.size()]
	
	# Place shields between oar positions
	for i in range(oar_pairs):
		var t = 0.25 + (float(i) / float(max(1, oar_pairs - 1))) * 0.5 if oar_pairs > 1 else 0.5
		var x = half_l * (1.0 - 2.0 * t)
		
		var width_factor = pow(sin(t * PI), 0.85)
		var local_half_beam = half_b * width_factor
		var gunwale_y = depth * 0.65
		
		# Offset shields slightly from oar positions
		var shield_x = x + (length * 0.02)  # Slight forward offset
		
		# Alternate between the 2 ship colors
		var color = color1 if (i % 2 == 0) else color2
		
		# Starboard shield - rotated to stand upright along hull
		var starboard_shield = _create_single_shield(shield_radius, color)
		starboard_shield.position = Vector3(shield_x, gunwale_y, -local_half_beam - 0.02)
		starboard_shield.rotation.y = deg_to_rad(90)  # Face outward from hull
		shields_root.add_child(starboard_shield)
		
		# Port shield - same color pattern
		var port_shield = _create_single_shield(shield_radius, color)
		port_shield.position = Vector3(shield_x, gunwale_y, local_half_beam + 0.02)
		port_shield.rotation.y = deg_to_rad(-90)  # Face outward (opposite side)
		shields_root.add_child(port_shield)
	
	return shields_root


## Create a single round viking shield
static func _create_single_shield(radius: float, color: Color) -> MeshInstance3D:
	var shield = MeshInstance3D.new()
	shield.name = "Shield"
	
	# Create flat disc mesh
	var vertices = PackedVector3Array()
	var indices = PackedInt32Array()
	var segments = 12
	
	# Center vertex
	vertices.append(Vector3(0, 0, 0))
	
	# Ring vertices
	for i in range(segments):
		var angle = float(i) / float(segments) * TAU
		vertices.append(Vector3(cos(angle) * radius, sin(angle) * radius, 0))
	
	# Triangle fan
	for i in range(segments):
		indices.append(0)
		indices.append(i + 1)
		indices.append(((i + 1) % segments) + 1)
	
	# Add rim vertices for thickness
	var rim_depth = radius * 0.1
	var rim_start = vertices.size()
	
	for i in range(segments):
		var angle = float(i) / float(segments) * TAU
		vertices.append(Vector3(cos(angle) * radius, sin(angle) * radius, rim_depth))
	
	# Rim triangles (side of shield)
	for i in range(segments):
		var v0 = i + 1
		var v1 = ((i + 1) % segments) + 1
		var v2 = rim_start + i
		var v3 = rim_start + ((i + 1) % segments)
		
		indices.append(v0)
		indices.append(v2)
		indices.append(v1)
		
		indices.append(v1)
		indices.append(v2)
		indices.append(v3)
	
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	
	var mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	
	shield.mesh = mesh
	
	# Shield material
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.6
	mat.metallic = 0.1
	shield.material_override = mat
	
	return shield


## Create steering oar (styreåre) on starboard side near stern
static func _create_steering_oar(length: float, beam: float) -> MeshInstance3D:
	var steering_oar = MeshInstance3D.new()
	steering_oar.name = "SteeringOar"
	
	var half_l = length * 0.5
	var half_b = beam * 0.5
	var depth = beam * 0.35
	
	# Steering oar - scaled appropriately (not too large)
	var rudder_length = beam * 0.6  # Much smaller
	var rudder_thickness = 0.03
	
	# Position: near stern (80%), starboard side
	var stern_t = 0.80
	var width_factor = pow(sin(stern_t * PI), 1.2)
	var hull_edge = half_b * width_factor
	var x_pos = half_l * (1.0 - 2.0 * stern_t)
	var gunwale_y = depth * 0.4
	
	# Create rudder mesh (simple tapered box)
	var vertices = PackedVector3Array()
	var indices = PackedInt32Array()
	
	var w = rudder_thickness
	var h = rudder_length * 0.08  # Narrower blade
	var l = rudder_length
	
	# Simple box vertices
	vertices.append(Vector3(-w, -h, 0))      # 0
	vertices.append(Vector3(w, -h, 0))       # 1
	vertices.append(Vector3(w, h, 0))        # 2
	vertices.append(Vector3(-w, h, 0))       # 3
	vertices.append(Vector3(-w, -h * 0.5, l))  # 4 (blade wider)
	vertices.append(Vector3(w, -h * 0.5, l))   # 5
	vertices.append(Vector3(w, h * 0.5, l))    # 6
	vertices.append(Vector3(-w, h * 0.5, l))   # 7
	
	# Box faces
	indices.append_array([0, 1, 2, 0, 2, 3])  # Front
	indices.append_array([4, 6, 5, 4, 7, 6])  # Back
	indices.append_array([0, 4, 5, 0, 5, 1])  # Bottom
	indices.append_array([3, 2, 6, 3, 6, 7])  # Top
	indices.append_array([0, 3, 7, 0, 7, 4])  # Left
	indices.append_array([1, 5, 6, 1, 6, 2])  # Right
	
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	
	var mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	steering_oar.mesh = mesh
	
	# Position and rotate (90 degree rotation so blade is vertical)
	steering_oar.position = Vector3(x_pos, gunwale_y, -hull_edge - 0.1)
	steering_oar.rotation.x = deg_to_rad(-25)  # Angled into water
	steering_oar.rotation.y = deg_to_rad(-10)
	steering_oar.rotation.z = deg_to_rad(90)   # Rotate blade vertical
	
	# Material
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.55, 0.42, 0.28)
	mat.roughness = 0.7
	steering_oar.material_override = mat
	
	return steering_oar


## Create mast step (mastefot) at center of ship
static func _create_mast_step(length: float, beam: float) -> MeshInstance3D:
	var mast_step = MeshInstance3D.new()
	mast_step.name = "MastStep"
	
	var depth = beam * 0.35
	@warning_ignore("unused_variable")
	var half_l = length * 0.5
	
	# Mast step dimensions - rectangular block
	var step_length = beam * 0.4
	var step_width = beam * 0.15
	var step_height = depth * 0.3
	
	# Position: center of ship (x = 0)
	var x_pos = 0.0
	var y_pos = depth * 0.5  # On deck
	
	# Create box mesh
	var box = BoxMesh.new()
	box.size = Vector3(step_length, step_height, step_width)
	mast_step.mesh = box
	
	mast_step.position = Vector3(x_pos, y_pos, 0)
	
	# Material - darker wood
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.35, 0.25, 0.15)
	mat.roughness = 0.75
	mast_step.material_override = mat
	
	return mast_step


## Create mast for sailing ships (5+ ribs)
static func _create_mast(length: float, beam: float, rib_count: int) -> Node3D:
	var mast_root = Node3D.new()
	mast_root.name = "Mast"
	
	var depth = beam * 0.35
	@warning_ignore("unused_variable")
	var half_l = length * 0.5
	
	# Mast height scales with ship size
	var mast_height = length * 0.48 + rib_count * 0.1  # 20% taller base
	var mast_radius = 0.03 + rib_count * 0.003
	
	# Position: center of ship (x = 0)
	var x_pos = 0.0
	var y_pos = depth * 0.5
	
	# Create mast pole (cylinder)
	var mast_pole = MeshInstance3D.new()
	mast_pole.name = "MastPole"
	var cylinder = CylinderMesh.new()
	cylinder.height = mast_height
	cylinder.top_radius = mast_radius * 0.6  # Tapers at top
	cylinder.bottom_radius = mast_radius
	cylinder.radial_segments = 8
	mast_pole.mesh = cylinder
	mast_pole.position = Vector3(x_pos, y_pos + mast_height * 0.5, 0)
	
	var mast_mat = StandardMaterial3D.new()
	mast_mat.albedo_color = Color(0.45, 0.32, 0.18)
	mast_mat.roughness = 0.8
	mast_pole.material_override = mast_mat
	mast_root.add_child(mast_pole)
	
	# Create yard (crossbeam for sail) - horizontal
	var yard = MeshInstance3D.new()
	yard.name = "Yard"
	var yard_mesh = CylinderMesh.new()
	var yard_length = beam * 1.5 + rib_count * 0.1
	yard_mesh.height = yard_length
	yard_mesh.top_radius = mast_radius * 0.4
	yard_mesh.bottom_radius = mast_radius * 0.4
	yard_mesh.radial_segments = 6
	yard.mesh = yard_mesh
	yard.position = Vector3(x_pos, y_pos + mast_height * 0.85, 0)
	yard.rotation.x = deg_to_rad(90)  # Horizontal
	yard.material_override = mast_mat
	mast_root.add_child(yard)
	
	return mast_root


## Create curved viking stem/stern post (stavn)
## is_bow: true for forward stem, false for stern post
static func _create_stem(length: float, beam: float, rib_count: int, is_bow: bool) -> MeshInstance3D:
	var stem = MeshInstance3D.new()
	stem.name = "BowStem" if is_bow else "SternPost"
	
	var half_l = length * 0.5
	var depth = beam * 0.35
	
	# Stem height scales with ship size (reduced height)
	var stem_height = depth * 0.9 + rib_count * 0.05
	var stem_thickness = 0.06 + rib_count * 0.003
	
	# Create curved stem using vertices
	var vertices = PackedVector3Array()
	var indices = PackedInt32Array()
	
	var curve_segments = 12
	var radial_segments = 6
	
	# Generate curved path for stem (quarter circle curving upward and back/forward)
	for i in range(curve_segments + 1):
		var t = float(i) / float(curve_segments)
		
		# Curve: starts at hull end, curves up and slightly back
		var curve_angle = t * PI * 0.45  # About 80 degrees of curve
		
		# Position along curve
		var curve_x: float
		var curve_y: float
		
		if is_bow:
			# Bow curves forward and up
			curve_x = half_l + sin(curve_angle) * stem_height * 0.4
			curve_y = depth * 0.3 + t * stem_height
		else:
			# Stern curves backward and up
			curve_x = -half_l - sin(curve_angle) * stem_height * 0.4
			curve_y = depth * 0.3 + t * stem_height
		
		# Thickness tapers towards top
		var local_thickness = stem_thickness * (1.0 - t * 0.5)
		
		# Generate circular cross-section at this point
		for j in range(radial_segments):
			var angle = float(j) / float(radial_segments) * TAU
			var offset_y = cos(angle) * local_thickness
			var offset_z = sin(angle) * local_thickness
			
			vertices.append(Vector3(curve_x, curve_y + offset_y, offset_z))
	
	# Generate indices for tube mesh
	for i in range(curve_segments):
		for j in range(radial_segments):
			var v0 = i * radial_segments + j
			var v1 = i * radial_segments + ((j + 1) % radial_segments)
			var v2 = (i + 1) * radial_segments + j
			var v3 = (i + 1) * radial_segments + ((j + 1) % radial_segments)
			
			indices.append(v0)
			indices.append(v1)
			indices.append(v2)
			
			indices.append(v1)
			indices.append(v3)
			indices.append(v2)
	
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = indices
	
	var mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	
	stem.mesh = mesh
	
	# Dark wood material
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.40, 0.28, 0.16)
	mat.roughness = 0.75
	stem.material_override = mat
	
	return stem


## Create oar wake splashes for use with ShipGenerator (new pipeline).
## Prefer create_oar_wakes_for_ship_with_curves(design, cd) so wake matches oar positions.
## Returns a Node3D with WakeSplash children at each oar position.
static func create_oar_wakes_for_ship(length: float, beam: float, rib_count: int) -> Node3D:
	return _create_oar_wakes(length, beam, rib_count)


## Create oar wake splashes using same positioning as ShipAccessoryGenerator.create_oars.
## Use this when building ships with design + ShipCurveData so wake aligns with oar tips.
static func create_oar_wakes_for_ship_with_curves(design: ShipDesignParams, cd: ShipCurveData) -> Node3D:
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


static func _create_wake_material() -> StandardMaterial3D:
	var wake_mat = StandardMaterial3D.new()
	wake_mat.albedo_color = Color(1.0, 1.0, 1.0, 0.6)
	wake_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wake_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wake_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return wake_mat


## Create waterline wake band around hull where it meets water (animated foam).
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


## Stern wake (kjølvann): tapered trail behind the stern, in ship local space.
## Bow = +X, stern = -X. This mesh extends from stern backward (-X).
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


## Create small white splash circles where oars hit water
static func _create_oar_wakes(length: float, beam: float, rib_count: int) -> Node3D:
	var wakes_root = Node3D.new()
	wakes_root.name = "OarWakes"
	
	var half_l = length * 0.5
	var half_b = beam * 0.5
	var oar_pairs = max(1, rib_count - 1)
	var oar_length = beam * 1.8
	var wake_mat = _create_wake_material()
	# Place wake splash at each oar tip
	for i in range(oar_pairs):
		var t = 0.25 + (float(i) / float(max(1, oar_pairs - 1))) * 0.5 if oar_pairs > 1 else 0.5
		var x = half_l * (1.0 - 2.0 * t)
		
		var width_factor = pow(sin(t * PI), 0.85)
		var local_half_beam = half_b * width_factor
		
		# Oar tip position (matches _create_single_oar: inward_offset 0.1, so 90% out)
		var oar_tip_distance = local_half_beam + oar_length * 0.9
		
		# Water level (slightly below ship)
		var water_y = -0.1
		
		# Wake size scales with oar/ship size
		var wake_radius = 0.15 + rib_count * 0.01
		
		# Starboard wake
		var starboard_wake = _create_wake_circle(wake_radius, wake_mat)
		starboard_wake.position = Vector3(x, water_y, -oar_tip_distance)
		wakes_root.add_child(starboard_wake)
		
		# Port wake
		var port_wake = _create_wake_circle(wake_radius, wake_mat)
		port_wake.position = Vector3(x, water_y, oar_tip_distance)
		wakes_root.add_child(port_wake)
	
	return wakes_root


## Create a single wake circle mesh
static func _create_wake_circle(radius: float, mat: StandardMaterial3D) -> MeshInstance3D:
	var wake = MeshInstance3D.new()
	wake.name = "WakeSplash"
	
	# Create a flat disc mesh
	var vertices = PackedVector3Array()
	var indices = PackedInt32Array()
	var segments = 12
	
	# Center vertex
	vertices.append(Vector3(0, 0, 0))
	
	# Ring vertices
	for i in range(segments):
		var angle = float(i) / float(segments) * TAU
		vertices.append(Vector3(cos(angle) * radius, 0, sin(angle) * radius))
	
	# Triangle fan indices
	for i in range(segments):
		indices.append(0)  # Center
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


## Create hull wake (V-shaped trail behind ship)
static func _create_hull_wake(length: float, beam: float) -> Node3D:
	var wake_root = Node3D.new()
	wake_root.name = "HullWake"
	
	var half_l = length * 0.5
	
	# Wake material - semi-transparent white foam
	var wake_mat = StandardMaterial3D.new()
	wake_mat.albedo_color = Color(0.95, 0.97, 1.0, 0.4)
	wake_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wake_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wake_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	
	# Create V-shaped wake mesh behind stern
	var wake_mesh = MeshInstance3D.new()
	wake_mesh.name = "WakeTrail"
	
	var vertices = PackedVector3Array()
	var colors = PackedColorArray()
	var indices = PackedInt32Array()
	
	var wake_length = length * 0.8
	var wake_width = beam * 0.6
	var segments = 8
	
	# Start at stern
	var stern_x = -half_l
	var water_y = -0.05
	
	# Create tapered V-shape vertices
	for i in range(segments + 1):
		var t = float(i) / float(segments)
		var x = stern_x - t * wake_length
		var width = wake_width * (1.0 - t * 0.7)  # Narrows towards end
		var alpha = 0.5 * (1.0 - t)  # Fades out
		
		# Left edge
		vertices.append(Vector3(x, water_y, -width))
		colors.append(Color(1.0, 1.0, 1.0, alpha))
		
		# Center
		vertices.append(Vector3(x, water_y, 0))
		colors.append(Color(1.0, 1.0, 1.0, alpha * 0.3))
		
		# Right edge
		vertices.append(Vector3(x, water_y, width))
		colors.append(Color(1.0, 1.0, 1.0, alpha))
	
	# Create triangles
	for i in range(segments):
		var row = i * 3
		var next_row = (i + 1) * 3
		
		# Left side triangles
		indices.append(row)
		indices.append(next_row)
		indices.append(row + 1)
		
		indices.append(row + 1)
		indices.append(next_row)
		indices.append(next_row + 1)
		
		# Right side triangles
		indices.append(row + 1)
		indices.append(next_row + 1)
		indices.append(row + 2)
		
		indices.append(row + 2)
		indices.append(next_row + 1)
		indices.append(next_row + 2)
	
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	
	var mesh = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	
	wake_mesh.mesh = mesh
	
	# Use vertex colors for alpha
	var vertex_color_mat = StandardMaterial3D.new()
	vertex_color_mat.vertex_color_use_as_albedo = true
	vertex_color_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	vertex_color_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	vertex_color_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	wake_mesh.material_override = vertex_color_mat
	
	wake_root.add_child(wake_mesh)
	
	return wake_root
