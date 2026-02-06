class_name ShipAccessoryGenerator
extends RefCounted
## Generates ship accessories: oars, shields, steering oar.
## Mast and rigging: see MastRiggingGenerator.
## Crew/figures: see scripts/people/ (FigureGenerator, ShipCrewPlacer).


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
