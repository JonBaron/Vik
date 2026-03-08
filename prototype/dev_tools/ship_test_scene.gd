extends Node3D
## Interactive ship test scene with UI controls
## Shows a single ship with adjustable rom (1 rom = 2 spant = 1 lasterom)
## Includes Bezier curves, wireframe, and final mesh views

@onready var camera: Camera3D = $Camera3D
@onready var ships_container: Node3D = $Ships

# Camera control
var camera_target: Vector3 = Vector3.ZERO
var camera_distance: float = 25.0
var camera_angle: float = 0.3
var camera_pitch: float = 0.4
var camera_speed: float = 15.0

# Current ship settings (rom: 1 rom = 2 spant = 1 lasterom)
var current_rom: int = 5
var show_shields: bool = false
var show_bezier: bool = true
var show_wireframe: bool = true
var show_oars: bool = true
var show_rigging: bool = true
var show_crew: bool = true
var show_sail: bool = true

# Ship nodes
var ship_final: Node3D = null
var ship_bezier: Node3D = null
var ship_wireframe: Node3D = null
var shadow_test_box: MeshInstance3D = null  # Box in front of ship to verify shadows/light
var hull_mesh_instance: MeshInstance3D = null  # Main ship hull for texture switching

# Wood texture. "ships" = built-in Wood7 only (works without setup). "wip_graphics/YogeTexturesVol182Wood" = Wood1-15 via junction (see DEV_SETUP).
const WOOD_BASE_FOLDER: String = "ships"
var current_wood_index: int = 7   # Default skrog Wood7
var current_keel_wood_index: int = 7
var current_deck_wood_index: int = 7
const WOOD_COUNT: int = 15  # Only Wood7 exists in ships/; use wip_graphics junction for 1-15

# Top strake (øverste bordgang) paint - use palette from ShipMaterials (same as ships in landscape)
var current_top_strake_color_index: int = 0  # 0..11
# Stem ornament (stavn-pynt) paint - same palette, bow and stern same color
var current_stem_ornament_color_index: int = 0  # 0..11
# Flag at mast top - same 12-color palette
var current_flag_color_index: int = 0  # 0..11

# UI elements
var ui_container: Control
var rib_label: Label
var info_label: Label
var shield_btn: Button
var bezier_btn: Button
var wireframe_btn: Button
var oars_btn: Button
var rigging_btn: Button
var crew_btn: Button
var sail_btn: Button
var wood_btn: Button
var keel_btn: Button
var deck_btn: Button
var top_strake_btn: Button
var stem_ornament_btn: Button
var flag_btn: Button

# Ship generator - uses the new modular ship system
const ShipGen = preload("res://game_rendering/ship/ship_generator.gd")
const ShipMats = preload("res://game_rendering/ship/ship_materials.gd")

# Standardized label font sizes (same across all labels)
const LABEL_FONT_SIZE_UI: int = 18
const LABEL_3D_SCALE: float = 0.2  # Uniform scale for all 3D labels (font_size = 160 * this)


func _ready() -> void:
	print("=== Ship Test Scene ===")
	_setup_environment()
	_setup_lighting()
	_create_ui()
	_create_ships()
	_update_camera()
	print("Controls: +/- to change ribs, WASD to move, scroll to zoom, right-click to orbit")


func _setup_environment() -> void:
	# Create environment with SSAO and better sky
	var env = Environment.new()
	
	# Sky background
	env.background_mode = Environment.BG_SKY
	var sky = Sky.new()
	var sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.4, 0.6, 0.9)  # Blue sky
	sky_mat.sky_horizon_color = Color(0.7, 0.8, 0.95)
	sky_mat.ground_bottom_color = Color(0.2, 0.25, 0.3)
	sky_mat.ground_horizon_color = Color(0.5, 0.55, 0.6)
	sky_mat.sun_angle_max = 30.0
	sky.sky_material = sky_mat
	env.sky = sky
	
	# Ambient: warm neutral so shadows (e.g. keel) don't get blue tint from sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.48, 0.45, 0.42)  # Warm gray, no blue
	env.ambient_light_energy = 0.45
	
	# SSAO (Screen Space Ambient Occlusion)
	env.ssao_enabled = true
	env.ssao_radius = 1.0
	env.ssao_intensity = 2.0
	env.ssao_power = 1.5
	env.ssao_light_affect = 0.3
	
	# Subtle glow for highlights
	env.glow_enabled = false
	
	# Tonemap for better color
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	
	# Apply to WorldEnvironment node
	var world_env = $WorldEnvironment
	world_env.environment = env


func _setup_lighting() -> void:
	# Improve the directional light
	var sun = $DirectionalLight3D
	sun.light_color = Color(1.0, 0.95, 0.85)  # Warm sunlight
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	sun.shadow_blur = 1.0  # Soft shadows
	sun.light_angular_distance = 1.0  # Soft sun edge
	
	# Position sun for nice lighting angle
	sun.rotation_degrees = Vector3(-35, 30, 0)
	
	# Add fill light (softer, from opposite side)
	var fill_light = DirectionalLight3D.new()
	fill_light.name = "FillLight"
	fill_light.light_color = Color(0.7, 0.8, 1.0)  # Cool sky fill
	fill_light.light_energy = 0.3
	fill_light.shadow_enabled = false
	fill_light.rotation_degrees = Vector3(-20, -120, 0)
	add_child(fill_light)


