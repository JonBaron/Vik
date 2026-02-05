class_name ShipAccessoryGenerator
extends RefCounted
## Generates ship accessories: oars, shields, mast, rigging, crew

# Crew outfit colors = same palette as top strake (ShipMaterials.TOP_STRAKE_COLORS)

# Skin tone for crew heads (slight random variation per figure)
const SKIN_BASE: Color = Color(0.82, 0.68, 0.55)  # Natural skin tone
const SKIN_VARIATION: float = 0.06  # Random ± variation for variety


## Create oars for the ship
static func create_oars(design: ShipDesignParams, cd: ShipCurveData) -> Node3D:
	var oars = Node3D.new()
	oars.name = "Oars"
	
	var dims = ShipDesignParams.calculate_dimensions(design.rib_count)
	var oar_pairs: int = dims["oar_pairs"]
	
	var oar_length = design.beam * 1.5
	var oar_inboard = oar_length * 0.3
	var oar_mat = ShipMaterials.oar_wood()
	
	# Use spine points for positioning; compress 10% toward mast (center)
	var stern_x = cd.stern_top.x
	var bow_x = cd.bow_top.x
	var center_x = (stern_x + bow_x) * 0.5
	var oar_start_x = lerp(stern_x * 0.85, center_x, 0.1)
	var oar_end_x = lerp(bow_x * 0.85, center_x, 0.1)
	
	for i in range(oar_pairs):
		var t = float(i + 0.5) / float(oar_pairs)
		var x = lerp(oar_start_x, oar_end_x, t)
		# Oar t along ship: 0.15..0.85 (compressed 10% toward center from 0.1..0.9)
		var ship_t = lerp(0.15, 0.85, t)
		var gunwale = cd.get_gunwale_at_t(ship_t)
		var gunwale_y = gunwale.y
		var half_width = gunwale.z
		
		var s_oar = _create_single_oar(oar_length, oar_inboard, oar_mat, true)
		s_oar.position = Vector3(x, gunwale_y, half_width)   # styrbord = +Z
		oars.add_child(s_oar)
		
		var p_oar = _create_single_oar(oar_length, oar_inboard, oar_mat, false)
		p_oar.position = Vector3(x, gunwale_y, -half_width)  # babord = -Z
		oars.add_child(p_oar)
	
	return oars


static func _create_single_oar(total_length: float, inboard: float, mat: StandardMaterial3D, is_starboard: bool) -> Node3D:
	var oar_root = Node3D.new()
	oar_root.name = "Oar"
	
	var outboard = total_length - inboard
	var z_dir = 1.0 if is_starboard else -1.0  # styrbord +Z, babord -Z
	var tilt_angle = deg_to_rad(25)
	
	var shaft = MeshInstance3D.new()
	var shaft_mesh = CylinderMesh.new()
	shaft_mesh.height = total_length
	shaft_mesh.top_radius = 0.025
	shaft_mesh.bottom_radius = 0.035
	shaft_mesh.radial_segments = 6
	shaft.mesh = shaft_mesh
	shaft.material_override = mat
	shaft.rotation.x = deg_to_rad(90)
	
	var shaft_center_offset = (total_length / 2.0 - inboard)
	shaft.position.z = z_dir * shaft_center_offset
	oar_root.add_child(shaft)
	
	var blade = MeshInstance3D.new()
	var blade_mesh = BoxMesh.new()
	blade_mesh.size = Vector3(0.12, 0.02, 0.5)
	blade.mesh = blade_mesh
	blade.material_override = mat
	blade.position.z = z_dir * (outboard - 0.25)
	oar_root.add_child(blade)
	
	oar_root.rotation.x = tilt_angle * z_dir
	return oar_root


