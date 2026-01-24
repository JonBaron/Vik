extends Control
## Ship Builder UI - Prosedural skipsbygger

signal ship_built(ship_data: Dictionary)

# UI References - absolute positioning layout
@onready var main_panel: Control = $CenterContainer/MainPanel
@onready var rib_count_label: Label = $CenterContainer/MainPanel/RibSelector/RibCount
@onready var decrease_btn: Button = $CenterContainer/MainPanel/RibSelector/DecreaseBtn
@onready var increase_btn: Button = $CenterContainer/MainPanel/RibSelector/IncreaseBtn
@onready var ship_name_label: Label = $CenterContainer/MainPanel/ShipInfo/ShipName
@onready var ship_stats_label: Label = $CenterContainer/MainPanel/ShipInfo/ShipStats
# Temporarily removed to debug blue rectangle
#@onready var resource_list: VBoxContainer = $CenterContainer/MainPanel/ResourceList
var resource_list: VBoxContainer = null
@onready var build_btn: Button = $CenterContainer/MainPanel/BuildButton
# Temporarily removed to debug blue rectangle
#@onready var ship_preview: SubViewport = $CenterContainer/MainPanel/PreviewContainer/SubViewportContainer/SubViewport
#@onready var ship_mesh_container: Node3D = $CenterContainer/MainPanel/PreviewContainer/SubViewportContainer/SubViewport/ShipPreview
var ship_preview: SubViewport = null
var ship_mesh_container: Node3D = null
@onready var close_btn: Button = $CenterContainer/MainPanel/CloseButton

# Ship parameters
var current_ribs: int = 5
const MIN_RIBS: int = 2  # Minste skip: pram med 2 spant = 4 mannskap
const MAX_RIBS: int = 30  # Største skip: langskip med 30 spant = 60 krigere

# Rotation
var ship_rotation: float = 0.0
var is_dragging: bool = false
var drag_start_x: float = 0.0

# Ship builder data (loaded from JSON)
var builder_data: Dictionary = {}

# Ship categories loaded from JSON
var ship_categories: Array = []


func _ready() -> void:
	_load_background()
	_load_builder_data()
	_connect_signals()
	_update_display()
	_generate_ship_mesh()


func _load_background() -> void:
	# Load background image dynamically using runtime image loading
	var bg_node = $CenterContainer/MainPanel/Background as TextureRect
	if bg_node:
		var texture = _load_image_texture("res://assets/ui/shipbuilder_bg.jpg")
		if texture:
			bg_node.texture = texture
		else:
			# Fallback to solid color if image not found
			print("ShipBuilder: Background image not found, using fallback")
			var color_rect = ColorRect.new()
			color_rect.color = Color(0.1, 0.12, 0.15, 1.0)
			color_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
			bg_node.add_child(color_rect)


func _load_image_texture(path: String) -> ImageTexture:
	# Convert res:// path to absolute path for runtime loading
	var abs_path = ProjectSettings.globalize_path(path)
	var image = Image.new()
	var err = image.load(abs_path)
	if err != OK:
		push_warning("Could not load image: %s (error %d)" % [abs_path, err])
		return null
	var tex = ImageTexture.create_from_image(image)
	return tex


func _process(delta: float) -> void:
	# Auto-rotate slowly when not dragging
	if not is_dragging and ship_mesh_container:
		ship_rotation += delta * 0.3
		ship_mesh_container.rotation.y = ship_rotation


func _gui_input(event: InputEvent) -> void:
	# Handle mouse drag for rotation
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			is_dragging = event.pressed
			if event.pressed:
				drag_start_x = event.position.x
	
	if event is InputEventMouseMotion and is_dragging:
		var delta_x = event.position.x - drag_start_x
		ship_rotation += delta_x * 0.01
		drag_start_x = event.position.x
		if ship_mesh_container:
			ship_mesh_container.rotation.y = ship_rotation