func _create_ui() -> void:
	# Create CanvasLayer for UI
	var canvas = CanvasLayer.new()
	canvas.name = "UI"
	add_child(canvas)
	
	# Main UI container
	ui_container = Control.new()
	ui_container.name = "UIContainer"
	ui_container.set_anchors_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(ui_container)
	
	# Top panel for rib controls
	var top_panel = HBoxContainer.new()
	top_panel.name = "TopPanel"
	top_panel.position = Vector2(20, 20)
	ui_container.add_child(top_panel)
	
	# Minus button
	var minus_btn = Button.new()
	minus_btn.name = "MinusBtn"
	minus_btn.text = " - "
	minus_btn.custom_minimum_size = Vector2(50, 50)
	minus_btn.focus_mode = Control.FOCUS_NONE  # Prevent SPACE activation
	minus_btn.pressed.connect(_on_minus_pressed)
	top_panel.add_child(minus_btn)
	
	# Rib count label
	rib_label = Label.new()
	rib_label.name = "RibLabel"
	rib_label.text = str(current_rom) + " rom"
	rib_label.custom_minimum_size = Vector2(120, 50)
	rib_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rib_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	rib_label.add_theme_font_size_override("font_size", LABEL_FONT_SIZE_UI)
	top_panel.add_child(rib_label)
	
	# Plus button
	var plus_btn = Button.new()
	plus_btn.name = "PlusBtn"
	plus_btn.text = " + "
	plus_btn.custom_minimum_size = Vector2(50, 50)
	plus_btn.focus_mode = Control.FOCUS_NONE
	plus_btn.pressed.connect(_on_plus_pressed)
	top_panel.add_child(plus_btn)
	
	# Spacer
	var spacer = Control.new()
	spacer.custom_minimum_size = Vector2(30, 0)
	top_panel.add_child(spacer)
	
	# Bezier toggle button
	bezier_btn = Button.new()
	bezier_btn.name = "BezierBtn"
	bezier_btn.text = "Bezier: PÅ"
	bezier_btn.custom_minimum_size = Vector2(100, 50)
	bezier_btn.focus_mode = Control.FOCUS_NONE
	bezier_btn.pressed.connect(_on_bezier_toggle)
	top_panel.add_child(bezier_btn)
	
	# Wireframe toggle button
	wireframe_btn = Button.new()
	wireframe_btn.name = "WireframeBtn"
	wireframe_btn.text = "Wireframe: PÅ"
	wireframe_btn.custom_minimum_size = Vector2(120, 50)
	wireframe_btn.focus_mode = Control.FOCUS_NONE
	wireframe_btn.pressed.connect(_on_wireframe_toggle)
	top_panel.add_child(wireframe_btn)
	
	# Spacer 2
	var spacer2 = Control.new()
	spacer2.custom_minimum_size = Vector2(20, 0)
	top_panel.add_child(spacer2)
	
	# Oars toggle button
	oars_btn = Button.new()
	oars_btn.name = "OarsBtn"
	oars_btn.text = "Årer: PÅ"
	oars_btn.custom_minimum_size = Vector2(90, 50)
	oars_btn.focus_mode = Control.FOCUS_NONE
	oars_btn.pressed.connect(_on_oars_toggle)
	top_panel.add_child(oars_btn)
	
	# Rigging toggle button
	rigging_btn = Button.new()
	rigging_btn.name = "RiggingBtn"
	rigging_btn.text = "Rigg: PÅ"
	rigging_btn.custom_minimum_size = Vector2(90, 50)
	rigging_btn.focus_mode = Control.FOCUS_NONE
	rigging_btn.pressed.connect(_on_rigging_toggle)
	top_panel.add_child(rigging_btn)
	
	# Crew toggle button
	crew_btn = Button.new()
	crew_btn.name = "CrewBtn"
	crew_btn.text = "Mannskap: PÅ"
	crew_btn.custom_minimum_size = Vector2(120, 50)
	crew_btn.focus_mode = Control.FOCUS_NONE
	crew_btn.pressed.connect(_on_crew_toggle)
	top_panel.add_child(crew_btn)
	
	# Sail toggle button (new color pattern each time sail is turned on)
	sail_btn = Button.new()
	sail_btn.name = "SailBtn"
	sail_btn.text = "Seil: PÅ"
	sail_btn.custom_minimum_size = Vector2(90, 50)
	sail_btn.focus_mode = Control.FOCUS_NONE
	sail_btn.pressed.connect(_on_sail_toggle)
	top_panel.add_child(sail_btn)
	
	# Shield toggle button (next to crew)
	shield_btn = Button.new()
	shield_btn.name = "ShieldBtn"
	shield_btn.text = "Skjold: AV"
	shield_btn.custom_minimum_size = Vector2(100, 50)
	shield_btn.focus_mode = Control.FOCUS_NONE
	shield_btn.pressed.connect(_on_shield_toggle)
	top_panel.add_child(shield_btn)
	
	# Wood texture cycle button (Vol187 Wood1..Wood15) - skrog
	wood_btn = Button.new()
	wood_btn.name = "WoodBtn"
	wood_btn.text = "Tre: Wood1"
	wood_btn.custom_minimum_size = Vector2(110, 50)
	wood_btn.focus_mode = Control.FOCUS_NONE
	wood_btn.pressed.connect(_on_wood_cycle)
	top_panel.add_child(wood_btn)
	
	# Kjøl texture cycle
	keel_btn = Button.new()
	keel_btn.name = "KeelBtn"
	keel_btn.text = "Kjøl: Wood1"
	keel_btn.custom_minimum_size = Vector2(110, 50)
	keel_btn.focus_mode = Control.FOCUS_NONE
	keel_btn.pressed.connect(_on_keel_cycle)
	top_panel.add_child(keel_btn)
	
	# Dekk texture cycle
	deck_btn = Button.new()
	deck_btn.name = "DeckBtn"
	deck_btn.text = "Dekk: Wood1"
	deck_btn.custom_minimum_size = Vector2(110, 50)
	deck_btn.focus_mode = Control.FOCUS_NONE
	deck_btn.pressed.connect(_on_deck_cycle)
	top_panel.add_child(deck_btn)
	
	# Top strake (øverste bordgang) paint color cycle
	top_strake_btn = Button.new()
	top_strake_btn.name = "TopStrakeBtn"
	top_strake_btn.text = "Bordgang: 1"
	top_strake_btn.custom_minimum_size = Vector2(110, 50)
	top_strake_btn.focus_mode = Control.FOCUS_NONE
	top_strake_btn.pressed.connect(_on_top_strake_color_cycle)
	top_panel.add_child(top_strake_btn)
	
	# Stem ornament (stavn-pynt, forut + akter samme farge) paint color cycle
	stem_ornament_btn = Button.new()
	stem_ornament_btn.name = "StemOrnamentBtn"
	stem_ornament_btn.text = "Stavn: 1"
	stem_ornament_btn.custom_minimum_size = Vector2(110, 50)
	stem_ornament_btn.focus_mode = Control.FOCUS_NONE
	stem_ornament_btn.pressed.connect(_on_stem_ornament_color_cycle)
	top_panel.add_child(stem_ornament_btn)
	
	# Flag (flagg i mastetopp) color cycle
	flag_btn = Button.new()
	flag_btn.name = "FlagBtn"
	flag_btn.text = "Flagg: 1"
	flag_btn.custom_minimum_size = Vector2(110, 50)
	flag_btn.focus_mode = Control.FOCUS_NONE
	flag_btn.pressed.connect(_on_flag_color_cycle)
	top_panel.add_child(flag_btn)
	
	# Info panel below
	var info_panel = PanelContainer.new()
	info_panel.name = "InfoPanel"
	info_panel.position = Vector2(20, 80)
	info_panel.custom_minimum_size = Vector2(250, 0)
	ui_container.add_child(info_panel)
	
	info_label = Label.new()
	info_label.name = "InfoLabel"
	info_label.text = ""
	info_label.add_theme_font_size_override("font_size", LABEL_FONT_SIZE_UI)
	info_panel.add_child(info_label)
	
	# Help text at bottom
	var help_label = Label.new()
	help_label.name = "HelpLabel"
	help_label.text = "WASD - Flytt | Scroll - Zoom | Høyreklikk+dra - Roter | SPACE - Screenshot | ESC - Tilbake"
	help_label.position = Vector2(20, 0)
	help_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	help_label.position.y = -40
	help_label.add_theme_font_size_override("font_size", LABEL_FONT_SIZE_UI)
	ui_container.add_child(help_label)

	# Close button top-right (back to start screen)
	var close_btn = Button.new()
	close_btn.name = "CloseBtn"
	close_btn.text = "Lukk"
	close_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	close_btn.offset_left = -90
	close_btn.offset_top = 10
	close_btn.offset_right = -10
	close_btn.offset_bottom = 50
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.pressed.connect(_go_to_start_screen)
	ui_container.add_child(close_btn)


