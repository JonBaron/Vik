class_name FigureGenerator
extends RefCounted
## Creates a single figure (person) as Node3D for use anywhere in the game:
## ships, land, or other locations. No ship dependency; body_color is passed in.

# Skin tone for heads (slight random variation per figure)
const SKIN_BASE: Color = Color(0.82, 0.68, 0.55)  # Natural skin tone
const SKIN_VARIATION: float = 0.06  # Random ± variation for variety


## Create one figure with given proportions and outfit color.
## Caller chooses body_color (e.g. from ShipMaterials for ship crew, or custom for land).
static func create_figure(height: float, width: float, head_radius: float, body_color: Color) -> Node3D:
	var figure = Node3D.new()
	var outfit = body_color.darkened(0.1).lerp(Color(0.45, 0.45, 0.45), 0.12)  # Matte, slightly muted

	var body_height = height - head_radius * 2
	# Torso (upper body) - slightly wider, ~45% of body height
	var torso_height = body_height * 0.45
	var torso_radius = width * 0.52
	var torso = MeshInstance3D.new()
	var torso_mesh = CapsuleMesh.new()
	torso_mesh.height = torso_height
	torso_mesh.radius = torso_radius
	torso.mesh = torso_mesh
	torso.position.y = body_height - torso_height * 0.5
	var torso_mat = StandardMaterial3D.new()
	torso_mat.albedo_color = outfit
	torso_mat.roughness = 0.9
	torso.material_override = torso_mat
	figure.add_child(torso)

	# Legs (lower body) - ~55% of body height, slightly narrower
	var legs_height = body_height * 0.55
	var legs_radius = width * 0.42
	var legs = MeshInstance3D.new()
	var legs_mesh = CapsuleMesh.new()
	legs_mesh.height = legs_height
	legs_mesh.radius = legs_radius
	legs.mesh = legs_mesh
	legs.position.y = legs_height * 0.5
	legs.material_override = torso_mat
	figure.add_child(legs)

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