func _load_builder_data() -> void:
	# Load ship builder data from GameData
	var path = "res://../GameData/ship_builder.json"
	var file = FileAccess.open(path, FileAccess.READ)
	if file:
		var json = JSON.new()
		var error = json.parse(file.get_as_text())
		if error == OK:
			builder_data = json.data
			# Load categories from JSON
			if builder_data.has("ship_categories") and builder_data.ship_categories.has("categories"):
				ship_categories = []
				for cat in builder_data.ship_categories.categories:
					ship_categories.append({
						"id": cat.id,
						"name": cat.name,
						"name_norse": cat.get("name_norse", cat.name),
						"description": cat.get("description", ""),
						"era": cat.get("era", ""),
						"seaworthiness": cat.get("seaworthiness", 5),
						"prestige": cat.get("prestige", 1),
						"typical_use": cat.get("typical_use", []),
						"historical_note": cat.get("historical_note", ""),
						"min": cat.rib_range[0],
						"max": cat.rib_range[1]
					})
				print("ShipBuilder: Loaded %d ship categories" % ship_categories.size())
		file.close()
	else:
		print("ShipBuilder: Could not load ship_builder.json, using defaults")
		# Fallback defaults
		ship_categories = [
			{"id": "pram", "name": "Pram", "name_norse": "Prámr", "min": 2, "max": 5},
			{"id": "snekkje", "name": "Snekkje", "name_norse": "Snekkja", "min": 20, "max": 25},
			{"id": "dreki", "name": "Dreki", "name_norse": "Dreki", "min": 26, "max": 30},
		]


func _connect_signals() -> void:
	if decrease_btn:
		decrease_btn.pressed.connect(_on_decrease_pressed)
	if increase_btn:
		increase_btn.pressed.connect(_on_increase_pressed)
	if build_btn:
		build_btn.pressed.connect(_on_build_pressed)


func _on_decrease_pressed() -> void:
	if current_ribs > MIN_RIBS:
		current_ribs -= 1
		_update_display()
		_generate_ship_mesh()


func _on_increase_pressed() -> void:
	if current_ribs < MAX_RIBS:
		current_ribs += 1
		_update_display()
		_generate_ship_mesh()


func _update_display() -> void:
	# Update rib count
	if rib_count_label:
		rib_count_label.text = str(current_ribs)
	
	# Update ship name based on category - show Norse name
	var category = _get_ship_category()
	if ship_name_label:
		var norse_name = category.get("name_norse", category.name)
		ship_name_label.text = "%s (%s)" % [category.name, norse_name]
	
	# Calculate and display stats
	var stats = _calculate_ship_stats()
	if ship_stats_label:
		var era = category.get("era", "")
		var seaworthiness = category.get("seaworthiness", 5)
		var sea_text = _get_seaworthiness_text(seaworthiness)
		
		ship_stats_label.text = "Lengde: %.1fm | Bredde: %.1fm | Mannskap: %d\n%s | %s" % [
			stats.length, stats.beam, stats.crew, sea_text, era
		]
	
	# Update resource requirements - temporarily disabled to debug blue rectangle
	#_update_resource_display()
	
	# Update button states
	if decrease_btn:
		decrease_btn.disabled = current_ribs <= MIN_RIBS
	if increase_btn:
		increase_btn.disabled = current_ribs >= MAX_RIBS


func _get_seaworthiness_text(level: int) -> String:
	match level:
		1: return "Innsjø"
		2: return "Fjord"
		3: return "Kyst"
		4: return "Kyst+"
		5: return "Åpent hav"
		6: return "Åpent hav+"
		7: return "Havgående"
		8: return "Atlanteren"
		9: return "Verdenshav"
		_: return "Ukjent"


func _get_ship_category() -> Dictionary:
	for cat in ship_categories:
		if current_ribs >= cat.min and current_ribs <= cat.max:
			return cat
	return {"id": "unknown", "name": "Skip", "min": 0, "max": 100}


func _calculate_ship_stats() -> Dictionary:
	# Scaling formulas from data model
	var length = 2.0 + (current_ribs * 1.2)
	var beam = min(0.8 + (current_ribs * 0.15), 5.5)
	var depth = min(0.3 + (current_ribs * 0.08), 2.0)
	var crew = current_ribs * 2  # 1 spant = 2 mannskap
	var cargo = 50 + (current_ribs * 80)
	
	return {
		"length": length,
		"beam": beam,
		"depth": depth,
		"crew": crew,
		"cargo": cargo
	}