func _go_to_start_screen() -> void:
	get_tree().change_scene_to_file("res://start_screen/start_screen.tscn")


func _on_minus_pressed() -> void:
	current_rom = max(1, current_rom - 1)
	_create_ships()


func _on_plus_pressed() -> void:
	current_rom = min(25, current_rom + 1)  # 1–25 rom (2–50 spant)
	_create_ships()


func _on_shield_toggle() -> void:
	show_shields = not show_shields
	shield_btn.text = "Skjold: " + ("PÅ" if show_shields else "AV")
	_update_shield_visibility()


func _apply_hull_wood_materials() -> void:
	if not hull_mesh_instance:
		return
	# Surface 0 = keel, 1 = hull (skrog), 2 = top strake (paint), 3 = deck, 4 = stem ornaments (stavn-pynt)
	# WOOD_BASE_FOLDER points at wip_graphics via junction (dev only; fallback color if missing at export)
	var hull_mat = ShipMaterials.hull_planks_variant(current_wood_index, WOOD_BASE_FOLDER)
	hull_mesh_instance.set_surface_override_material(0, ShipMaterials.keel_wood_variant(current_keel_wood_index, WOOD_BASE_FOLDER))
	hull_mesh_instance.set_surface_override_material(1, hull_mat)
	hull_mesh_instance.set_surface_override_material(2, ShipMaterials.top_strake_paint(ShipMaterials.TOP_STRAKE_COLORS[current_top_strake_color_index]))
	hull_mesh_instance.set_surface_override_material(3, ShipMaterials.hull_planks_variant_deck(current_deck_wood_index, WOOD_BASE_FOLDER))
	hull_mesh_instance.set_surface_override_material(4, ShipMaterials.top_strake_paint(ShipMaterials.TOP_STRAKE_COLORS[current_stem_ornament_color_index]))
	# Mast, yard, oars, steering oar use same texture as hull (skroget)
	var ship_root = hull_mesh_instance.get_parent().get_parent()
	_apply_hull_wood_to_accessories(ship_root, hull_mat)