## Create steering oar (styrror/bekkvin) on starboard side, along ripa.
## Single mesh: shaft (cylinder) from gunwale down + flat blade at bottom. Wood texture.
static func create_steering_oar(design: ShipDesignParams, cd: ShipCurveData) -> Node3D:
	var root = Node3D.new()
	root.name = "SteeringOar"
	var wood_mat = ShipMaterials.oar_wood()
	# Place 15% from stern along ship (5% further forward than before), starboard side, 10% up from gunwale
	var t_stern = 0.15
	var gunwale_pt = cd.get_gunwale_point(t_stern)
	var gunwale_at = cd.get_gunwale_at_t(t_stern)
	var raise_y = (cd.gunwale_y_center - cd.keel_center.y) * 0.10
	root.position = Vector3(gunwale_pt.x, gunwale_at["y"] + raise_y, gunwale_at["z"] * 1.02)  # styrbord = +Z
	# Angled 30° (tip inward toward ship)
	root.rotation.z = deg_to_rad(-30)
	var shaft_length = design.beam * 0.5
	var shaft_radius = 0.05
	var blade_height = design.beam * 0.35
	var blade_width = design.beam * 0.20
	var blade_thickness = 0.06
	# Shaft: cylinder along -Y (down from gunwale)
	var shaft = MeshInstance3D.new()
	shaft.name = "Shaft"
	var shaft_mesh = CylinderMesh.new()
	shaft_mesh.height = shaft_length
	shaft_mesh.top_radius = shaft_radius * 0.85
	shaft_mesh.bottom_radius = shaft_radius
	shaft_mesh.radial_segments = 8
	shaft.mesh = shaft_mesh
	shaft.material_override = wood_mat
	shaft.position.y = -shaft_length * 0.5
	root.add_child(shaft)
	# Blade: flat plate at bottom (rudder blade), rotated 90° around shaft so it cuts the water edge-on
	var blade = MeshInstance3D.new()
	blade.name = "Blade"
	var blade_mesh = BoxMesh.new()
	blade_mesh.size = Vector3(blade_thickness, blade_height, blade_width)
	blade.mesh = blade_mesh
	blade.material_override = wood_mat
	blade.position.y = -shaft_length - blade_height * 0.5
	blade.rotation.y = deg_to_rad(90)  # 90° around shaft (Y)
	root.add_child(blade)
	return root


## Create shields along the gunwale
static func create_shields(design: ShipDesignParams, cd: ShipCurveData) -> Node3D:
	var shields = Node3D.new()
	shields.name = "Shields"
	
	var dims = ShipDesignParams.calculate_dimensions(design.rib_count)
	var count: int = dims["oar_pairs"]
	
	var radius = 0.2 + design.rib_count * 0.008
	var colors = [Color(0.7, 0.15, 0.1), Color(0.8, 0.75, 0.2)]
	var color1 = colors[design.rib_count % 2]
	var color2 = colors[(design.rib_count + 1) % 2]
	
	for i in range(count):
		var t = lerp(0.1, 0.9, float(i + 1.0) / float(count + 1))
		var spine_pt = cd.get_spine_point(t)
		var gunwale = cd.get_gunwale_at_t(t)
		var x = spine_pt.x
		var y = gunwale.y * 1.05
		var half_width = gunwale.z
		var color = color1 if (i % 2 == 0) else color2
		
		var s_shield = _create_shield_mesh(radius, color)
		s_shield.position = Vector3(x, y, half_width + 0.05)  # styrbord = +Z
		s_shield.rotation.x = deg_to_rad(90)
		shields.add_child(s_shield)
		
		var p_shield = _create_shield_mesh(radius, color)
		p_shield.position = Vector3(x, y, -half_width - 0.05)  # babord = -Z
		p_shield.rotation.x = deg_to_rad(-90)
		shields.add_child(p_shield)
	
	return shields


static func _create_shield_mesh(radius: float, color: Color) -> MeshInstance3D:
	var shield = MeshInstance3D.new()
	var disc = CylinderMesh.new()
	disc.height = 0.02
	disc.top_radius = radius
	disc.bottom_radius = radius
	disc.radial_segments = 12
	shield.mesh = disc
	
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.6
	shield.material_override = mat
	
	return shield


