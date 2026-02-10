class_name FigureGenerator
extends RefCounted
## Creates a single figure (person) as Node3D for use anywhere in the game:
## ships, land, or other locations. No ship dependency; body_color is passed in.

# Skin tone for heads (slight random variation per figure)
const SKIN_BASE: Color = Color(0.82, 0.68, 0.55)  # Natural skin tone
const SKIN_VARIATION: float = 0.12  # Random ± variation for variety

# Leg color (e.g. trousers/breeches)
const LEG_COLOR: Color = Color("#645546")

# Head size (same for all figures)
const HEAD_RADIUS: float = 0.15


## Create one figure with given proportions and outfit color.
## Caller chooses body_color (e.g. from ShipMaterials for ship crew, or custom for land).
static func create_figure(height: float, width: float, body_color: Color) -> Node3D:
	var figure = Node3D.new()
	var outfit = body_color.darkened(0.1).lerp(Color(0.45, 0.45, 0.45), 0.12)  # Matte, slightly muted

	var head_radius = HEAD_RADIUS
	var body_height = height - head_radius * 2
	# Torso (upper body) - slightly wider, ~45% of body height
	var torso_height = body_height * 0.45
	var torso_radius = width * 0.52
	var torso = MeshInstance3D.new()
	var torso_mesh = CapsuleMesh.new()
	torso_mesh.height = torso_height
	torso_mesh.radius = torso_radius
	torso.mesh = torso_mesh
	# Lower torso 10% over legs (overlap)
	torso.position.y = body_height - torso_height * 0.6
	var torso_mat = StandardMaterial3D.new()
	torso_mat.albedo_color = outfit
	torso_mat.roughness = 0.9
	torso.material_override = torso_mat
	figure.add_child(torso)

	# Two arms - same color as torso, ~10° out from shoulder (5° each from vertical)
	var arm_length = body_height * 0.38
	var arm_radius = width * 0.14
	var arm_x = torso_radius + arm_radius * 0.8  # Just outside torso
	const ARM_SPLAY_DEG: float = -5.0  # Each arm 5° out = 10° between them
	# Place arm so top is at shoulder (torso top), hanging down
	var shoulder_y = body_height - torso_height * 0.35  # Torso top
	var arm_y = shoulder_y - arm_length * 0.25  # Arm center = shoulder - half length
	for side in [-1.0, 1.0]:  # left (-1), right (1)
		var arm = MeshInstance3D.new()
		var arm_mesh = CapsuleMesh.new()
		arm_mesh.height = arm_length
		arm_mesh.radius = arm_radius
		arm.mesh = arm_mesh
		arm.position.x = side * arm_x
		arm.position.y = arm_y
		arm.rotation.z = -side * deg_to_rad(ARM_SPLAY_DEG)  # Splay outward from body
		arm.material_override = torso_mat
		figure.add_child(arm)

	# Two legs (lower body) - ~55% of body height, 10° apart (5° each from vertical)
	var leg_height = body_height * 0.55
	var leg_radius = width * 0.22  # Each leg ~half of former combined width
	var leg_spacing = width * 0.32  # Gap between legs
	const LEG_SPLAY_DEG: float = 5.0  # Each leg 5° out = 10° between them
	var leg_mat = StandardMaterial3D.new()
	leg_mat.albedo_color = LEG_COLOR
	leg_mat.roughness = 0.9
	for side in [-1.0, 1.0]:  # left (-1), right (1)
		var leg = MeshInstance3D.new()
		var leg_mesh = CapsuleMesh.new()
		leg_mesh.height = leg_height
		leg_mesh.radius = leg_radius
		leg.mesh = leg_mesh
		leg.position.x = side * leg_spacing
		leg.position.y = leg_height * 0.5
		leg.rotation.z = deg_to_rad(side * LEG_SPLAY_DEG)  # Splay outward
		leg.material_override = leg_mat
		figure.add_child(leg)

	var head = MeshInstance3D.new()
	var head_mesh = SphereMesh.new()
	head_mesh.radius = head_radius
	head_mesh.height = head_radius * 2
	head.mesh = head_mesh
	head.position.y = body_height + head_radius

	# Skin color with slight random variation per figure
	var skin_r = clampf(SKIN_BASE.r + (randf() - 0.5) * 2.0 * SKIN_VARIATION, 0.0, 1.0)
	var skin_g = clampf(SKIN_BASE.g + (randf() - 0.5) * 2.0 * SKIN_VARIATION, 0.0, 1.0)
	var skin_b = clampf(SKIN_BASE.b + (randf() - 0.5) * 2.0 * SKIN_VARIATION, 0.0, 1.0)
	var head_mat = StandardMaterial3D.new()
	head_mat.albedo_color = Color(skin_r, skin_g, skin_b)
	head_mat.roughness = 0.7
	head.material_override = head_mat
	figure.add_child(head)

	return figure