func _apply_hull_wood_to_accessories(ship_root: Node, hull_mat: Material) -> void:
	# Mast and yard (same texture as hull)
	var mast_rigging = ship_root.find_child("MastAndRigging", true, false)
	if mast_rigging:
		for child in mast_rigging.get_children():
			if child is MeshInstance3D and child.name != "Rope" and child.name != "Sail":
				(child as MeshInstance3D).material_override = hull_mat
	# Oars (each oar has shaft and blade)
	var oars = ship_root.find_child("Oars", true, false)
	if oars:
		for oar in oars.get_children():
			for child in oar.get_children():
				if child is MeshInstance3D:
					(child as MeshInstance3D).material_override = hull_mat
	# Steering oar (shaft and blade)
	var steering_oar = ship_root.find_child("SteeringOar", true, false)
	if steering_oar:
		for child in steering_oar.get_children():
			if child is MeshInstance3D:
				(child as MeshInstance3D).material_override = hull_mat


func _on_wood_cycle() -> void:
	current_wood_index = (current_wood_index % WOOD_COUNT) + 1
	wood_btn.text = "Tre: Wood%d" % current_wood_index
	_apply_hull_wood_materials()


func _on_keel_cycle() -> void:
	current_keel_wood_index = (current_keel_wood_index % WOOD_COUNT) + 1
	keel_btn.text = "Kjøl: Wood%d" % current_keel_wood_index
	_apply_hull_wood_materials()


func _on_deck_cycle() -> void:
	current_deck_wood_index = (current_deck_wood_index % WOOD_COUNT) + 1
	deck_btn.text = "Dekk: Wood%d" % current_deck_wood_index
	_apply_hull_wood_materials()


func _on_top_strake_color_cycle() -> void:
	current_top_strake_color_index = (current_top_strake_color_index + 1) % ShipMaterials.TOP_STRAKE_COLORS.size()
	top_strake_btn.text = "Bordgang: %d" % (current_top_strake_color_index + 1)
	_apply_hull_wood_materials()


func _on_stem_ornament_color_cycle() -> void:
	current_stem_ornament_color_index = (current_stem_ornament_color_index + 1) % ShipMaterials.TOP_STRAKE_COLORS.size()
	stem_ornament_btn.text = "Stavn: %d" % (current_stem_ornament_color_index + 1)
	_apply_hull_wood_materials()


func _on_flag_color_cycle() -> void:
	var n := ShipMats.TOP_STRAKE_COLORS.size()
	current_flag_color_index = (current_flag_color_index + 1) % n
	flag_btn.text = "Flagg: %d" % (current_flag_color_index + 1)
	_apply_flag_color_to_ships()


func _on_bezier_toggle() -> void:
	show_bezier = not show_bezier
	bezier_btn.text = "Bezier: " + ("PÅ" if show_bezier else "AV")
	if ship_bezier:
		ship_bezier.visible = show_bezier


func _on_wireframe_toggle() -> void:
	show_wireframe = not show_wireframe
	wireframe_btn.text = "Wireframe: " + ("PÅ" if show_wireframe else "AV")
	if ship_wireframe:
		ship_wireframe.visible = show_wireframe


func _on_oars_toggle() -> void:
	show_oars = not show_oars
	oars_btn.text = "Årer: " + ("PÅ" if show_oars else "AV")
	_update_oars_visibility()


func _on_rigging_toggle() -> void:
	show_rigging = not show_rigging
	rigging_btn.text = "Rigg: " + ("PÅ" if show_rigging else "AV")
	_update_rigging_visibility()


func _on_crew_toggle() -> void:
	show_crew = not show_crew
	crew_btn.text = "Mannskap: " + ("PÅ" if show_crew else "AV")
	_update_crew_visibility()


func _on_sail_toggle() -> void:
	show_sail = not show_sail
	sail_btn.text = "Seil: " + ("PÅ" if show_sail else "AV")
	if show_sail:
		_apply_random_sail_colors()
	_update_sail_visibility()


func _update_sail_visibility() -> void:
	for ship in [ship_final, ship_wireframe]:
		if ship:
			var mast_rigging = ship.find_child("MastAndRigging", true, false)
			if mast_rigging:
				var sail_node = mast_rigging.find_child("Sail", true, false)
				if sail_node:
					sail_node.visible = show_sail


func _apply_flag_color_to_ships() -> void:
	var flag_color: Color = ShipMats.TOP_STRAKE_COLORS[current_flag_color_index % ShipMats.TOP_STRAKE_COLORS.size()]
	var flag_mat = ShipMaterials.sail_colored(flag_color)
	for ship in [ship_final, ship_wireframe]:
		if ship:
			var flag_node = ship.find_child("Flag", true, false)
			if flag_node is MeshInstance3D:
				(flag_node as MeshInstance3D).material_override = flag_mat