## Create mast with rigging
static func create_mast(design: ShipDesignParams, cd: ShipCurveData) -> Node3D:
	var mast_root = Node3D.new()
	mast_root.name = "MastAndRigging"
	
	var mast_height = design.length * 0.48  # 20% taller than 0.4
	var mast_radius = 0.05 + design.rib_count * 0.002
	
	var keel_y = cd.keel_center.y
	var gunwale_y = cd.gunwale_y_center
	# Slightly lower so rigging meets bordgang
	var rigging_drop = design.beam * 0.03
	var attach_y = gunwale_y - rigging_drop
	var deck_height_ratio = 0.60
	var deck_y = keel_y + (gunwale_y - keel_y) * deck_height_ratio
	
	var mast_top = Vector3(0, deck_y + mast_height, 0)
	var yard_height = deck_y + mast_height * 0.75
	
	var wood_mat = ShipMaterials.oar_wood()
	var rope_mat = ShipMaterials.rope()
	
	# Mast pole
	var pole = MeshInstance3D.new()
	var cylinder = CylinderMesh.new()
	cylinder.height = mast_height
	cylinder.top_radius = mast_radius * 0.6
	cylinder.bottom_radius = mast_radius
	pole.mesh = cylinder
	pole.position = Vector3(0, deck_y + mast_height * 0.5, 0)
	pole.material_override = wood_mat
	mast_root.add_child(pole)
	
	# Yard (horizontal beam)
	var yard_length = design.beam * 1.5
	var yard = MeshInstance3D.new()
	var yard_mesh = CylinderMesh.new()
	yard_mesh.height = yard_length
	yard_mesh.top_radius = mast_radius * 0.35
	yard_mesh.bottom_radius = mast_radius * 0.35
	yard.mesh = yard_mesh
	yard.position = Vector3(0, yard_height, 0)
	yard.rotation.x = deg_to_rad(90)
	yard.material_override = wood_mat
	mast_root.add_child(yard)
	
	# Forestay - to bow (attachment slightly down toward bordgang)
	var bow_gunwale = cd.get_gunwale_at_t(0.95)
	var bow_attachment = Vector3(cd.bow_top.x * 0.9, bow_gunwale.y - rigging_drop, 0)
	mast_root.add_child(_create_rope(mast_top, bow_attachment, rope_mat, 0.02))
	
	# Backstay - to stern
	var stern_gunwale = cd.get_gunwale_at_t(0.05)
	var stern_attachment = Vector3(cd.stern_top.x * 0.9, stern_gunwale.y - rigging_drop, 0)
	mast_root.add_child(_create_rope(mast_top, stern_attachment, rope_mat, 0.02))
	
	# Shrouds
	var shroud_count = 3
	for i in range(shroud_count):
		var t = float(i) / float(shroud_count - 1) if shroud_count > 1 else 0.5
		var x_offset = lerp(-design.length * 0.15, design.length * 0.15, t)
		
		var starboard_attach = Vector3(x_offset, attach_y, cd.half_beam_max)   # styrbord = +Z
		mast_root.add_child(_create_rope(mast_top, starboard_attach, rope_mat, 0.015))
		
		var port_attach = Vector3(x_offset, attach_y, -cd.half_beam_max)  # babord = -Z
		mast_root.add_child(_create_rope(mast_top, port_attach, rope_mat, 0.015))
	
	# Yard lifts
	var yard_end_starboard = Vector3(0, yard_height, yard_length * 0.5)   # styrbord = +Z
	var yard_end_port = Vector3(0, yard_height, -yard_length * 0.5)  # babord = -Z
	mast_root.add_child(_create_rope(mast_top, yard_end_starboard, rope_mat, 0.012))
	mast_root.add_child(_create_rope(mast_top, yard_end_port, rope_mat, 0.012))
	
	# Braces
	var brace_starboard = Vector3(cd.stern_top.x * 0.5, deck_y, cd.half_beam_max * 0.8)   # styrbord = +Z
	mast_root.add_child(_create_rope(yard_end_starboard, brace_starboard, rope_mat, 0.012))
	
	var brace_port = Vector3(cd.stern_top.x * 0.5, deck_y, -cd.half_beam_max * 0.8)  # babord = -Z
	mast_root.add_child(_create_rope(yard_end_port, brace_port, rope_mat, 0.012))
	
	return mast_root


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


