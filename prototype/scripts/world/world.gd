extends Node3D
## World game controller: 3D game world, tick engine, in-game UI.

var world_grid: WorldGrid
var terrain_renderer: TerrainRenderer
var tick_label: Label
var resource_list: VBoxContainer
var tile_info: Label
var building_info: Label

var resource_labels: Dictionary = {}

var tile_marker: MeshInstance3D
var langhus_marker: MeshInstance3D
var current_hover_tile: Vector2i = Vector2i(-1, -1)

var langhus_scene = preload("res://scenes/world/langhus/langhus.tscn")
var langhus_instance: Control = null
var _loading_screen_hidden_for_langhus: bool = false

var loading_overlay_scene = preload("res://scenes/start_screen/loading_overlay.tscn")
var loading_screen: CanvasLayer = null


func _ready() -> void:
	_show_loading_screen()
	await get_tree().process_frame
	_update_loading(10, "Initialiserer...")

	terrain_renderer = $TerrainRenderer as TerrainRenderer
	tick_label = $UI/ResourcePanel/VBoxContainer/TickLabel
	resource_list = $UI/ResourcePanel/VBoxContainer/ResourceList
	tile_info = $UI/InfoPanel/VBoxContainer/TileInfo
	building_info = $UI/InfoPanel/VBoxContainer/BuildingInfo

	if not terrain_renderer:
		push_error("World: TerrainRenderer not found!")
		return

	# Tile world lives in GameEngine (GameSession); create and register
	GameSession.clear_tile_world()
	var tile_world_script = load("res://scripts/game_engine/tile_world.gd") as GDScript
	var tw = Node.new()
	tw.name = "TileWorld"
	tw.set_script(tile_world_script)
	GameSession.add_child(tw)
	world_grid = GameSession.get_tile_world() as WorldGrid
	terrain_renderer.world_grid = world_grid

	if not world_grid:
		push_error("World: Tile world (GameEngine) not ready!")
		return

	GameState.tick_processed.connect(_on_tick_processed)
	GameState.turn_advanced.connect(_on_turn_advanced)
	GameState.resources_changed.connect(_on_resources_changed)
	world_grid.terrain_generated.connect(_on_terrain_generated)

	var en_turn_btn = $UI/EnTurnBtn as Button
	if en_turn_btn:
		en_turn_btn.pressed.connect(_advance_turn)
	var new_game_btn = $UI/NewGameBtn as Button
	if new_game_btn:
		new_game_btn.pressed.connect(new_game)
	var save_game_btn = $UI/SaveGameBtn as Button
	if save_game_btn:
		save_game_btn.pressed.connect(save_game)
	var langhus_btn = $UI/LanghusBtn as Button
	if langhus_btn:
		langhus_btn.pressed.connect(open_langhus)

	if GameState.pending_action == "load_game":
		_update_loading(20, "Laster lagret spill...")
		print("World: Loading saved game...")
		await get_tree().process_frame
		GameState.pending_action = ""
		_load_saved_game()
	else:
		GameState.pending_action = ""
		_update_loading(20, "Genererer verden...")
		print("World: Starting world generation...")
		await get_tree().process_frame
		GameSession.start_new_game(world_grid)


func _show_loading_screen() -> void:
	loading_screen = loading_overlay_scene.instantiate()
	add_child(loading_screen)


var _loading_start_time: int = 0

func _update_loading(percent: float, status: String) -> void:
	if _loading_start_time == 0:
		_loading_start_time = Time.get_ticks_msec()
	var elapsed_ms = Time.get_ticks_msec() - _loading_start_time
	var elapsed_sec = elapsed_ms / 1000.0
	print("[Loading %.2fs] %d%% - %s" % [elapsed_sec, int(percent), status])
	if loading_screen:
		var bg = loading_screen.get_node_or_null("LoadingOverlay")
		if bg and bg.has_method("set_progress"):
			bg.set_progress(percent, status)