func _calculate_resources() -> Dictionary:
	# Per rib costs
	var soft_planks = 6 + (current_ribs * 4)  # Base + per rib
	var hard_roots = current_ribs  # 1 per rib
	var iron_nails = current_ribs * 25
	var tar = 1 + int(current_ribs * 0.5)
	var rope = 2
	var oars = max(0, current_ribs - 2)
	
	return {
		"soft_wood_planks": soft_planks,
		"hard_wood_roots": hard_roots,
		"iron_nails": iron_nails,
		"tar": tar,
		"rope": rope,
		"oars": oars
	}


func _update_resource_display() -> void:
	if not resource_list:
		return
	
	# Clear existing
	for child in resource_list.get_children():
		child.queue_free()
	
	var resources = _calculate_resources()
	var can_build = true
	
	for resource_id in resources:
		var required = resources[resource_id]
		var have = GameState.get_resource(resource_id)
		var has_enough = have >= required
		
		if not has_enough:
			can_build = false
		
		var label = Label.new()
		var check = "✓" if has_enough else "✗"
		label.text = "%s: %d %s (har %d)" % [resource_id, required, check, have]
		label.add_theme_color_override("font_color", Color.GREEN if has_enough else Color.RED)
		resource_list.add_child(label)
	
	if build_btn:
		build_btn.disabled = not can_build


func _on_build_pressed() -> void:
	var resources = _calculate_resources()
	
	# Check and spend resources
	for resource_id in resources:
		if not GameState.remove_resource(resource_id, resources[resource_id]):
			push_error("Failed to spend resources for ship")
			return
	
	# Create ship data
	var stats = _calculate_ship_stats()
	var category = _get_ship_category()
	
	var ship_data = {
		"ribs": current_ribs,
		"category": category.id,
		"name": category.name,
		"length": stats.length,
		"beam": stats.beam,
		"crew": stats.crew,
		"cargo": stats.cargo,
		"durability": 100,
		"built_tick": GameState.tick_count
	}
	
	ship_built.emit(ship_data)
	print("Ship built: %s with %d ribs" % [category.name, current_ribs])


func _generate_ship_mesh() -> void:
	if not ship_mesh_container:
		return
	
	# Clear existing mesh
	for child in ship_mesh_container.get_children():
		if child is MeshInstance3D:
			child.queue_free()
	
	# Wait a frame for cleanup
	await get_tree().process_frame
	
	# Generate new hull mesh
	var hull_mesh = _create_hull_mesh()
	ship_mesh_container.add_child(hull_mesh)
	
	# Generate ribs
	var ribs_mesh = _create_ribs_mesh()
	ship_mesh_container.add_child(ribs_mesh)


func _create_hull_mesh() -> MeshInstance3D:
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "HullMesh"
	
	var stats = _calculate_ship_stats()
	var length = stats.length * 0.1  # Scale down for preview
	var beam = stats.beam * 0.1
	var depth = stats.depth * 0.1
	
	# Create hull using SurfaceTool
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	# Hull is a curved rectangular shape
	# We'll create it as a series of cross-sections along the length
	var segments = current_ribs + 2
	var hull_color = Color(0.55, 0.35, 0.2)  # Wood brown
	
	for i in range(segments):
		var t = float(i) / float(segments - 1)  # 0 to 1 along length
		var z = (t - 0.5) * length  # Center the hull
		
		# Taper at bow and stern
		var taper = 1.0 - pow(abs(t - 0.5) * 2.0, 2.0) * 0.7
		var section_beam = beam * taper
		var section_depth = depth * taper
		
		# Bow is more pointed
		if t < 0.15:
			section_beam *= t / 0.15 * 0.5 + 0.5
		# Stern is also tapered but less
		if t > 0.85:
			section_beam *= (1.0 - t) / 0.15 * 0.6 + 0.4
		
		# Create cross-section vertices (simplified boat shape)
		# Bottom, sides, and gunwale
		var hw = section_beam * 0.5  # Half width
		
		if i > 0:
			var prev_t = float(i - 1) / float(segments - 1)
			var prev_z = (prev_t - 0.5) * length
			var prev_taper = 1.0 - pow(abs(prev_t - 0.5) * 2.0, 2.0) * 0.7
			var prev_beam = beam * prev_taper
			var prev_depth = depth * prev_taper
			
			if prev_t < 0.15:
				prev_beam *= prev_t / 0.15 * 0.5 + 0.5
			if prev_t > 0.85:
				prev_beam *= (1.0 - prev_t) / 0.15 * 0.6 + 0.4
			
			var prev_hw = prev_beam * 0.5
			
			# Bottom of hull
			st.set_color(hull_color * 0.8)
			_add_quad(st,
				Vector3(-prev_hw * 0.3, -prev_depth, prev_z),
				Vector3(prev_hw * 0.3, -prev_depth, prev_z),
				Vector3(hw * 0.3, -section_depth, z),
				Vector3(-hw * 0.3, -section_depth, z)
			)
			
			# Left side
			st.set_color(hull_color)
			_add_quad(st,
				Vector3(-prev_hw * 0.3, -prev_depth, prev_z),
				Vector3(-prev_hw, 0, prev_z),
				Vector3(-hw, 0, z),
				Vector3(-hw * 0.3, -section_depth, z)
			)
			
			# Right side
			_add_quad(st,
				Vector3(prev_hw * 0.3, -prev_depth, prev_z),
				Vector3(hw * 0.3, -section_depth, z),
				Vector3(hw, 0, z),
				Vector3(prev_hw, 0, prev_z)
			)
	
	st.generate_normals()
	mesh_instance.mesh = st.commit()
	
	# Material
	var mat = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.8
	mesh_instance.material_override = mat
	
	return mesh_instance