func _apply_random_sail_colors() -> void:
	var color1 := ShipMaterials.get_random_top_strake_color()
	var color2: Color = color1 if randf() < 0.5 else ShipMaterials.get_random_top_strake_color()
	for ship in [ship_final, ship_wireframe]:
		if ship:
			var mast_rigging = ship.find_child("MastAndRigging", true, false)
			if mast_rigging:
				var sail_node = mast_rigging.find_child("Sail", true, false)
				if sail_node is MeshInstance3D:
					var mat1 := ShipMaterials.sail_colored(color1)
					var mat2 := ShipMaterials.sail_colored(color2)
					(sail_node as MeshInstance3D).set_surface_override_material(0, mat1)
					(sail_node as MeshInstance3D).set_surface_override_material(1, mat2)
					(sail_node as MeshInstance3D).set_surface_override_material(2, mat1)
					(sail_node as MeshInstance3D).set_surface_override_material(3, mat2)


func _update_shield_visibility() -> void:
	for ship in [ship_final, ship_wireframe]:
		if ship:
			var shields_node = ship.find_child("Shields", true, false)
			if shields_node:
				shields_node.visible = show_shields


func _update_oars_visibility() -> void:
	for ship in [ship_final, ship_wireframe]:
		if ship:
			var oars_node = ship.find_child("Oars", true, false)
			if oars_node:
				oars_node.visible = show_oars


func _update_rigging_visibility() -> void:
	for ship in [ship_final, ship_wireframe]:
		if ship:
			var rigging_node = ship.find_child("MastAndRigging", true, false)
			if rigging_node:
				rigging_node.visible = show_rigging


func _update_crew_visibility() -> void:
	for ship in [ship_final, ship_wireframe]:
		if ship:
			var crew_node = ship.find_child("Crew", true, false)
			if crew_node:
				crew_node.visible = show_crew


func _create_ships() -> void:
	# Remove existing ships
	if ship_final:
		ship_final.queue_free()
		ship_final = null
	if ship_bezier:
		ship_bezier.queue_free()
		ship_bezier = null
	if ship_wireframe:
		ship_wireframe.queue_free()
		ship_wireframe = null
	if shadow_test_box:
		shadow_test_box.queue_free()
		shadow_test_box = null
	
	# Calculate dimensions (1 rom = 2 spant)
	var rib_count = current_rom * 2
	var dims = ShipDesignParams.calculate_dimensions(rib_count)
	var length = dims.length
	var beam = dims.beam
	var oar_pairs = dims.oar_pairs
	var total_crew = dims.total_crew
	var lasterom = dims.lasterom
	
	# Determine ship type name (same as world/generator)
	var ship_name = ShipGen.get_ship_type_name(length)
	
	# All ships have mast and rigging
	var mast_height_m = length * 0.48
	
	# Create design parameters and curve data to get curve parameters
	var design = ShipDesignParams.new({
		"length": length,
		"beam": beam,
		"rom": current_rom
	})
	var cd = ShipCurveData.calculate(design)
	
	# Get basic curve parameters (used by _add_ship_labels / _add_bezier_parameter_labels)
	var _keel_ratio = design.keel_ratio
	var _keel_depth_ratio = design.keel_depth_ratio
	var _keel_depth = cd.keel_depth
	var _stem_height = cd.stem_height_stern  # or bow, they are the same
	var _flat_extend = cd.flat_keel_ratio * 0.65  # from ship_curve_data.gd line 112
	
	# Calculate Bezier control point vectors (direction and strength)
	var stern_ctrl1_dir = cd.stern_ctrl1 - cd.stern_top  # Direction from stern_top to ctrl1
	var _stern_ctrl1_strength = stern_ctrl1_dir.length()  # Strength (distance)
	
	var stern_ctrl2_dir = cd.stern_ctrl2 - cd.keel_center  # Direction from keel_center to ctrl2
	var _stern_ctrl2_strength = stern_ctrl2_dir.length()  # Strength (distance)
	
	var bow_ctrl1_dir = cd.bow_ctrl1 - cd.keel_center  # Direction from keel_center to ctrl1
	var _bow_ctrl1_strength = bow_ctrl1_dir.length()  # Strength (distance)
	
	var bow_ctrl2_dir = cd.bow_ctrl2 - cd.bow_top  # Direction from bow_top to ctrl2
	var _bow_ctrl2_strength = bow_ctrl2_dir.length()  # Strength (distance)
	
	# Update UI
	rib_label.text = str(current_rom) + " rom"
	info_label.text = """Skipstype: %s
Lengde: %.1f m
Bredde: %.1f m
Rom: %d (lasterom: %d)
Årepar: %d
Mannskap: %d
Mast: %s""" % [
		ship_name,
		length,
		beam,
		current_rom,
		lasterom,
		oar_pairs,
		total_crew,
		"%.1f m" % mast_height_m
	]
	
	var spacing_z = length * 0.8  # Space between views
	
	# === VIEW 1: Final Mesh (center) ===
	var flag_color: Color = ShipMats.TOP_STRAKE_COLORS[current_flag_color_index % ShipMats.TOP_STRAKE_COLORS.size()]
	ship_final = ShipGen.create_ship(length, beam, rib_count, false, false, true, true, 0, flag_color)
	ship_final.name = ship_name + "_Final"
	ship_final.position = Vector3(0, 0, 0)
	ships_container.add_child(ship_final)
	
	var hull = ship_final.get_node_or_null("Hull/UnifiedHull") as MeshInstance3D
	if hull:
		hull_mesh_instance = hull
		_apply_hull_wood_materials()
	else:
		hull_mesh_instance = null
	wood_btn.text = "Tre: Wood%d" % current_wood_index
	keel_btn.text = "Kjøl: Wood%d" % current_keel_wood_index
	deck_btn.text = "Dekk: Wood%d" % current_deck_wood_index
	top_strake_btn.text = "Bordgang: %d" % (current_top_strake_color_index + 1)
	stem_ornament_btn.text = "Stavn: %d" % (current_stem_ornament_color_index + 1)
	flag_btn.text = "Flagg: %d" % (current_flag_color_index + 1)
	
	# Add terminology labels to the final ship (with curve parameters)
	_add_ship_labels(ship_final, dims, design, cd)
	# Reference label: ship type + view + location
	_add_view_reference_label(ship_final, ship_name, "FINAL (mesh)", "Sentrum", length)
	
	# Update visibility for all toggleable elements
	_update_shield_visibility()
	_update_oars_visibility()
	_update_rigging_visibility()
	_update_crew_visibility()
	_update_sail_visibility()
	if show_sail:
		_apply_random_sail_colors()
	
	# === Shadow/light test box (in front of ship, same coordinate system) ===
	shadow_test_box = _create_shadow_test_box(length)
	shadow_test_box.position = Vector3(length * 0.5 + 3.0, 0.0, 0.0)  # In front of bow
	ships_container.add_child(shadow_test_box)
	
	# === VIEW 2: Bezier Curves (front) ===
	ship_bezier = ShipGen.create_ship(length, beam, rib_count, false, true)  # curves_only=true
	ship_bezier.name = ship_name + "_Bezier"
	ship_bezier.position = Vector3(0, 0, -spacing_z)
	ship_bezier.visible = show_bezier
	ships_container.add_child(ship_bezier)
	
	# Add labels for bezier view: view title + reference
	_add_view_reference_label(ship_bezier, ship_name, "BEZIER KURVER", "Foran", length)
	# Add curve parameter labels to bezier view
	_add_bezier_parameter_labels(ship_bezier, design, cd)
	
	# === VIEW 3: Wireframe Mesh (back) ===
	ship_wireframe = ShipGen.create_ship(length, beam, rib_count, false, false, true, true, 0, flag_color)
	ship_wireframe.name = ship_name + "_Wireframe"
	ship_wireframe.position = Vector3(0, 0, spacing_z)
	ship_wireframe.visible = show_wireframe
	_apply_wireframe_material(ship_wireframe)
	ships_container.add_child(ship_wireframe)
	
	# Add labels for wireframe view: view title + reference
	_add_view_reference_label(ship_wireframe, ship_name, "WIREFRAME", "Bak", length)
	
	# Update camera target to center ship
	camera_target = Vector3(0, dims.beam * 0.5, 0)
	
	var mast_str = "mast %.1f m" % mast_height_m
	print("Created: %s | Skipstype: %s | %d rom (%d lasterom) | %.1f m x %.1f m | %d årepar | %d mann | %s" % [
		ship_final.name, ship_name, current_rom, lasterom, length, beam, oar_pairs, total_crew, mast_str
	])