func _hide_loading_screen() -> void:
	var total_time = (Time.get_ticks_msec() - _loading_start_time) / 1000.0
	print("[Loading %.2fs] Complete!" % total_time)
	_loading_start_time = 0
	if loading_screen:
		var bg = loading_screen.get_node_or_null("LoadingOverlay")
		if bg and bg.has_method("fade_out"):
			bg.fade_out(0.5)
		else:
			loading_screen.queue_free()
		loading_screen = null


func _on_terrain_generated() -> void:
	_update_loading(40, "Bygger landskap...")
	print("World: Terrain generated, creating 3D mesh...")
	await get_tree().process_frame
	terrain_renderer.generate_terrain(Callable(self, "_update_loading"))
	_update_loading(55, "Plasserer bygninger...")
	await get_tree().process_frame
	_place_starting_buildings()
	_update_loading(85, "Oppdaterer ressursliste...")
	await get_tree().process_frame
	_setup_resource_display()
	_create_tile_marker()
	_create_langhus_marker()
	terrain_renderer.apply_season(GameState.season, false)
	_update_tick_label()
	_update_loading(95, "Ferdig!")
	await get_tree().create_timer(0.3).timeout
	_hide_loading_screen()
	var en_turn_btn = $UI/EnTurnBtn as Button
	if en_turn_btn:
		en_turn_btn.grab_focus()
	print("World: Ready!")


func _place_starting_buildings() -> void:
	var grid_size = world_grid.grid_size
	var placed_forest = false
	var placed_bog = false
	var placed_meadow = false
	for x in range(grid_size):
		for y in range(grid_size):
			if placed_forest and placed_bog and placed_meadow:
				break
			var terrain = world_grid.get_terrain_at(Vector2i(x, y))
			var pos = Vector2i(x, y)
			match terrain:
				Tiles.HardWoodForest.Id, Tiles.SoftWoodForest.Id, Tiles.MixedForest.Id:
					if not placed_forest:
						if world_grid.place_building(pos, "forest_camp", 2):
							print("World: Placed forest_camp at (%d, %d)" % [x, y])
							placed_forest = true
				Tiles.Bog.Id:
					if not placed_bog:
						if world_grid.place_building(pos, "bog_iron_pit", 1):
							print("World: Placed bog_iron_pit at (%d, %d)" % [x, y])
							placed_bog = true
				Tiles.Meadow.Id:
					if not placed_meadow:
						if world_grid.place_building(pos, "sheep_pasture", 1):
							print("World: Placed sheep_pasture at (%d, %d)" % [x, y])
							placed_meadow = true


func _setup_resource_display() -> void:
	if not resource_list:
		return
	for child in resource_list.get_children():
		child.queue_free()
	var display_resources = [
		"soft_wood_log", "hard_wood_log", "hard_wood_planks",
		"bog_iron", "iron", "iron_nails",
		"wool_raw", "woven_cloth", "sail"
	]
	for resource_id in display_resources:
		var label = Label.new()
		label.text = "%s: %d" % [resource_id, GameState.get_resource(resource_id)]
		resource_list.add_child(label)
		resource_labels[resource_id] = label


func _on_tick_processed(tick_number: int) -> void:
	_update_tick_label()
	_update_resource_display()


func _on_turn_advanced(_tick_count: int, _season: int) -> void:
	_update_tick_label()
	if terrain_renderer and terrain_renderer.terrain_mesh_instance:
		terrain_renderer.apply_season(GameState.season, true)


func _advance_turn() -> void:
	if loading_screen and is_instance_valid(loading_screen):
		return
	if langhus_instance and langhus_instance.visible:
		return
	GameState.advance_turn()


func _update_tick_label() -> void:
	if not tick_label:
		return
	var season_names: Array[String] = ["Vinter", "Vår", "Sommer", "Høst"]
	var season_name: String = season_names[clampi(GameState.season, 0, 3)]
	var year: int = GameState.tick_count / 4 + 1
	tick_label.text = "%s, år %d (turn %d)" % [season_name, year, GameState.tick_count]
	if GameState.is_paused:
		tick_label.text += " [PAUSED]"