func _create_ribs_mesh() -> MeshInstance3D:
	var mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "RibsMesh"
	
	var stats = _calculate_ship_stats()
	var length = stats.length * 0.1
	var beam = stats.beam * 0.1
	var depth = stats.depth * 0.1
	
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	var rib_color = Color(0.4, 0.25, 0.15)  # Darker wood
	st.set_color(rib_color)
	
	# Create each rib as a curved beam
	for i in range(current_ribs):
		var t = float(i + 1) / float(current_ribs + 1)
		var z = (t - 0.5) * length
		
		# Taper
		var taper = 1.0 - pow(abs(t - 0.5) * 2.0, 2.0) * 0.7
		var section_beam = beam * taper
		var section_depth = depth * taper
		
		if t < 0.15:
			section_beam *= t / 0.15 * 0.5 + 0.5
		if t > 0.85:
			section_beam *= (1.0 - t) / 0.15 * 0.6 + 0.4
		
		var hw = section_beam * 0.5
		var rib_thickness = 0.01
		
		# Create rib as a U-shape
		# Left vertical
		_add_box(st, Vector3(-hw - rib_thickness, -section_depth, z), 
			Vector3(rib_thickness * 2, section_depth, rib_thickness))
		
		# Right vertical
		_add_box(st, Vector3(hw - rib_thickness, -section_depth, z),
			Vector3(rib_thickness * 2, section_depth, rib_thickness))
		
		# Bottom horizontal
		_add_box(st, Vector3(-hw * 0.3, -section_depth - rib_thickness, z),
			Vector3(hw * 0.6, rib_thickness * 2, rib_thickness))
	
	st.generate_normals()
	mesh_instance.mesh = st.commit()
	
	var mat = StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	mesh_instance.material_override = mat
	
	return mesh_instance


func _add_quad(st: SurfaceTool, v1: Vector3, v2: Vector3, v3: Vector3, v4: Vector3) -> void:
	# Triangle 1
	st.add_vertex(v1)
	st.add_vertex(v2)
	st.add_vertex(v3)
	# Triangle 2
	st.add_vertex(v1)
	st.add_vertex(v3)
	st.add_vertex(v4)


func _add_box(st: SurfaceTool, pos: Vector3, box_size: Vector3) -> void:
	var x = pos.x
	var y = pos.y
	var z = pos.z
	var sx = box_size.x
	var sy = box_size.y
	var sz = box_size.z
	
	# Front face
	_add_quad(st,
		Vector3(x, y, z + sz),
		Vector3(x + sx, y, z + sz),
		Vector3(x + sx, y + sy, z + sz),
		Vector3(x, y + sy, z + sz)
	)
	# Back face
	_add_quad(st,
		Vector3(x + sx, y, z),
		Vector3(x, y, z),
		Vector3(x, y + sy, z),
		Vector3(x + sx, y + sy, z)
	)
	# Top face
	_add_quad(st,
		Vector3(x, y + sy, z),
		Vector3(x, y + sy, z + sz),
		Vector3(x + sx, y + sy, z + sz),
		Vector3(x + sx, y + sy, z)
	)
