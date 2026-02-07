extends "res://scripts/ui/game_modal_overlay.gd"
## Ship Builder UI - Prosedural skipsbygger

signal ship_built(ship_data: Dictionary)

# UI References - absolute positioning layout (RibSelector under MainPanel; rest under Content)
@onready var main_panel: Control = $CenterContainer/MainPanel
@onready var rib_count_label: Label = $CenterContainer/MainPanel/RibSelector/RibCount
@onready var decrease_btn: Button = $CenterContainer/MainPanel/RibSelector/DecreaseBtn
@onready var increase_btn: Button = $CenterContainer/MainPanel/RibSelector/IncreaseBtn
@onready var ship_name_label: Label = $CenterContainer/MainPanel/Content/ShipInfo/ShipName
@onready var ship_stats_label: Label = $CenterContainer/MainPanel/Content/ShipInfo/ShipStats
# Temporarily removed to debug blue rectangle
#@onready var resource_list: VBoxContainer = $CenterContainer/MainPanel/Content/ResourceList
var resource_list: VBoxContainer = null
@onready var build_btn: Button = $CenterContainer/MainPanel/Content/BuildButton
# 2D ship preview
@onready var ship_preview_2d: Control = $CenterContainer/MainPanel/Content/ShipPreview2D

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
	_update_ship_preview()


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


func _process(_delta: float) -> void:
	# 2D preview doesn't need rotation
	pass


func _gui_input(_event: InputEvent) -> void:
	# 2D preview - no rotation needed
	pass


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
		_update_ship_preview()


func _on_increase_pressed() -> void:
	if current_ribs < MAX_RIBS:
		current_ribs += 1
		_update_display()
		_update_ship_preview()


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
	# Resource check temporarily disabled for testing
	#var resources = _calculate_resources()
	#for resource_id in resources:
	#	if not GameState.remove_resource(resource_id, resources[resource_id]):
	#		push_error("Failed to spend resources for ship")
	#		return
	
	# Create ship data
	var stats = _calculate_ship_stats()
	var category = _get_ship_category()
	
	var ship_data = {
		"ribs": current_ribs,
		"category": category.id,
		"name": category.name,
		"length": stats.length,
		"beam": stats.beam,
		"depth": stats.depth,
		"crew": stats.crew,
		"cargo": stats.cargo,
		"durability": 100,
		"built_tick": GameState.tick_count
	}
	
	ship_built.emit(ship_data)
	print("Ship built: %s with %d ribs" % [category.name, current_ribs])


func _update_ship_preview() -> void:
	if ship_preview_2d and ship_preview_2d.has_method("update_ship"):
		ship_preview_2d.update_ship(current_ribs)