func _on_resources_changed(resource_id: String, amount: int) -> void:
	if resource_id in resource_labels:
		resource_labels[resource_id].text = "%s: %d" % [resource_id, amount]


func _update_resource_display() -> void:
	for resource_id in resource_labels:
		var amount = GameState.get_resource(resource_id)
		resource_labels[resource_id].text = "%s: %d" % [resource_id, amount]


func _create_tile_marker() -> void:
	tile_marker = MeshInstance3D.new()
	tile_marker.name = "TileMarker"
	var tile_size = world_grid.TILE_SIZE
	var plane = PlaneMesh.new()
	plane.size = Vector2(tile_size, tile_size)
	tile_marker.mesh = plane
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 1.0, 0.3, 0.4)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = true
	tile_marker.material_override = mat
	tile_marker.visible = false
	add_child(tile_marker)


func _create_langhus_marker() -> void:
	var old = get_node_or_null("LanghusMarker")
	if old:
		old.queue_free()
	var center = world_grid.get_start_center_tile()
	var tile_size = world_grid.TILE_SIZE
	var center_x = (center.x + 0.5) * tile_size
	var center_z = (center.y + 0.5) * tile_size
	var height = world_grid.get_height_at(center) + 0.5
	var box = BoxMesh.new()
	box.size = Vector3(tile_size * 0.5, tile_size * 0.4, tile_size * 0.5)
	langhus_marker = MeshInstance3D.new()
	langhus_marker.name = "LanghusMarker"
	langhus_marker.mesh = box
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.45, 0.28, 0.15)
	langhus_marker.material_override = mat
	langhus_marker.position = Vector3(center_x, height + box.size.y / 2.0, center_z)
	add_child(langhus_marker)


func _process(_delta: float) -> void:
	if tile_marker:
		_update_tile_hover()


func _update_tile_hover() -> void:
	var camera = get_viewport().get_camera_3d()
	if not camera or not world_grid:
		return
	var mouse_pos = get_viewport().get_mouse_position()
	var from = camera.project_ray_origin(mouse_pos)
	var to = from + camera.project_ray_normal(mouse_pos) * 2000
	var space_state = get_world_3d().direct_space_state
	var query = PhysicsRayQueryParameters3D.create(from, to)
	var result = space_state.intersect_ray(query)
	if result:
		var hit_pos = result.position
		var tile_x = int(hit_pos.x / world_grid.TILE_SIZE)
		var tile_y = int(hit_pos.z / world_grid.TILE_SIZE)
		var tile_pos = Vector2i(tile_x, tile_y)
		if tile_x >= 0 and tile_x < world_grid.grid_size and tile_y >= 0 and tile_y < world_grid.grid_size:
			current_hover_tile = tile_pos
			var tile_size = world_grid.TILE_SIZE
			var center_x = (tile_x + 0.5) * tile_size
			var center_z = (tile_y + 0.5) * tile_size
			var height = world_grid.get_height_at(tile_pos) + 0.5
			tile_marker.position = Vector3(center_x, height, center_z)
			tile_marker.visible = true
			_show_tile_info(tile_pos)
		else:
			tile_marker.visible = false
			current_hover_tile = Vector2i(-1, -1)
	else:
		tile_marker.visible = false
		current_hover_tile = Vector2i(-1, -1)


func _input(event: InputEvent) -> void:
	if loading_screen and is_instance_valid(loading_screen):
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if current_hover_tile != Vector2i(-1, -1):
			_handle_tile_click(current_hover_tile)
	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_ENTER:
				_advance_turn()
				get_viewport().set_input_as_handled()
				return
			KEY_KP_ENTER:
				_advance_turn()
				get_viewport().set_input_as_handled()
				return
			KEY_N:
				new_game()
			KEY_S:
				if event.ctrl_pressed:
					save_game()
			KEY_ESCAPE:
				if langhus_instance and langhus_instance.visible:
					close_langhus()
			KEY_L:
				if langhus_instance:
					close_langhus()
				else:
					open_langhus()