## Create crew figures for scale reference
static func create_crew(design: ShipDesignParams, cd: ShipCurveData) -> Node3D:
	var crew = Node3D.new()
	crew.name = "Crew"
	
	var figure_height = 1.72
	var figure_width = 0.4
	var head_radius = 0.12
	
	var keel_y = cd.keel_center.y
	var gunwale_y = cd.gunwale_y_center
	var deck_height_ratio = 0.60
	var deck_y = keel_y + (gunwale_y - keel_y) * deck_height_ratio
	
	var dims = ShipDesignParams.calculate_dimensions(design.rib_count)
	var oar_pairs: int = dims["oar_pairs"]
	var deck_crew: int = dims["deck_crew"]
	
	var stern_x = cd.stern_top.x
	var bow_x = cd.bow_top.x
	var ship_length = bow_x - stern_x
	var rower_center_x = (stern_x + bow_x) * 0.5
	# Compress crew placement 10% more toward mast (span = 90% of previous 90%)
	var compress = 0.9 * 0.9  # 0.81
	var rower_span = ship_length * 0.8 * compress
	var rower_start_x = rower_center_x - rower_span * 0.5
	var rower_end_x = rower_center_x + rower_span * 0.5
	# Styrmann and jarl 10% toward mast from previous positions
	var styrmann_x = lerp(stern_x + ship_length * 0.09, rower_center_x, 0.1)
	var jarl_x = lerp(bow_x - ship_length * 0.09, rower_center_x, 0.1)
	# Raise stern/bow figures 15% up toward gunwale (stand more visible at ends)
	var raise_y = (gunwale_y - deck_y) * 0.15
	var deck_y_raised = deck_y + raise_y
	
	# Styrmann (captain) at stern
	var styrmann = _create_single_figure(figure_height, figure_width, head_radius, _pick_random_outfit_color())
	styrmann.name = "Styrmann"
	styrmann.position = Vector3(styrmann_x, deck_y_raised, 0)
	crew.add_child(styrmann)
	
	# Jarl (chieftain) at bow
	var jarl = _create_single_figure(figure_height * 1.05, figure_width * 1.1, head_radius * 1.1, _pick_random_outfit_color())
	jarl.name = "Jarl"
	jarl.position = Vector3(jarl_x, deck_y_raised, 0)
	crew.add_child(jarl)
	
	# Rowers (t range compressed 10% more toward mast: 0.19..0.81)
	for i in range(oar_pairs):
		var t = lerp(0.19, 0.81, float(i + 0.5) / float(oar_pairs))
		var spine_pt = cd.get_spine_point(t)
		var gunwale = cd.get_gunwale_at_t(t)
		var x = spine_pt.x
		var inboard_z = gunwale.z * 0.6
		var rower_y = deck_y_raised if (i == 0 or i == oar_pairs - 1) else deck_y  # End positions raised 15%
		
		var starboard_rower = _create_single_figure(figure_height, figure_width, head_radius, _pick_random_outfit_color())
		starboard_rower.name = "Rower_S_%d" % i
		starboard_rower.position = Vector3(x, rower_y, inboard_z)   # styrbord = +Z
		crew.add_child(starboard_rower)
		
		var port_rower = _create_single_figure(figure_height, figure_width, head_radius, _pick_random_outfit_color())
		port_rower.name = "Rower_P_%d" % i
		port_rower.position = Vector3(x, rower_y, -inboard_z)  # babord = -Z
		crew.add_child(port_rower)
	
	# Deck crew (center, uses compressed rower range)
	if deck_crew > 0:
		var crew_start_x = lerp(rower_center_x, rower_start_x, 0.6)
		var crew_end_x = lerp(rower_center_x, rower_end_x, 0.6)
		var rows = ceil(float(deck_crew) / 2.0)
		var per_row = 2
		
		var crew_idx = 0
		for row_i in range(int(rows)):
			var row_t = float(row_i + 0.5) / float(rows) if rows > 1 else 0.5
			var row_x = lerp(crew_start_x, crew_end_x, row_t)
			var at_end = (row_i == 0 or row_i == rows - 1)  # Furthest from mast
			var deck_fig_y = deck_y_raised if at_end else deck_y
			
			for col_i in range(per_row):
				if crew_idx >= deck_crew:
					break
				var z_offset = (col_i - 0.5) * 0.6
				
				var deck_fig = _create_single_figure(figure_height, figure_width, head_radius, _pick_random_outfit_color())
				deck_fig.name = "DeckCrew_%d" % crew_idx
				deck_fig.position = Vector3(row_x, deck_fig_y, z_offset)
				crew.add_child(deck_fig)
				crew_idx += 1
	
	return crew


static func _pick_random_outfit_color() -> Color:
	return ShipMaterials.TOP_STRAKE_COLORS[randi() % ShipMaterials.TOP_STRAKE_COLORS.size()]


static func _create_single_figure(height: float, width: float, head_radius: float, body_color: Color) -> Node3D:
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

	# Skin color (hudfarge) with slight random variation per figure
	var skin_r = clampf(SKIN_BASE.r + (randf() - 0.5) * 2.0 * SKIN_VARIATION, 0.0, 1.0)
	var skin_g = clampf(SKIN_BASE.g + (randf() - 0.5) * 2.0 * SKIN_VARIATION, 0.0, 1.0)
	var skin_b = clampf(SKIN_BASE.b + (randf() - 0.5) * 2.0 * SKIN_VARIATION, 0.0, 1.0)
	var head_mat = StandardMaterial3D.new()
	head_mat.albedo_color = Color(skin_r, skin_g, skin_b)
	head_mat.roughness = 0.7
	head.material_override = head_mat
	figure.add_child(head)

	return figure