func _create_shadow_test_box(_ship_length: float) -> MeshInstance3D:
	var box = MeshInstance3D.new()
	box.name = "ShadowTestBox"
	var mesh = BoxMesh.new()
	mesh.size = Vector3(2.0, 2.0, 2.0)  # 2m cube
	box.mesh = mesh
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.75, 0.7, 0.65)  # Light grey so shadows are visible
	mat.roughness = 0.8
	mat.metallic = 0.0
	box.material_override = mat
	return box


func _add_view_reference_label(ship: Node3D, ship_type_name: String, view_title: String, location_name: String, length: float) -> void:
	var ref_text = "%s\n%s\n%s" % [ship_type_name, view_title, location_name]
	var ref_label = _create_3d_label(ref_text)
	ref_label.position = Vector3(0, length * 0.28, 0)
	ship.add_child(ref_label)


func _add_ship_labels(ship: Node3D, dims: Dictionary, design: ShipDesignParams, cd: ShipCurveData) -> void:
	# Get curve parameters
	var keel_ratio = design.keel_ratio
	var keel_depth = cd.keel_depth
	var stem_height = cd.stem_height_stern
	var flat_extend = cd.flat_keel_ratio * 0.65
	
	# Baug (Bow) label with curve parameters
	var bow_label_text = "BAUG\nratio:%.2f" % keel_ratio
	var bow_label = _create_3d_label(bow_label_text)
	var bow_gunwale = cd.get_gunwale_at_t(0.9)
	bow_label.position = Vector3(cd.bow_top.x * 0.7, bow_gunwale.y + 2.0, 0)
	ship.add_child(bow_label)
	
	# Akter (Stern) label with curve parameters
	var stern_label_text = "AKTER\nratio:%.2f" % keel_ratio
	var stern_label = _create_3d_label(stern_label_text)
	var stern_gunwale = cd.get_gunwale_at_t(0.1)
	stern_label.position = Vector3(cd.stern_top.x * 0.7, stern_gunwale.y + 2.0, 0)
	ship.add_child(stern_label)
	
	# Styrbord (Starboard) label with keel depth
	var starboard_label_text = "STYRBORD\nkjøldybde:%.2fm" % keel_depth
	var starboard_label = _create_3d_label(starboard_label_text)
	starboard_label.position = Vector3(0, cd.gunwale_y_center + 1.0, cd.half_beam_max + 2.0)  # styrbord = +Z
	ship.add_child(starboard_label)
	
	# Babord (Port) label with keel depth
	var port_label_text = "BABORD\nkjøldybde:%.2fm" % keel_depth
	var port_label = _create_3d_label(port_label_text)
	port_label.position = Vector3(0, cd.gunwale_y_center + 1.0, -cd.half_beam_max - 2.0)  # babord = -Z
	ship.add_child(port_label)
	
	# Kjøl (Keel) reference – midtskips under
	var keel_label = _create_3d_label("KJØL")
	keel_label.position = cd.keel_center + Vector3(0, -1.2, 0)
	ship.add_child(keel_label)
	
	# Dekk (Deck) reference – midtskips, 0.5 m below gunwale (same as HullMeshGenerator)
	var deck_y = cd.gunwale_y_center - 0.5
	var deck_label = _create_3d_label("DEKK")
	deck_label.position = Vector3(0, deck_y, dims.beam * 0.5)
	ship.add_child(deck_label)
	
	# Mast label with stem height
	var mast_height = dims.length * 0.48  # 20% taller
	var yard_height = deck_y + mast_height * 0.75
	var yard_forward_offset = dims.beam * 0.12  # yard and sail close to mast, slightly forward
	var mast_label_text = "MAST\nstavn:%.2fm" % stem_height
	var mast_label = _create_3d_label(mast_label_text)
	mast_label.position = Vector3(1.0, deck_y + mast_height * 0.5, 0)
	ship.add_child(mast_label)
	
	# Rå (Yard) label with flat extend – yard is forward of mast
	var ra_label_text = "RÅ\nflat:%.2f" % flat_extend
	var ra_label = _create_3d_label(ra_label_text)
	ra_label.position = Vector3(yard_forward_offset, yard_height + 1.5, dims.beam * 0.8)
	ship.add_child(ra_label)
	
	# Seil (Sail) – at sail center (same X as yard, forward of mast)
	var sail_height = mast_height * 0.55
	var sail_label = _create_3d_label("SEIL")
	sail_label.position = Vector3(yard_forward_offset, yard_height - sail_height * 0.5, dims.beam * 0.4)
	ship.add_child(sail_label)
	
	# Rigg reference – near shrouds
	var rigg_label = _create_3d_label("RIGG")
	rigg_label.position = Vector3(0, deck_y + mast_height * 0.5, cd.half_beam_max + 1.0)
	ship.add_child(rigg_label)