func _handle_tile_click(tile_pos: Vector2i) -> void:
	if tile_pos == world_grid.get_start_center_tile():
		open_langhus()
		return
	if tile_marker:
		var mat = tile_marker.material_override as StandardMaterial3D
		if mat:
			mat.albedo_color = Color(0.3, 1.0, 0.3, 0.6)
			await get_tree().create_timer(0.15).timeout
			mat.albedo_color = Color(1.0, 1.0, 0.3, 0.4)
	print("Clicked tile: (%d, %d)" % [tile_pos.x, tile_pos.y])


func _show_tile_info(pos: Vector2i) -> void:
	if not tile_info or not building_info:
		return
	var terrain = world_grid.get_terrain_at(pos)
	var tile_type = Tiles.get_by_id(terrain)
	var height = world_grid.get_height_at(pos)
	var name_str = tile_type.Name if tile_type else terrain
	tile_info.text = "Tile (%d, %d)\nTerreng: %s\nHøyde: %.1fm" % [
		pos.x, pos.y,
		name_str,
		height
	]
	var building = world_grid.get_building_at(pos)
	if building:
		var building_data = GameData.get_building(building.id)
		building_info.text = "Bygning: %s\nArbeidere: %d" % [
			building_data.get("name", building.id),
			building.get("workers", 0)
		]
	else:
		var allowed = GameData.get_allowed_buildings(terrain)
		if allowed:
			building_info.text = "Kan bygge: %s" % [", ".join(allowed.slice(0, 3))]
		else:
			building_info.text = "Kan ikke bygge her"


func open_langhus() -> void:
	if langhus_instance:
		return
	langhus_instance = langhus_scene.instantiate()
	langhus_instance.closed.connect(close_langhus)
	$UI.add_child(langhus_instance)
	if loading_screen and is_instance_valid(loading_screen) and loading_screen.visible:
		loading_screen.visible = false
		_loading_screen_hidden_for_langhus = true
	print("Langhus opened")


func close_langhus() -> void:
	if langhus_instance:
		langhus_instance.queue_free()
		langhus_instance = null
		if _loading_screen_hidden_for_langhus and loading_screen and is_instance_valid(loading_screen):
			loading_screen.visible = true
			_loading_screen_hidden_for_langhus = false
		var en_turn_btn = $UI/EnTurnBtn as Button
		if en_turn_btn:
			en_turn_btn.grab_focus()
		print("Langhus closed")


func new_game() -> void:
	print("World: Starting new game...")
	GameState.tick_count = 0
	GameState.season = 1  # Start in spring (Vår)
	_show_loading_screen()
	await get_tree().process_frame
	_update_loading(10, "Starter nytt spill...")
	terrain_renderer.clear_terrain()
	_clear_ships()
	_update_loading(30, "Genererer verden...")
	await get_tree().process_frame
	GameSession.start_new_game(world_grid)


func save_game() -> void:
	print("World: Saving game...")
	if SaveSystem.save_game(world_grid):
		print("World: Game saved successfully!")
	else:
		push_error("World: Failed to save game!")


func _load_saved_game() -> void:
	var save_data = SaveSystem.load_game()
	if save_data.is_empty():
		push_warning("World: No save data, generating new world")
		GameSession.start_new_game(world_grid)
		return
	_update_loading(30, "Gjenoppretter verden...")
	await get_tree().process_frame
	SaveSystem.apply_game_state(save_data)
	_update_loading(50, "Bygger kart...")
	await get_tree().process_frame
	SaveSystem.apply_world_data(world_grid, save_data)
	world_grid.terrain_generated.emit()


func _clear_ships() -> void:
	for child in get_children():
		if child.name.begins_with("Ship_"):
			child.queue_free()