func _add_bezier_parameter_labels(ship: Node3D, design: ShipDesignParams, cd: ShipCurveData) -> void:
	# Calculate Bezier control point vectors (direction and strength)
	var stern_ctrl1_dir = cd.stern_ctrl1 - cd.stern_top
	var stern_ctrl1_strength = stern_ctrl1_dir.length()
	
	var stern_ctrl2_dir = cd.stern_ctrl2 - cd.keel_center
	var stern_ctrl2_strength = stern_ctrl2_dir.length()
	
	var bow_ctrl1_dir = cd.bow_ctrl1 - cd.keel_center
	var bow_ctrl1_strength = bow_ctrl1_dir.length()
	
	var bow_ctrl2_dir = cd.bow_ctrl2 - cd.bow_top
	var bow_ctrl2_strength = bow_ctrl2_dir.length()
	
	# Get basic parameters
	var keel_ratio = design.keel_ratio
	var keel_depth = cd.keel_depth
	var stem_height = cd.stem_height_stern
	var flat_extend = cd.flat_keel_ratio * 0.65
	
	# Label at stern_top with stern_ctrl1 info
	var stern_ctrl1_label_text = "Stern ctrl1\ndir(%.2f,%.2f)\nstyrke:%.2fm" % [stern_ctrl1_dir.x, stern_ctrl1_dir.y, stern_ctrl1_strength]
	var stern_ctrl1_label = _create_3d_label(stern_ctrl1_label_text)
	stern_ctrl1_label.position = cd.stern_top + Vector3(0, 1.0, 0)
	ship.add_child(stern_ctrl1_label)
	
	# Label at keel_center with stern_ctrl2 and bow_ctrl1 info
	var keel_label_text = "Keel\nratio:%.2f\ndybde:%.2fm" % [keel_ratio, keel_depth]
	var keel_label = _create_3d_label(keel_label_text)
	keel_label.position = cd.keel_center + Vector3(0, -1.0, 0)
	ship.add_child(keel_label)
	
	var stern_ctrl2_label_text = "Stern ctrl2\ndir(%.2f,%.2f)\nstyrke:%.2fm" % [stern_ctrl2_dir.x, stern_ctrl2_dir.y, stern_ctrl2_strength]
	var stern_ctrl2_label = _create_3d_label(stern_ctrl2_label_text)
	stern_ctrl2_label.position = cd.stern_ctrl2 + Vector3(-1.0, 0, 0)
	ship.add_child(stern_ctrl2_label)
	
	var bow_ctrl1_label_text = "Bow ctrl1\ndir(%.2f,%.2f)\nstyrke:%.2fm" % [bow_ctrl1_dir.x, bow_ctrl1_dir.y, bow_ctrl1_strength]
	var bow_ctrl1_label = _create_3d_label(bow_ctrl1_label_text)
	bow_ctrl1_label.position = cd.bow_ctrl1 + Vector3(1.0, 0, 0)
	ship.add_child(bow_ctrl1_label)
	
	# Label at bow_top with bow_ctrl2 info
	var bow_ctrl2_label_text = "Bow ctrl2\ndir(%.2f,%.2f)\nstyrke:%.2fm" % [bow_ctrl2_dir.x, bow_ctrl2_dir.y, bow_ctrl2_strength]
	var bow_ctrl2_label = _create_3d_label(bow_ctrl2_label_text)
	bow_ctrl2_label.position = cd.bow_top + Vector3(0, 1.0, 0)
	ship.add_child(bow_ctrl2_label)
	
	# Label showing stem height and flat extend
	var params_label_text = "Stavn:%.2fm\nFlat:%.2f" % [stem_height, flat_extend]
	var params_label = _create_3d_label(params_label_text)
	params_label.position = Vector3(0, cd.gunwale_y_center + 2.0, 0)
	ship.add_child(params_label)


func _create_3d_label(text: String, _label_scale: float = 1.0) -> Label3D:
	var label = Label3D.new()
	label.text = text
	label.font_size = int(160 * LABEL_3D_SCALE)
	label.outline_size = int(16 * LABEL_3D_SCALE)
	label.modulate = Color(1, 1, 0.8)  # Slightly yellow/cream
	label.outline_modulate = Color(0.1, 0.1, 0.1)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


func _apply_wireframe_material(node: Node3D) -> void:
	_apply_colored_wireframe_recursive(node)


func _apply_colored_wireframe_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		var mesh_instance = node as MeshInstance3D
		var color = _get_wireframe_color_for_node(node)
		mesh_instance.material_override = _create_wireframe_material(color)
	
	for child in node.get_children():
		_apply_colored_wireframe_recursive(child)


func _get_wireframe_color_for_node(node: Node) -> Color:
	var node_name = node.name.to_lower()
	var parent_name = node.get_parent().name.to_lower() if node.get_parent() else ""
	
	if "hullmesh" in node_name:
		return Color(0.2, 0.9, 0.3)  # Green
	if "keel" in node_name or "spine" in node_name:
		return Color(1.0, 0.2, 0.2)  # Red
	if "oar" in node_name or "oar" in parent_name:
		return Color(0.2, 0.9, 0.9)  # Cyan
	if "shield" in node_name or "shield" in parent_name:
		return Color(0.9, 0.2, 0.9)  # Magenta
	if "mast" in node_name or "rope" in node_name:
		return Color(0.8, 0.6, 0.3)  # Tan/brown
	if "crew" in parent_name or "viking" in node_name:
		return Color(0.6, 0.8, 1.0)  # Light blue
	
	return Color(0.7, 0.7, 0.7)  # Default gray


func _create_wireframe_material(color: Color) -> Material:
	var shader = load("res://game_rendering/shaders/wireframe.gdshader")
	if shader:
		var mat = ShaderMaterial.new()
		mat.shader = shader
		mat.set_shader_parameter("wire_color", color)
		return mat
	else:
		var mat = StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = color
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		return mat


func _update_camera() -> void:
	var offset = Vector3(
		sin(camera_angle) * camera_distance,
		camera_distance * camera_pitch,
		cos(camera_angle) * camera_distance
	)
	
	camera.global_position = camera_target + offset
	camera.look_at(camera_target + Vector3(0, 1.0, 0))


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_MINUS, KEY_KP_SUBTRACT:
				_on_minus_pressed()
			KEY_EQUAL, KEY_KP_ADD:
				_on_plus_pressed()
			KEY_S when event.ctrl_pressed:
				_on_shield_toggle()
			KEY_B when event.ctrl_pressed:
				_on_bezier_toggle()
			KEY_W when event.ctrl_pressed:
				_on_wireframe_toggle()
			KEY_ESCAPE, KEY_F5:
				_go_to_start_screen()
	
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera_distance = max(5.0, camera_distance - 2.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera_distance = min(100.0, camera_distance + 2.0)
	
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
		camera_angle += event.relative.x * 0.01
		camera_pitch = clamp(camera_pitch + event.relative.y * 0.005, 0.1, 2.0)


func _process(delta: float) -> void:
	var move_dir = Vector3.ZERO
	
	if Input.is_key_pressed(KEY_W) and not Input.is_key_pressed(KEY_CTRL):
		move_dir.z -= 1
	if Input.is_key_pressed(KEY_S) and not Input.is_key_pressed(KEY_CTRL):
		move_dir.z += 1
	if Input.is_key_pressed(KEY_A):
		move_dir.x -= 1
	if Input.is_key_pressed(KEY_D):
		move_dir.x += 1
	if Input.is_key_pressed(KEY_Q):
		move_dir.y -= 1
	if Input.is_key_pressed(KEY_E):
		move_dir.y += 1
	
	if move_dir != Vector3.ZERO:
		var forward = Vector3(sin(camera_angle), 0, cos(camera_angle))
		var right = Vector3(cos(camera_angle), 0, -sin(camera_angle))
		
		camera_target += forward * move_dir.z * camera_speed * delta
		camera_target += right * move_dir.x * camera_speed * delta
		camera_target.y += move_dir.y * camera_speed * delta
	
	_update_camera()
