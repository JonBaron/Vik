extends Node3D
## World game controller: 3D game world, turn-based game, in-game UI.

const Resources = preload("res://game_engine/economy/resources.gd")
const PlayerValueModel = preload("res://game_engine/economy/player_value_model.gd")

var world_grid: WorldGrid
var terrain_renderer: TerrainRenderer

const COLLISION_LAYER_CLICKABLE: int = 2  # Langhus and ships; raycast this layer first for hover/click
const HOVER_SCALE: float = 1.05  # Slight scale up when hovering over clickable

var langhus_marker: Node3D
var naust_marker: Node3D
var current_hover_tile: Vector2i = Vector2i(-1, -1)
var current_hover_clickable: Node = null  # LanghusMarker or ship Node3D when hovered
var _prev_hover_clickable: Node = null  # For resetting hover scale when leaving
var _ship_hover_panel: PanelContainer = null  # Wraps label for background
var _ship_hover_label: Label = null  # Shows ship name + infoboks data when hovering

var langhus_scene = preload("res://game_rendering/ui/langhus/langhus.tscn")
var naust_scene = preload("res://game_rendering/ui/naust/naust.tscn")
var event_modal_scene = preload("res://game_rendering/ui/event/event.tscn")
var help_dialog_scene = preload("res://game_rendering/ui/common/help_dialog.tscn")
var longhouse_scene = preload("res://game_rendering/world/assets/buildings/longhouse/scene.gltf") as PackedScene
var smoke_scene = preload("res://game_rendering/smoke/Smoke_Scene.tscn")
var langhus_instance: Control = null
var naust_instance: Control = null
var event_modal_instance: Control = null
var _event_modal_is_no_food: bool = false
var _pending_game_over_reason: String = ""
var help_dialog_instance: Window = null
var _loading_screen_hidden_for_langhus: bool = false

var loading_overlay_scene = preload("res://start_screen/loading_overlay.tscn")
var loading_screen: CanvasLayer = null

## Track per-ship movement tweens so we can kill them before starting a new animation
var _ship_movement_tweens: Dictionary = {}

## When true, spawn one ship on water after terrain is ready (new game only; set false when loading).
var _spawn_initial_ship: bool = true
var _terrain_generating: bool = false

## Auto-advance turns every N seconds. SPACE to pause.
var _auto_tick_timer: Timer = null
const AUTO_TICK_INTERVAL_SEC: float = 8.0
const AI_ONLY_MAX_TURNS: int = 200

## Pause state (SPACE to toggle)
var _game_paused: bool = false
var _paused_label: Label = null
var _debug_timer_label: Label = null

## Water material reference for ship wake/foam uniforms (set when terrain is ready).
var _water_material: ShaderMaterial = null

## Wake trail: ring buffer of recent positions per ship (keyed by ship instance ID).
## Each entry is Array[Vector4] with up to TRAIL_MAX_POINTS elements (newest first).
const TRAIL_MAX_POINTS: int = 16
const TRAIL_SAMPLE_INTERVAL: float = 0.3  # seconds between trail samples
const TRAIL_MIN_DISTANCE: float = 1.5     # metres – skip sample if ship hasn't moved
var _ship_trails: Dictionary = {}  # int (instance_id) -> Array[Vector4]
var _trail_timer: float = 0.0

## In-game observer log UI
var _log_panel: PanelContainer = null
var _log_label: RichTextLabel = null
var _log_toggle_btn: Button = null

## Clickable hint: show "?" above langhus/ships until player has clicked. Green with border.
var _langhus_opened_once: bool = false
const CLICKABLE_HINT_NAME: String = "ClickableHint"

## First-person camera on board ship. Created in _ready.
var _ship_first_person_camera: ShipFirstPersonCamera = null


func _ready() -> void:
	_show_loading_screen()
	await get_tree().process_frame
	_update_loading(10, "Initialiserer...")

	terrain_renderer = $TerrainRenderer as TerrainRenderer

	if not terrain_renderer:
		push_error("World: TerrainRenderer not found!")
		return

	# Tile world lives in GameEngine (GameSession); create and register
	GameSession.clear_tile_world()
	var tile_world_script = load("res://game_engine/tiles/tile_world.gd") as GDScript
	var tw = Node.new()
	tw.name = "TileWorld"
	tw.set_script(tile_world_script)
	GameSession.add_child(tw)
	world_grid = GameSession.get_tile_world() as WorldGrid
	terrain_renderer.world_grid = world_grid
	var minimap = get_node_or_null("UI/Minimap")
	if minimap and "world_grid" in minimap:
		minimap.world_grid = world_grid

	if not world_grid:
		push_error("World: Tile world (GameEngine) not ready!")
		return

	GameState.turn_advanced.connect(_on_turn_advanced)
	GameState.resources_changed.connect(_on_resources_changed)
	GameState.request_ship_spawn.connect(_on_request_ship_spawn)
	GameState.request_outside_ship_spawn.connect(_on_request_outside_ship_spawn)
	GameState.unit_moved.connect(_on_unit_moved)
	GameState.on_ship_exit = _on_ship_exited
	GameState.event_no_food.connect(_on_event_no_food)
	GameState.game_over.connect(_on_game_over)
	world_grid.terrain_generated.connect(_on_terrain_generated)

	var new_game_btn = get_node_or_null("UI/NewGameBtn") as Button
	if new_game_btn:
		new_game_btn.pressed.connect(new_game)
	var save_game_btn = get_node_or_null("UI/SaveGameBtn") as Button
	if save_game_btn:
		save_game_btn.pressed.connect(_on_save_and_exit)
	var langhus_btn = get_node_or_null("UI/LanghusBtn") as Button
	if langhus_btn:
		langhus_btn.pressed.connect(open_langhus)
	var help_btn = get_node_or_null("UI/HelpBtn") as Button
	if help_btn:
		help_btn.pressed.connect(_on_help_pressed)

	# Hover tooltip: shown for ships and longhouses in all modes
	_ship_hover_panel = PanelContainer.new()
	_ship_hover_panel.name = "HoverTooltipPanel"
	_ship_hover_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ship_hover_panel.visible = false
	_ship_hover_panel.z_index = 10
	var tooltip_style := StyleBoxFlat.new()
	tooltip_style.bg_color = Color(0.08, 0.06, 0.04, 0.88)
	tooltip_style.border_color = Color(0.6, 0.5, 0.3, 1.0)
	tooltip_style.set_border_width_all(1)
	tooltip_style.set_corner_radius_all(4)
	tooltip_style.content_margin_left = 10
	tooltip_style.content_margin_right = 10
	tooltip_style.content_margin_top = 8
	tooltip_style.content_margin_bottom = 8
	_ship_hover_panel.add_theme_stylebox_override("panel", tooltip_style)
	_ship_hover_label = Label.new()
	_ship_hover_label.name = "HoverTooltipLabel"
	_ship_hover_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ship_hover_label.add_theme_font_size_override("font_size", 14)
	_ship_hover_label.add_theme_color_override("font_color", Color(0.95, 0.90, 0.78))
	_ship_hover_panel.add_child(_ship_hover_label)
	$UI.add_child(_ship_hover_panel)

	# First-person camera for ship view (click ship to enter, Escape to exit)
	_ship_first_person_camera = ShipFirstPersonCamera.new()
	_ship_first_person_camera.name = "ShipFirstPersonCamera"
	add_child(_ship_first_person_camera)

	if GameState.pending_action == "load_game":
		_update_loading(20, "Laster lagret spill...")
		print("World: Loading saved game...")
		await get_tree().process_frame
		GameState.pending_action = ""
		_load_saved_game()
	elif GameState.pending_action == "ai_only_game":
		GameState.pending_action = ""
		_update_loading(20, "Genererer verden (AI-kun)...")
		print("World: Starting AI-only game...")
		await get_tree().process_frame
		GameSession.create_ai_only_session(world_grid)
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
	if _terrain_generating:
		push_warning("World: terrain_generated signal received while already generating - ignoring duplicate")
		return
	_terrain_generating = true
	_update_loading(40, "Bygger landskap...")
	print("World: Terrain generated, creating 3D mesh...")
	# Update camera bounds to match actual world size
	var cam_ctrl := get_node_or_null("CameraController") as CameraController
	if cam_ctrl and world_grid:
		cam_ctrl.set_map_size(world_grid.grid_size * world_grid.TILE_SIZE)
	await get_tree().process_frame
	await terrain_renderer.generate_terrain(Callable(self, "_update_loading"))
	_update_loading(92, "Setter opp spill...")
	await get_tree().process_frame
	_create_langhus_marker()
	# Focus camera on human player's langhus base (new game or load)
	if cam_ctrl and langhus_marker and is_instance_valid(langhus_marker):
		cam_ctrl.focus_on(langhus_marker.global_position)
	terrain_renderer.apply_season(GameState.get_phase(), false)
	_prev_phase = GameState.get_phase()
	_update_loading(98, "Ferdig!")
	await get_tree().create_timer(0.3).timeout
	# AI-only: give some AI players starting ships (medium+ size) so observer has something to watch
	if not GameSession.has_human_player():
		_spawn_initial_ai_ships()
	# Ships are otherwise built via resource spending in advance_turn
	_hide_loading_screen()
	_update_turn_info()
	# AI-only: hide langhus button (no human to manage it)
	var langhus_btn = get_node_or_null("UI/LanghusBtn") as Button
	if langhus_btn:
		langhus_btn.visible = GameSession.has_human_player()
	# Observer log + auto-tick timer + pause label
	_create_observer_log_ui()
	ObserverLog.log_tile_map(world_grid)
	_create_paused_label()
	_start_auto_tick_timer()
	# Grab water shader material so we can update ship wake uniforms each frame.
	if terrain_renderer and terrain_renderer.water_renderer and terrain_renderer.water_renderer.ocean_expanse_mesh_instance:
		var mi := terrain_renderer.water_renderer.ocean_expanse_mesh_instance as MeshInstance3D
		if mi and mi.material_override is ShaderMaterial:
			_water_material = mi.material_override as ShaderMaterial
			print("World: Water material acquired for wake uniforms")
	_terrain_generating = false
	print("World: Ready!")


## Push ship positions/headings into the water shader for hull foam + wake.
func _update_ship_wake_uniforms(delta: float) -> void:
	if not _water_material:
		return
	var ships := get_tree().get_nodes_in_group("world_ships")
	var count := mini(ships.size(), 8)
	var data := PackedVector4Array()
	data.resize(8)
	for i in 8:
		data[i] = Vector4(0.0, 0.0, 1.0, 0.0)
	for i in count:
		var ship := ships[i] as Node3D
		if not is_instance_valid(ship):
			count -= 1
			continue
		var ry: float = ship.rotation.y
		data[i] = Vector4(ship.position.x, ship.position.z, cos(ry), -sin(ry))
	_water_material.set_shader_parameter("ship_count", count)
	_water_material.set_shader_parameter("ship_data", data)

	# --- Trail sampling (throttled) ---
	_trail_timer += delta
	if _trail_timer >= TRAIL_SAMPLE_INTERVAL:
		_trail_timer -= TRAIL_SAMPLE_INTERVAL
		_sample_ship_trails(ships, count)

	# --- Pack trails into flat uniform arrays ---
	# Godot shader uniform arrays need plain Array, not PackedArray, for reliable upload.
	var trail_data: Array[Vector4] = []
	trail_data.resize(8 * TRAIL_MAX_POINTS)
	var trail_counts: Array[float] = []
	trail_counts.resize(8)
	var default_pt := Vector4(0.0, 0.0, 1.0, 0.0)
	for j in trail_data.size():
		trail_data[j] = default_pt
	for j in trail_counts.size():
		trail_counts[j] = 0.0
	for i in count:
		var ship := ships[i] as Node3D
		if not is_instance_valid(ship):
			continue
		var sid: int = ship.get_instance_id()
		var trail: Array = _ship_trails.get(sid, []) as Array
		trail_counts[i] = float(trail.size())
		for j in trail.size():
			trail_data[i * TRAIL_MAX_POINTS + j] = trail[j]
	_water_material.set_shader_parameter("ship_trail_data", trail_data)
	_water_material.set_shader_parameter("ship_trail_counts", trail_counts)


var _trail_debug_counter: int = 0

func _sample_ship_trails(ships: Array[Node], count: int) -> void:
	var live_ids: Array[int] = []
	for i in range(count):
		var ship := ships[i] as Node3D
		if not is_instance_valid(ship):
			continue
		var sid: int = ship.get_instance_id()
		live_ids.append(sid)
		var ry: float = ship.rotation.y
		var pt := Vector4(ship.position.x, ship.position.z, cos(ry), -sin(ry))
		if not _ship_trails.has(sid):
			_ship_trails[sid] = [pt]
			continue
		var trail: Array = _ship_trails[sid] as Array
		var last: Vector4 = trail[0]
		var dx: float = pt.x - last.x
		var dz: float = pt.y - last.y  # vec4.y = world_z
		var dist_sq: float = dx * dx + dz * dz
		if dist_sq < TRAIL_MIN_DISTANCE * TRAIL_MIN_DISTANCE:
			continue
		trail.insert(0, pt)
		if trail.size() > TRAIL_MAX_POINTS:
			trail.resize(TRAIL_MAX_POINTS)
	# Debug: print every ~5s
	_trail_debug_counter += 1
	if _trail_debug_counter % 16 == 0:
		var info := "Wake trails: %d ships, trails=" % count
		for sid in _ship_trails:
			info += "%d " % (_ship_trails[sid] as Array).size()
		print(info)
	# Prune trails for ships that no longer exist
	for sid in _ship_trails.keys():
		if sid not in live_ids:
			_ship_trails.erase(sid)


var _prev_phase: int = -1

func _on_turn_advanced(_tick_count: int, _season: int) -> void:
	_update_turn_info()
	var phase: int = GameState.get_phase()
	if terrain_renderer and terrain_renderer.terrain_mesh_instance and phase != _prev_phase:
		_prev_phase = phase
		terrain_renderer.apply_season(phase, true)
	_update_ships_arrival_visibility()
	# Auto-open event modals for ships arriving at human player's base
	if GameSession.has_human_player():
		_auto_open_pending_event()


func _advance_turn() -> void:
	if _game_paused:
		return
	if loading_screen and is_instance_valid(loading_screen):
		return
	if (langhus_instance and langhus_instance.visible) or (naust_instance and naust_instance.visible):
		return
	var player_id: String = GameState.get_turn_trigger_player_id()
	GameState.perform_action(player_id, "advance_turn", {})


func _start_auto_tick_timer() -> void:
	if _auto_tick_timer and is_instance_valid(_auto_tick_timer):
		_auto_tick_timer.queue_free()
	_auto_tick_timer = Timer.new()
	_auto_tick_timer.name = "AutoTickTimer"
	_auto_tick_timer.wait_time = AUTO_TICK_INTERVAL_SEC
	_auto_tick_timer.autostart = false
	_auto_tick_timer.timeout.connect(_on_auto_tick)
	add_child(_auto_tick_timer)
	_auto_tick_timer.start()
	print("World: Auto-advancing turns every %.1fs" % AUTO_TICK_INTERVAL_SEC)


func _on_auto_tick() -> void:
	if _game_paused:
		return
	if not GameSession.has_human_player() and GameState.tick_count >= AI_ONLY_MAX_TURNS:
		_auto_tick_timer.stop()
		ObserverLog.log("=== AI-kun avsluttet etter %d runder ===" % AI_ONLY_MAX_TURNS)
		return
	_advance_turn()


func _toggle_pause() -> void:
	_game_paused = not _game_paused
	if _paused_label:
		_paused_label.visible = _game_paused
	if _auto_tick_timer and is_instance_valid(_auto_tick_timer):
		if _game_paused:
			_auto_tick_timer.stop()
		else:
			_auto_tick_timer.start()


func _create_paused_label() -> void:
	_paused_label = Label.new()
	_paused_label.name = "PausedLabel"
	_paused_label.text = "Paused"
	_paused_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_paused_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_paused_label.add_theme_font_size_override("font_size", 72)
	_paused_label.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 0.7))
	_paused_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	_paused_label.add_theme_constant_override("shadow_offset_x", 3)
	_paused_label.add_theme_constant_override("shadow_offset_y", 3)
	_paused_label.set_anchors_preset(Control.PRESET_CENTER)
	_paused_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_paused_label.grow_vertical = Control.GROW_DIRECTION_BOTH
	_paused_label.visible = false
	$UI.add_child(_paused_label)
	# Debug timer label (bottom left, above controls hint)
	_debug_timer_label = Label.new()
	_debug_timer_label.name = "DebugTimerLabel"
	_debug_timer_label.add_theme_font_size_override("font_size", 14)
	_debug_timer_label.add_theme_color_override("font_color", Color(1.0, 1.0, 0.5, 0.9))
	_debug_timer_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.8))
	_debug_timer_label.add_theme_constant_override("shadow_offset_x", 1)
	_debug_timer_label.add_theme_constant_override("shadow_offset_y", 1)
	_debug_timer_label.anchor_left = 0.0
	_debug_timer_label.anchor_top = 1.0
	_debug_timer_label.anchor_right = 0.0
	_debug_timer_label.anchor_bottom = 1.0
	_debug_timer_label.offset_left = 10
	_debug_timer_label.offset_top = -110
	_debug_timer_label.offset_bottom = -40
	$UI.add_child(_debug_timer_label)


func _create_observer_log_ui() -> void:
	# Skip if already created (e.g. terrain_generated emitted again on New Game)
	if _log_panel and is_instance_valid(_log_panel) and _log_panel.get_parent():
		return

	var ui := $UI as CanvasLayer

	# Toggle button — next to Help/Save in top-right
	_log_toggle_btn = Button.new()
	_log_toggle_btn.name = "LogToggleBtn"
	_log_toggle_btn.text = "Logg"
	_log_toggle_btn.focus_mode = Control.FOCUS_NONE
	_log_toggle_btn.anchor_left = 1.0
	_log_toggle_btn.anchor_right = 1.0
	_log_toggle_btn.offset_left = -550.0
	_log_toggle_btn.offset_top = 15.0
	_log_toggle_btn.offset_right = -390.0
	_log_toggle_btn.offset_bottom = 65.0
	_log_toggle_btn.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_log_toggle_btn.add_theme_font_size_override("font_size", 18)
	_log_toggle_btn.pressed.connect(_on_log_toggle)
	ui.add_child(_log_toggle_btn)

	# Log panel — large transparent overlay, left side (below minimap)
	_log_panel = PanelContainer.new()
	_log_panel.name = "ObserverLogPanel"
	_log_panel.anchor_left = 0.0
	_log_panel.anchor_top = 0.0
	_log_panel.anchor_right = 0.0
	_log_panel.anchor_bottom = 0.0
	_log_panel.offset_left = 300.0
	_log_panel.offset_top = 15.0
	_log_panel.offset_right = 1400.0
	_log_panel.offset_bottom = 1000.0
	_log_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color(0.0, 0.0, 0.0, 0.45)
	panel_style.set_corner_radius_all(6)
	panel_style.set_content_margin_all(8)
	_log_panel.add_theme_stylebox_override("panel", panel_style)
	_log_panel.visible = false
	ui.add_child(_log_panel)

	# RichTextLabel inside panel — mono font for ASCII map alignment
	_log_label = RichTextLabel.new()
	_log_label.name = "ObserverLogLabel"
	_log_label.bbcode_enabled = false
	_log_label.scroll_following = true
	_log_label.selection_enabled = false
	_log_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_log_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	# Mono font for ASCII map alignment; SystemFont falls back to theme default if no mono found
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["Consolas", "Courier New", "Monaco", "DejaVu Sans Mono", "Liberation Mono"])
	_log_label.add_theme_font_override("normal_font", mono)
	_log_label.add_theme_font_size_override("normal_font_size", 13)
	_log_label.add_theme_color_override("default_color", Color(0.95, 0.92, 0.80))
	_log_panel.add_child(_log_label)

	# Populate with any lines already buffered before UI was ready
	var existing := ObserverLog.get_all()
	if not existing.is_empty():
		_log_label.text = existing

	# Connect to future log messages (guard: _create_observer_log_ui can run again on terrain regen)
	if not ObserverLog.message_logged.is_connected(_on_observer_log_message):
		ObserverLog.message_logged.connect(_on_observer_log_message)


func _on_log_toggle() -> void:
	if _log_panel:
		_log_panel.visible = not _log_panel.visible
		_log_toggle_btn.text = "Logg ▲" if _log_panel.visible else "Logg ▼"


func _on_observer_log_message(msg: String) -> void:
	if _log_label:
		_log_label.text += msg + "\n"


func _on_en_turn_btn_hover(entered: bool) -> void:
	var btn = get_node_or_null("UI/EnTurnBtn") as Control
	if btn:
		btn.modulate = Color(1.15, 1.15, 1.15) if entered else Color.WHITE


func _update_turn_info() -> void:
	var label = get_node_or_null("UI/TurnInfo") as Label
	if label:
		label.text = "Runde %d\n%s, år %d" % [GameState.tick_count, GameState.get_season_display_name(), GameState.get_year()]
	_update_resources_info()


func _update_debug_timer_label() -> void:
	if not _debug_timer_label or not _auto_tick_timer:
		return
	var time_left: float = _auto_tick_timer.time_left if _auto_tick_timer.is_stopped() == false else 0.0
	var phase: int = GameState.get_phase()
	var tween_active: bool = false
	var tween_progress: float = 0.0
	if terrain_renderer and terrain_renderer._season_tween and terrain_renderer._season_tween.is_valid():
		tween_active = true
		tween_progress = terrain_renderer._season_tween.get_total_elapsed_time() / terrain_renderer.SEASON_TRANSITION_DURATION
	var info := SeasonPhase.get_season_info(phase)
	_debug_timer_label.text = "Phase: %d (%s)\nSeason: %s (blend=%.1f)\nNext turn: %.1fs\nTween: %s (%.0f%%)" % [
		phase,
		SeasonPhase.get_phase_description(phase),
		info.season_name,
		info.blend,
		time_left,
		"active" if tween_active else "done",
		tween_progress * 100.0
	]


func _on_resources_changed(_resource_id: String, _amount: int) -> void:
	_update_resources_info()


func _update_resources_info() -> void:
	var res_label = get_node_or_null("UI/ResourcesInfo") as Label
	if not res_label:
		return
	var player_id: String = GameState.get_turn_trigger_player_id()
	var parts: PackedStringArray = []
	for rt in Resources.get_all():
		var amount: int = GameState.get_player_resource(player_id, rt.id)
		parts.append("%s: %d" % [rt.name, amount])
	var prefix: String = ""
	if not GameSession.has_human_player():
		prefix = "[%s] " % player_id
	res_label.text = prefix + "\n".join(parts)


func _create_langhus_marker() -> void:
	# Clear existing longhouse markers/smoke (human + AI) and naust
	var old = get_node_or_null("LanghusMarker")
	if old:
		old.queue_free()
	var old_naust = get_node_or_null("NaustMarker")
	if old_naust:
		old_naust.queue_free()
	var old_smoke = get_node_or_null("LanghusSmoke")
	if old_smoke:
		old_smoke.queue_free()
	for child in get_children():
		if child is Node3D and (child.name.begins_with("LanghusMarkerAI_") or child.name.begins_with("LanghusSmokeAI_")):
			child.queue_free()

	if not world_grid:
		return

	var tile_size = world_grid.TILE_SIZE

	# Find human player index (fallback to 0)
	var human_index: int = 0
	for i in range(GameSession.players.size()):
		var p = GameSession.players[i]
		if p and p.is_human:
			human_index = i
			break

	# One langhus per player (human + AI), at each settlement tile
	for i in range(GameSession.players.size()):
		var tile: Vector2i = world_grid.get_settlement_tile(i)
		if tile.x < 0 or tile.y < 0:
			continue
		var center_x = (tile.x + 0.5) * tile_size
		var center_z = (tile.y + 0.5) * tile_size
		# Use actual terrain mesh surface so longhouse sits on ground (grid height can differ from interpolated mesh)
		var height = terrain_renderer.get_terrain_surface_height_at(center_x, center_z)
		var node = longhouse_scene.instantiate() as Node3D
		var is_human: bool = (i == human_index)
		node.name = "LanghusMarker" if is_human else "LanghusMarkerAI_%d" % i
		node.set_meta("player_index", i)
		node.position = Vector3(center_x, height, center_z)
		node.scale = Vector3.ONE * (tile_size / 30.0)
		add_child(node)
		# All langhus get clickable area so mouse-over tooltip works (especially in observer mode)
		_add_clickable_area(node, Vector3(25, 15, 20))  # Box in local space for longhouse
		if is_human:
			langhus_marker = node
			var hint = _create_clickable_hint_label()
			hint.position = Vector3(0, 18, 0)  # Above longhouse roof
			node.add_child(hint)
			# Create black clickable naust box next to langhus
			naust_marker = _create_naust_marker(center_x, height, center_z, tile_size)
			add_child(naust_marker)
		var smoke = smoke_scene.instantiate() as Node3D
		smoke.name = "LanghusSmoke" if is_human else "LanghusSmokeAI_%d" % i
		smoke.position = Vector3(center_x, height + 13.0, center_z)
		add_child(smoke)


func _add_clickable_area(parent: Node3D, box_size: Vector3) -> void:
	# StaticBody3D so intersect_ray hits it (Area3D is not hit by physics raycast in Godot)
	var body = StaticBody3D.new()
	body.name = "ClickableArea"
	body.collision_layer = COLLISION_LAYER_CLICKABLE
	body.collision_mask = 0
	var shape = BoxShape3D.new()
	shape.size = box_size
	var col = CollisionShape3D.new()
	col.shape = shape
	body.add_child(col)
	parent.add_child(body)


## Creates a black clickable box (naust) next to the langhus. Opens naust UI when clicked.
func _create_naust_marker(center_x: float, height: float, center_z: float, tile_size: float) -> Node3D:
	var node = Node3D.new()
	node.name = "NaustMarker"
	# Position to the right of langhus (positive X)
	node.position = Vector3(center_x + 18.0, height + 2.0, center_z)
	node.scale = Vector3.ONE * (tile_size / 30.0)
	var mesh_inst = MeshInstance3D.new()
	mesh_inst.name = "NaustBox"
	var box = BoxMesh.new()
	box.size = Vector3(8, 6, 10)
	mesh_inst.mesh = box
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.05, 0.05, 0.05)
	mesh_inst.material_override = mat
	node.add_child(mesh_inst)
	_add_clickable_area(node, Vector3(8, 6, 10))
	return node


## Creates a green "?" Label3D with border as hint that this object is clickable.
func _create_clickable_hint_label() -> Label3D:
	var label = Label3D.new()
	label.name = CLICKABLE_HINT_NAME
	label.text = "?"
	label.font_size = 900
	label.outline_size = 200
	label.modulate = Color(0.3, 0.90, 0.35)  # Green (base; pulsed in _update_clickable_hint_visibility)
	label.outline_modulate = Color(0.0, 0.0, 0.0)
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return label


## Pulsing green for clickable hint (sparks curiosity). Oscillates between dimmer and brighter.
func _get_pulse_green_color() -> Color:
	var t = Time.get_ticks_msec() / 1000.0
	var s = (sin(t * 2.0) + 1.0) * 0.5  # 0..1, ~1 Hz
	var r = lerpf(0.25, 0.5, s)
	var g = lerpf(0.82, 1.0, s)
	var b = lerpf(0.28, 0.45, s)
	return Color(r, g, b)


## Show "?" above langhus and ships that are clickable and not yet opened; hide after first click.
func _update_clickable_hint_visibility() -> void:
	if langhus_marker and is_instance_valid(langhus_marker):
		var hint = langhus_marker.get_node_or_null(CLICKABLE_HINT_NAME)
		if hint:
			hint.visible = not _langhus_opened_once
			if hint.visible:
				hint.modulate = _get_pulse_green_color()
	for ship in get_tree().get_nodes_in_group("world_ships"):
		if not is_instance_valid(ship):
			continue
		var hint = ship.get_node_or_null(CLICKABLE_HINT_NAME)
		if hint:
			hint.visible = false


func _process(delta: float) -> void:
	_update_clickable_hint_visibility()
	_update_tile_hover()
	_update_ship_wake_uniforms(delta)
	_update_debug_timer_label()


func _update_tile_hover() -> void:
	var camera = get_viewport().get_camera_3d()
	if not camera or not world_grid:
		return
	# Don't hover/raycast when in ship first-person view (mouse captured for look)
	if _ship_first_person_camera and _ship_first_person_camera.camera.current:
		_set_cursor_hand(false)
		current_hover_clickable = null
		if _ship_hover_panel:
			_ship_hover_panel.visible = false
		if _prev_hover_clickable:
			_apply_hover_effect(_prev_hover_clickable, false)
			_prev_hover_clickable = null
		current_hover_tile = Vector2i(-1, -1)
		return
	# Don't hover/raycast 3D clickables when modal overlays block the view
	if (langhus_instance and langhus_instance.visible) or (naust_instance and naust_instance.visible) or (event_modal_instance and event_modal_instance.visible):
		_set_cursor_hand(false)
		current_hover_clickable = null
		if _ship_hover_panel:
			_ship_hover_panel.visible = false
		if _prev_hover_clickable:
			_apply_hover_effect(_prev_hover_clickable, false)
			_prev_hover_clickable = null
		current_hover_tile = Vector2i(-1, -1)
		return
	var mouse_pos = get_viewport().get_mouse_position()
	var from = camera.project_ray_origin(mouse_pos)
	var to = from + camera.project_ray_normal(mouse_pos) * 2000
	var space_state = get_world_3d().direct_space_state

	# 1) Raycast clickables (langhus, ships) – layer 2
	var query_clickable = PhysicsRayQueryParameters3D.create(from, to)
	query_clickable.collision_mask = COLLISION_LAYER_CLICKABLE
	var result_clickable = space_state.intersect_ray(query_clickable)
	if result_clickable and result_clickable.collider is StaticBody3D:
		var body = result_clickable.collider as StaticBody3D
		var hovered = body.get_parent()
		var treat_as_clickable := false
		if hovered.is_in_group("world_ships"):
			treat_as_clickable = true  # Click to enter first-person view on any ship (even AI)
		elif GameSession.has_human_player():
			treat_as_clickable = true  # Langhus/Naust only if human player exists
		if treat_as_clickable:
			current_hover_clickable = hovered
			current_hover_tile = Vector2i(-1, -1)
			_set_cursor_hand(true)
		else:
			current_hover_clickable = null
			_set_cursor_hand(false)
		if _prev_hover_clickable != hovered:
			_apply_hover_effect(_prev_hover_clickable, false)
		_apply_hover_effect(hovered, treat_as_clickable)
		_prev_hover_clickable = hovered
		# Tooltip: always shown when hovering any ship, langhus, or naust
		if _ship_hover_panel and _ship_hover_label:
			var tooltip_text := ""
			if hovered.is_in_group("world_ships"):
				tooltip_text = _get_ship_hover_text(hovered)
			elif naust_marker and hovered == naust_marker:
				tooltip_text = " ~ Naust ~\n\nKlikk for å bygge skip"
			else:
				tooltip_text = _get_langhus_hover_text(hovered)
			if not tooltip_text.is_empty():
				_ship_hover_label.text = tooltip_text
				_ship_hover_panel.reset_size()
				_position_tooltip_deferred.call_deferred(mouse_pos)
				_ship_hover_panel.visible = true
			else:
				_ship_hover_panel.visible = false
		return

	# Not over a clickable – clear hover and hide tooltip
	_set_cursor_hand(false)
	current_hover_clickable = null
	if _ship_hover_panel:
		_ship_hover_panel.visible = false
	if _prev_hover_clickable:
		_apply_hover_effect(_prev_hover_clickable, false)
		_prev_hover_clickable = null

	# 2) Raycast terrain (layer 1 only) for tile
	var query = PhysicsRayQueryParameters3D.create(from, to)
	query.collision_mask = 1
	var result = space_state.intersect_ray(query)
	if result:
		var hit_pos = result.position
		var tile_x = int(hit_pos.x / world_grid.TILE_SIZE)
		var tile_y = int(hit_pos.z / world_grid.TILE_SIZE)
		var tile_pos = Vector2i(tile_x, tile_y)
		if tile_x >= 0 and tile_x < world_grid.grid_size and tile_y >= 0 and tile_y < world_grid.grid_size:
			current_hover_tile = tile_pos
		else:
			current_hover_tile = Vector2i(-1, -1)
	else:
		current_hover_tile = Vector2i(-1, -1)


func _set_cursor_hand(hand: bool) -> void:
	if hand:
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND)
	else:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)


func _position_tooltip_deferred(mouse_pos: Vector2) -> void:
	if not _ship_hover_panel or not is_instance_valid(_ship_hover_panel):
		return
	var vp_size = get_viewport().get_visible_rect().size
	var tip_pos = mouse_pos + Vector2(16, 20)
	var tip_size = _ship_hover_panel.size
	tip_pos.x = minf(tip_pos.x, vp_size.x - tip_size.x - 8)
	tip_pos.y = minf(tip_pos.y, vp_size.y - tip_size.y - 8)
	_ship_hover_panel.position = tip_pos


func _apply_hover_effect(node: Node, enter: bool) -> void:
	if not node or not is_instance_valid(node):
		return
	if node is Node3D:
		var n3d = node as Node3D
		if enter:
			n3d.scale = Vector3.ONE * HOVER_SCALE
		else:
			n3d.scale = Vector3.ONE


func _get_ship_hover_text(ship: Node) -> String:
	var name_line: String = ship.name
	if not ship.has_meta("length"):
		return name_line
	var length: float = ship.get_meta("length")
	var beam: float = ship.get_meta("beam")
	var lasterom: int = ship.get_meta("lasterom")
	var oar_pairs: int = ship.get_meta("oar_pairs")
	var total_crew: int = ship.get_meta("total_crew")
	var mast_height_m: float = length * 0.48
	var type_name: String = ship.get_meta("ship_type") if ship.has_meta("ship_type") else ShipGenerator.get_ship_type_name(length)
	var lines: Array[String] = [
		" ~ %s ~ " % name_line,
		"",
		"Type:      %s" % type_name,
		"Lengde:    %.1f m   Bredde: %.1f m" % [length, beam],
		"Lasterom:  %d      Årepar: %d" % [lasterom, oar_pairs],
		"Mannskap:  %d      Mast:   %.1f m" % [total_crew, mast_height_m],
	]
	# Cargo info from the unit dictionary
	var unit := _find_unit_for_ship(ship)
	if not unit.is_empty():
		var cargo: Dictionary = unit.get("cargo", {})
		var home_idx: int = unit.get("home_player_index", -1)
		var home_name: String = GameState._ai_player_name(home_idx) if home_idx >= 0 else "?"
		lines.append("")
		lines.append("Høvding:   '%s'" % home_name)
		if not cargo.is_empty():
			var cargo_parts: Array[String] = []
			for rid in cargo:
				cargo_parts.append("%d %s" % [cargo[rid], rid])
			lines.append("Last:      %s" % ", ".join(cargo_parts))
		else:
			lines.append("Last:      (tom)")
		if unit.get("returning", false):
			lines.append("Status:    → returnerer hjem")
		elif unit.has("event"):
			lines.append("Status:    ⚓ venter på hendelse")
	return "\n".join(lines)


func _find_unit_for_ship(ship: Node) -> Dictionary:
	for ai in GameState.ai_players:
		for u in ai.get("units", []):
			if u.get("node") == ship:
				return u
	return {}


func _get_langhus_hover_text(node: Node) -> String:
	# Find which player owns this langhus (player_index meta set in _create_langhus_marker)
	var player_idx: int = node.get_meta("player_index", -1)
	if player_idx < 0 and node.name.begins_with("LanghusMarkerAI_"):
		var suffix: String = node.name.trim_prefix("LanghusMarkerAI_")
		if suffix.is_valid_int():
			player_idx = int(suffix)
	# Fallback: search by node position proximity to settlements
	if player_idx < 0 and node is Node3D and world_grid:
		var node_xz := Vector2((node as Node3D).global_position.x, (node as Node3D).global_position.z)
		var best_dist := 999.0
		for i in GameSession.players.size():
			var spos: Vector2i = world_grid.get_settlement_tile(i)
			if spos.x < 0:
				continue
			var tile_size: float = world_grid.TILE_SIZE
			var sxz := Vector2((spos.x + 0.5) * tile_size, (spos.y + 0.5) * tile_size)
			var d := node_xz.distance_to(sxz)
			if d < best_dist:
				best_dist = d
				player_idx = i
	var player_name: String
	var player_id: String = ""
	if player_idx >= 0 and player_idx < GameSession.players.size():
		var p = GameSession.players[player_idx]
		player_id = p.id if p else ""
		player_name = p.display_name if p else player_id
	else:
		player_name = "Ukjent"
	var lines: Array[String] = [
		" ~ Langhus ~",
		"",
		"Høvding:   '%s'" % player_name,
	]
	if not player_id.is_empty():
		var pop: int = GameState.get_player_langhus_population(player_id)
		lines.append("Befolkning: %d" % pop)
		var player_data = GameState.get_player(player_id)
		var slots: Dictionary = player_data.active_langhus_slots if player_data else {}
		var slot_names: Array[String] = []
		for sid in slots:
			if slots[sid]:
				slot_names.append(sid.trim_prefix("Slot"))
		lines.append("Aktive slots: %s" % (", ".join(slot_names) if not slot_names.is_empty() else "ingen"))
		# Resources
		var res: Dictionary = player_data.resources if player_data else {}
		var res_parts: Array[String] = []
		for rid in res:
			if res[rid] > 0:
				res_parts.append("%d %s" % [res[rid], rid])
		if not res_parts.is_empty():
			lines.append("")
			lines.append("Lager:")
			for part in res_parts:
				lines.append("  %s" % part)
	return "\n".join(lines)



func _input(event: InputEvent) -> void:
	if loading_screen and is_instance_valid(loading_screen):
		return
	
	if not (event is InputEventKey and event.pressed):
		_handle_mouse_input(event)
		return
	
	var key_event := event as InputEventKey
	
	# SPACE toggles pause (blocked during event modals)
	if key_event.keycode == KEY_SPACE:
		if not (event_modal_instance and is_instance_valid(event_modal_instance)):
			_toggle_pause()
			get_viewport().set_input_as_handled()
		return
	
	# ESC: close modals/overlays in priority order
	if key_event.keycode == KEY_ESCAPE:
		if help_dialog_instance and help_dialog_instance.visible:
			help_dialog_instance.hide()
		elif _ship_first_person_camera and _ship_first_person_camera.camera.current:
			_ship_first_person_camera.exit_camera()
		elif naust_instance and naust_instance.visible:
			close_naust()
		elif langhus_instance and langhus_instance.visible:
			close_langhus()
		get_viewport().set_input_as_handled()
		return
	
	# F1: toggle help overlay
	if key_event.keycode == KEY_F1:
		_toggle_help()
		get_viewport().set_input_as_handled()
		return
	
	# F3: toggle observer log
	if key_event.keycode == KEY_F3:
		_on_log_toggle()
		get_viewport().set_input_as_handled()
		return
	
	# Block other keys when modal overlays are open
	if (langhus_instance and langhus_instance.visible) or (naust_instance and naust_instance.visible) or (event_modal_instance and event_modal_instance.visible):
		return
	
	# Block world keys when in first-person camera (Q/E/R/F handled by camera itself)
	if _ship_first_person_camera and _ship_first_person_camera.camera.current:
		return
	
	match key_event.keycode:
		KEY_ENTER, KEY_KP_ENTER:
			_advance_turn()
			get_viewport().set_input_as_handled()
		KEY_N:
			open_naust()
		KEY_S:
			if key_event.ctrl_pressed:
				save_game()
		KEY_L:
			if langhus_instance:
				close_langhus()
			else:
				open_langhus()
		KEY_T:
			if terrain_renderer:
				terrain_renderer.toggle_grid()
		KEY_G:
			_focus_camera_on_settlement()
		KEY_M:
			_toggle_minimap()
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0:
			var ship_index := (key_event.keycode - KEY_1) if key_event.keycode != KEY_0 else 9
			_enter_ship_by_index(ship_index)
			get_viewport().set_input_as_handled()


func _handle_mouse_input(event: InputEvent) -> void:
	if (langhus_instance and langhus_instance.visible) or (naust_instance and naust_instance.visible) or (event_modal_instance and event_modal_instance.visible):
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if current_hover_clickable and is_instance_valid(current_hover_clickable):
			if naust_marker and current_hover_clickable == naust_marker:
				open_naust()
			elif current_hover_clickable == langhus_marker or (current_hover_clickable is Node and current_hover_clickable.name == "LanghusMarker"):
				open_langhus()
			elif current_hover_clickable.is_in_group("world_ships"):
				print("World: Clicking ship '%s' → entering first-person" % current_hover_clickable.name)
				_enter_ship_first_person(current_hover_clickable as Node3D)
			get_viewport().set_input_as_handled()
			return
		if current_hover_tile != Vector2i(-1, -1):
			_handle_tile_click(current_hover_tile)


func _handle_tile_click(tile_pos: Vector2i) -> void:
	if tile_pos == world_grid.get_human_settlement_tile():
		open_langhus()
		return
	print("Clicked tile: (%d, %d)" % [tile_pos.x, tile_pos.y])


func _enter_ship_first_person(ship: Node3D) -> void:
	if not _ship_first_person_camera:
		push_warning("World: _ship_first_person_camera is null")
		return
	if not ship or not is_instance_valid(ship):
		push_warning("World: ship is invalid")
		return
	print("World: Entering first-person on ship '%s' at %s" % [ship.name, ship.global_position])
	_ship_first_person_camera.enter(ship, _exit_ship_first_person)


func _exit_ship_first_person() -> void:
	var cam_ctrl := get_node_or_null("CameraController") as CameraController
	if cam_ctrl and cam_ctrl.camera:
		cam_ctrl.camera.make_current()
	print("World: Exited first-person camera")


func _enter_ship_by_index(index: int) -> void:
	var ships := get_tree().get_nodes_in_group("world_ships")
	if index < 0 or index >= ships.size():
		return
	var ship := ships[index] as Node3D
	if ship and is_instance_valid(ship):
		print("World: Entering first-person on ship #%d '%s'" % [index + 1, ship.name])
		_enter_ship_first_person(ship)


func _toggle_help() -> void:
	if help_dialog_instance and help_dialog_instance.visible:
		help_dialog_instance.hide()
		return
	_on_help_pressed()


func _focus_camera_on_settlement() -> void:
	var cam_ctrl := get_node_or_null("CameraController") as CameraController
	if cam_ctrl and langhus_marker and is_instance_valid(langhus_marker):
		cam_ctrl.focus_on(langhus_marker.global_position)


func _toggle_minimap() -> void:
	var minimap = get_node_or_null("UI/Minimap")
	if minimap:
		minimap.visible = not minimap.visible


func _on_help_pressed() -> void:
	if help_dialog_instance:
		help_dialog_instance.show()
		help_dialog_instance.popup_centered()
		return
	help_dialog_instance = help_dialog_scene.instantiate() as Window
	$UI.add_child(help_dialog_instance)
	help_dialog_instance.popup_centered()


func open_langhus() -> void:
	if not GameSession.has_human_player():
		return
	if langhus_instance:
		return
	_langhus_opened_once = true
	_update_clickable_hint_visibility()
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
		var en_turn_btn = get_node_or_null("UI/EnTurnBtn") as BaseButton
		if en_turn_btn:
			en_turn_btn.grab_focus()
		print("Langhus closed")


func open_naust() -> void:
	if not GameSession.has_human_player():
		return
	if naust_instance:
		return
	naust_instance = naust_scene.instantiate()
	naust_instance.closed.connect(close_naust)
	$UI.add_child(naust_instance)
	if loading_screen and is_instance_valid(loading_screen) and loading_screen.visible:
		loading_screen.visible = false
		_loading_screen_hidden_for_langhus = true
	print("Naust opened")


func close_naust() -> void:
	if naust_instance:
		naust_instance.queue_free()
		naust_instance = null
		if _loading_screen_hidden_for_langhus and loading_screen and is_instance_valid(loading_screen):
			loading_screen.visible = true
			_loading_screen_hidden_for_langhus = false
		var en_turn_btn = get_node_or_null("UI/EnTurnBtn") as BaseButton
		if en_turn_btn:
			en_turn_btn.grab_focus()
		print("Naust closed")


## Find the first ship at the human player's base with an unresolved event and auto-open its modal.
func _auto_open_pending_event() -> void:
	if event_modal_instance and is_instance_valid(event_modal_instance):
		return
	var goal_tiles := _get_goal_water_tiles()
	for ai in GameState.ai_players:
		for unit in ai.units:
			if unit.get("event") == null or unit.get("event_resolved", false) or unit.get("returning", false):
				continue
			if unit.tile_pos not in goal_tiles:
				continue
			var ev: Dictionary = unit.get("event", {})
			var target_id: String = ev.get("target_player_id", "")
			if target_id != GameState.get_current_human_player_id():
				continue
			var node = unit.get("node")
			if node and is_instance_valid(node):
				open_ship_event_modal(node)
				return


func open_ship_event_modal(ship: Node) -> void:
	if not GameSession.has_human_player():
		return
	if event_modal_instance and is_instance_valid(event_modal_instance):
		return
	var unit = _get_unit_for_ship(ship)
	var ev = unit.get("event")
	if not ev or not (ev is Dictionary) or ev.is_empty():
		return
	ship.set_meta("event_modal_opened_once", true)
	_update_clickable_hint_visibility()
	_event_modal_is_no_food = false
	_set_event_pause(true)
	event_modal_instance = event_modal_scene.instantiate()
	event_modal_instance.closed.connect(close_ship_event_modal)
	event_modal_instance.yes_pressed.connect(_on_ship_event_yes.bind(ship))
	event_modal_instance.no_pressed.connect(_on_ship_event_no.bind(ship))
	$UI.add_child(event_modal_instance)
	event_modal_instance.set_title(ev.get("title", ""))
	event_modal_instance.set_body(ev.get("body", ""))
	event_modal_instance.set_event_type(ev.get("type", "Trade"))


func close_ship_event_modal() -> void:
	var was_no_food: bool = _event_modal_is_no_food
	if event_modal_instance:
		event_modal_instance.queue_free()
		event_modal_instance = null
		_event_modal_is_no_food = false
		var en_turn_btn = get_node_or_null("UI/EnTurnBtn") as BaseButton
		if en_turn_btn:
			en_turn_btn.grab_focus()
	if was_no_food and _pending_game_over_reason != "":
		_show_game_over_dialog(_pending_game_over_reason)
		_pending_game_over_reason = ""
		return
	# Check for more pending events; if none, unpause
	if GameSession.has_human_player():
		_auto_open_pending_event()
	if not (event_modal_instance and is_instance_valid(event_modal_instance)):
		_set_event_pause(false)


## Pause/unpause for event modals — stops the timer but does NOT show "Paused" text.
func _set_event_pause(paused: bool) -> void:
	_game_paused = paused
	if _auto_tick_timer and is_instance_valid(_auto_tick_timer):
		if paused:
			_auto_tick_timer.stop()
		else:
			_auto_tick_timer.start()


func _on_ship_event_yes(ship: Node) -> void:
	var unit = _get_unit_for_ship(ship)
	if not unit.is_empty():
		var player_id: String = GameState.get_current_human_player_id()
		GameState.perform_action(player_id, "resolve_event", {"unit": unit, "choice": "yes"})
	close_ship_event_modal()
	# After event resolved: show oars, turn toward map edge, set exit_tile so next turn ship navigates out and despawns
	_ship_event_choose_exit(ship)


func _on_ship_event_no(ship: Node) -> void:
	var unit = _get_unit_for_ship(ship)
	if not unit.is_empty():
		var player_id: String = GameState.get_current_human_player_id()
		GameState.perform_action(player_id, "resolve_event", {"unit": unit, "choice": "no"})
	close_ship_event_modal()
	# After event resolved: show oars, turn toward map edge, set exit_tile so next turn ship navigates out and despawns
	_ship_event_choose_exit(ship)


func _on_event_no_food(event_dict: Dictionary) -> void:
	if event_modal_instance and is_instance_valid(event_modal_instance):
		return
	_event_modal_is_no_food = true
	_set_event_pause(true)
	event_modal_instance = event_modal_scene.instantiate()
	event_modal_instance.closed.connect(close_ship_event_modal)
	event_modal_instance.yes_pressed.connect(close_ship_event_modal)
	event_modal_instance.no_pressed.connect(close_ship_event_modal)
	$UI.add_child(event_modal_instance)
	event_modal_instance.set_title(event_dict.get("title", "Mangler mat"))
	event_modal_instance.set_body(event_dict.get("body", ""))
	event_modal_instance.set_event_type(event_dict.get("type", "GameOverNoFood"))


func _on_game_over(reason: String) -> void:
	_pending_game_over_reason = reason
	if not (event_modal_instance and is_instance_valid(event_modal_instance)):
		_show_game_over_dialog(reason)
		_pending_game_over_reason = ""


func _show_game_over_dialog(reason: String) -> void:
	var dialog := AcceptDialog.new()
	dialog.dialog_text = reason
	dialog.title = "Game over"
	dialog.confirmed.connect(func(): get_tree().change_scene_to_file("res://start_screen/start_screen.tscn"))
	dialog.close_requested.connect(func(): get_tree().change_scene_to_file("res://start_screen/start_screen.tscn"))
	var ui: CanvasLayer = get_node_or_null("UI") as CanvasLayer
	if ui:
		ui.add_child(dialog)
	else:
		add_child(dialog)
	dialog.popup_centered()


func _ship_event_choose_exit(ship: Node) -> void:
	var unit = _get_unit_for_ship(ship)
	if unit.is_empty():
		return
	# Mark ship as returning to its home settlement instead of exiting the map
	unit["returning"] = true
	unit.erase("exit_tile")
	# Work out a rough heading toward the home settlement for the turn animation
	var ship_node := ship as Node3D
	if not ship_node or not world_grid:
		return
	var home_idx: int = unit.get("home_player_index", -1)
	var home_tile: Vector2i = world_grid.get_settlement_tile(home_idx) if home_idx >= 0 else Vector2i(-1, -1)
	var target_pos := _tile_to_world_position(home_tile) if home_tile.x >= 0 else _tile_to_world_position(unit.tile_pos)
	var from_pos := _tile_to_world_position(unit.tile_pos)
	var direction := Vector3(target_pos.x - from_pos.x, 0.0, target_pos.z - from_pos.z)
	if direction.length_squared() < 0.01:
		_set_ship_oars_sail_visible(ship_node, false)
		return
	var target_rotation_y := atan2(-direction.z, direction.x)
	if ship_node in _ship_movement_tweens:
		var t = _ship_movement_tweens[ship_node]
		if t and is_instance_valid(t):
			t.kill()
		_ship_movement_tweens.erase(ship_node)
	var current_rotation := ship_node.rotation.y
	var rotation_diff := fmod(target_rotation_y - current_rotation + PI, TAU) - PI
	var tween := create_tween()
	_ship_movement_tweens[ship_node] = tween
	tween.tween_property(ship_node, "rotation:y", current_rotation + rotation_diff, SHIP_TURN_DURATION)
	tween.tween_callback(_snap_ship_heading.bind(ship_node, target_rotation_y))
	tween.finished.connect(_on_ship_turn_to_exit_finished.bind(ship_node))
	_set_ship_oars_sail_visible(ship_node, false)


func _on_ship_turn_to_exit_finished(ship_node: Node3D) -> void:
	if ship_node in _ship_movement_tweens:
		_ship_movement_tweens.erase(ship_node)


func _get_unit_for_ship(ship_node: Node) -> Dictionary:
	for ai in GameState.ai_players:
		for unit in ai.units:
			if unit.get("node") == ship_node:
				return unit
	return {}


func _on_ship_exited(unit: Dictionary) -> void:
	# Deliver cargo to home player's stock before despawning
	var cargo: Dictionary = unit.get("cargo", {})
	var home_idx: int = unit.get("home_player_index", -1)
	if not cargo.is_empty() and home_idx >= 0 and home_idx < GameSession.players.size():
		var pl = GameSession.players[home_idx]
		var player_id: String = pl.id if pl else ""
		if not player_id.is_empty():
			var parts: Array[String] = []
			for rid in cargo:
				var qty: int = cargo[rid]
				if qty > 0:
					GameState.add_player_resource(player_id, rid, qty)
					parts.append("%d %s" % [qty, rid])
			if not parts.is_empty():
				ObserverLog.log("  [Hjemkomst] '%s' losser last: %s" % [GameState._ai_player_name(home_idx), ", ".join(parts)])
	var node = unit.get("node")
	if node and is_instance_valid(node):
		if node in _ship_movement_tweens:
			var t = _ship_movement_tweens[node]
			if t and is_instance_valid(t):
				t.kill()
			_ship_movement_tweens.erase(node)
		GameState.remove_ai_unit(unit)
		node.queue_free()


func new_game() -> void:
	print("World: Starting new game...")
	_spawn_initial_ship = true
	_langhus_opened_once = false
	GameState.tick_count = 0
	GameState.season = 1  # Start in spring (Vår)
	ShipNameGenerator.reset()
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


func _on_save_and_exit() -> void:
	save_game()
	get_tree().change_scene_to_file("res://start_screen/start_screen.tscn")


func _load_saved_game() -> void:
	_spawn_initial_ship = false
	var save_path: String = GameState.pending_save_file
	GameState.pending_save_file = ""
	var save_data = SaveSystem.load_game(save_path)
	if save_data.is_empty():
		push_warning("World: No save data, generating new world")
		GameSession.start_new_game(world_grid)
		return
	_update_loading(30, "Gjenoppretter verden...")
	await get_tree().process_frame
	SaveSystem.apply_world_data(world_grid, save_data)
	GameState.pending_load_ai_observation = false
	_update_loading(50, "Gjenoppretter spilltilstand...")
	await get_tree().process_frame
	SaveSystem.apply_game_state(save_data)
	# terrain_generated is already emitted inside apply_world_data → setup_for_custom_world


## Only call when starting a new game. AI ships that have spawned persist for the rest of the session.
func _clear_ships() -> void:
	GameState.clear_ai_players()
	for child in get_children():
		if child.is_in_group("world_ships"):
			if child in _ship_movement_tweens:
				var t = _ship_movement_tweens[child]
				if t and is_instance_valid(t):
					t.kill()
				_ship_movement_tweens.erase(child)
			child.queue_free()


## AI-only mode: spawn medium+ ships for some AI players at game start (no resource cost).
func _spawn_initial_ai_ships() -> void:
	var count: int = GameSession.players.size()
	if count == 0:
		return
	var num_with_ships: int = maxi(1, count / 2)
	var indices: Array[int] = []
	for i in count:
		indices.append(i)
	indices.shuffle()
	for i in range(mini(num_with_ships, indices.size())):
		var home_idx: int = indices[i]
		var rom: int = randi_range(4, 6)
		GameState.request_ship_spawn.emit(home_idx, rom, {})


func _on_request_ship_spawn(home_idx: int, rom: int, color_overrides: Dictionary) -> void:
	if not world_grid:
		print("  -> No ship spawned (no world grid).")
		return
	var occupied = GameState.get_occupied_tile_positions()
	var water_tiles := world_grid.get_water_tiles_near_settlement(home_idx, 1.0, 4.0, occupied)
	if water_tiles.is_empty():
		print("  -> No ship spawned (no water tiles near AI settlement %d)." % home_idx)
		return
	var tile_pos: Vector2i = water_tiles[randi() % water_tiles.size()]
	# Random propulsion: either sail or oars
	var use_sail: bool = true
	var flag_color: Color
	if color_overrides.has("flag"):
		flag_color = ShipMaterials.TOP_STRAKE_COLORS[int(color_overrides["flag"]) % ShipMaterials.TOP_STRAKE_COLORS.size()]
	elif color_overrides.has("stem_ornament"):
		flag_color = ShipMaterials.TOP_STRAKE_COLORS[int(color_overrides["stem_ornament"]) % ShipMaterials.TOP_STRAKE_COLORS.size()]
	else:
		var pl = GameSession.players[home_idx]
		flag_color = ShipMaterials.TOP_STRAKE_COLORS[pl.color_index % 12] if pl else ShipMaterials.get_random_top_strake_color()
	var ship = ShipGenerator.create_ship_from_rom(rom, false, use_sail, not use_sail, 7, flag_color)
	var custom_name: String = str(color_overrides.get("ship_name", "")).strip_edges()
	if not custom_name.is_empty():
		ship.name = custom_name
		ShipNameGenerator.use_name(custom_name)
	else:
		ship.name = ShipNameGenerator.get_unique_name()
	ship.set_meta("rib_count", rom * 2)
	ship.set_script(preload("res://game_rendering/ship/ship_motion.gd") as GDScript)
	_position_ship_at_tile(ship, tile_pos)
	add_child(ship)
	ship.add_to_group("world_ships")
	WaterRenderer.tag_ship_for_reflection(ship)
	if color_overrides.is_empty():
		_apply_ship_colors(ship, home_idx)
	else:
		# Store overrides for ship_motion to apply in _ready (ship applies own colors when fully in tree)
		ship.set_meta("color_overrides", color_overrides)
	var dims = ShipGenerator.get_ship_dimensions_from_rom(rom)
	# Store design data for hover tooltip (same as ship_test infoboks)
	ship.set_meta("rom", rom)
	ship.set_meta("length", dims.length)
	ship.set_meta("beam", dims.beam)
	ship.set_meta("lasterom", dims.lasterom)
	ship.set_meta("oar_pairs", dims.oar_pairs)
	ship.set_meta("total_crew", dims.total_crew)
	ship.set_meta("ship_type", ShipGenerator.get_ship_type_name(dims.length))
	ship.set_meta("propulsion_sail", use_sail)
	var box_size = Vector3(dims.length, dims.beam * 1.5, dims.beam * 1.5)
	_add_clickable_area(ship, box_size)
	var ship_hint = _create_clickable_hint_label()
	ship_hint.position = Vector3(0, dims.beam * 1.2, 0)  # Above ship
	ship_hint.visible = false  # Visibility driven by _update_clickable_hint_visibility()
	ship.add_child(ship_hint)
	# Pick target: whoever values our cargo highest (we load our surplus = low value for us).
	var capacity: int = maxi(1, rom * 10)
	var cargo_rid: String = GameState.get_cargo_resource_for_trade(home_idx, capacity)
	var all_indices: Array[int] = []
	for i in GameSession.players.size():
		if i != home_idx:
			all_indices.append(i)
	var target_idx: int = home_idx
	if all_indices.is_empty():
		pass
	elif cargo_rid.is_empty():
		target_idx = all_indices[randi() % all_indices.size()]
	else:
		var best_value: float = -INF
		for i in all_indices:
			var pl = GameSession.players[i]
			var pid: String = pl.id if pl else ""
			if pid.is_empty():
				continue
			var v: float = PlayerValueModel.get_buy_value(pid, cargo_rid)
			if v > best_value:
				best_value = v
				target_idx = i
	GameState.register_ai_player_with_unit(ship, tile_pos, home_idx, target_idx)
	var prop_str: String = "seil" if use_sail else "årer"
	var chieftain: String = GameState._ai_player_name(home_idx)
	var target_name: String = GameState._ai_player_name(target_idx)
	var cargo_str: String = ""
	if not cargo_rid.is_empty():
		var rt = Resources.get_by_id(cargo_rid)
		cargo_str = " med %s" % [rt.name if rt else cargo_rid]
	ObserverLog.log("  -> Skip '%s' (%s) spawnet ved (%d,%d) · høvding '%s' → mål '%s'%s" % [ship.name, prop_str, tile_pos.x, tile_pos.y, chieftain, target_name, cargo_str])


## Spawn an outside (homeless) ship at a random deep-sea edge tile, heading for target settlement.
func _on_request_outside_ship_spawn(target_idx: int, rom: int) -> void:
	if not world_grid:
		return
	var occupied := GameState.get_occupied_tile_positions()
	var spawn_tile: Vector2i = world_grid.get_random_edge_deep_sea_tile(occupied)
	if spawn_tile.x < 0:
		ObserverLog.log("  [Fremmed] Ingen ledig kant-flise — fremmed skip avlyst")
		return
	var flag_color: Color = ShipMaterials.get_random_top_strake_color()
	var ship := ShipGenerator.create_ship_from_rom(rom, false, true, false, 7, flag_color)
	_apply_ship_colors(ship, -1)  # Outside ship: random colors
	ship.name = ShipNameGenerator.get_unique_name()
	ship.set_meta("rib_count", rom * 2)
	ship.set_script(preload("res://game_rendering/ship/ship_motion.gd") as GDScript)
	_position_ship_at_tile(ship, spawn_tile)
	add_child(ship)
	ship.add_to_group("world_ships")
	WaterRenderer.tag_ship_for_reflection(ship)
	var dims := ShipGenerator.get_ship_dimensions_from_rom(rom)
	ship.set_meta("rom", rom)
	ship.set_meta("length", dims.length)
	ship.set_meta("beam", dims.beam)
	ship.set_meta("lasterom", dims.lasterom)
	ship.set_meta("oar_pairs", dims.oar_pairs)
	ship.set_meta("total_crew", dims.total_crew)
	ship.set_meta("ship_type", ShipGenerator.get_ship_type_name(dims.length))
	ship.set_meta("propulsion_sail", true)
	var box_size := Vector3(dims.length, dims.beam * 1.5, dims.beam * 1.5)
	_add_clickable_area(ship, box_size)
	var ship_hint := _create_clickable_hint_label()
	ship_hint.position = Vector3(0, dims.beam * 1.2, 0)
	ship_hint.visible = false
	ship.add_child(ship_hint)
	GameState.register_outside_ship(ship, spawn_tile, target_idx)
	var pl = GameSession.players[target_idx] if target_idx < GameSession.players.size() else null
	var target_name: String = pl.display_name if pl else "?"
	ObserverLog.log("  -> Fremmed skip '%s' spawnet ved kanten (%d,%d) → mål '%s'" % [ship.name, spawn_tile.x, spawn_tile.y, target_name])


## Returns indices into GameSession.players for AI players that have no ship currently at sea.
func _get_ai_players_without_active_ships() -> Array[int]:
	# Collect home_player_index values for all ships currently at sea
	var active_home_indices: Array[int] = []
	for ai in GameState.ai_players:
		for unit in ai.units:
			var idx: int = unit.get("home_player_index", -1)
			if idx >= 0 and idx not in active_home_indices:
				active_home_indices.append(idx)
	# Return AI (non-human) settlement indices not in that set
	var result: Array[int] = []
	for i in range(GameSession.players.size()):
		var pl = GameSession.players[i]
		if pl and pl.is_human:
			continue
		if i not in active_home_indices:
			result.append(i)
	return result


func _on_unit_moved(unit: Dictionary, old_tile_pos: Vector2i, new_tile_pos: Vector2i) -> void:
	var node = unit.get("node")
	if not node or not is_instance_valid(node):
		return
	
	# Signal sends (old_tile_pos, new_tile_pos). Ship moves from old to new.
	var from_pos = _tile_to_world_position(old_tile_pos)
	var to_pos = _tile_to_world_position(new_tile_pos)
	_animate_ship_movement(node as Node3D, from_pos, to_pos, 7.0)


func _tile_to_world_position(tile_pos: Vector2i) -> Vector3:
	var tile_size = world_grid.TILE_SIZE
	var center_x = (tile_pos.x + 0.5) * tile_size
	var center_z = (tile_pos.y + 0.5) * tile_size
	var y := 0.0
	if terrain_renderer and terrain_renderer.has_method("get_water_height_at"):
		y = terrain_renderer.get_water_height_at(center_x, center_z)
	return Vector3(center_x, y, center_z)


func _position_ship_at_tile(ship_node: Node3D, tile_pos: Vector2i) -> void:
	ship_node.position = _tile_to_world_position(tile_pos)


## Animate ship movement: first turn to face movement direction (~2 s), then move straight to destination.
## Ship does not spin while moving; it stops in the same heading it sailed.
const SHIP_TURN_DURATION := 2.0
const SHIP_MOVE_DURATION := 5.0

func _animate_ship_movement(ship: Node3D, from_pos: Vector3, to_pos: Vector3, _duration: float = 7.0) -> void:
	if not ship or not is_instance_valid(ship):
		return
	
	var direction = (to_pos - from_pos)
	var distance = direction.length()
	if distance < 0.01:
		return
	
	# Kill any existing movement tween on this ship (prevents position conflicts if turn advanced quickly)
	if ship in _ship_movement_tweens:
		var old_tween = _ship_movement_tweens[ship]
		if old_tween and is_instance_valid(old_tween):
			old_tween.kill()
		_ship_movement_tweens.erase(ship)
	
	direction = direction.normalized()
	# Ship mesh: Bow = +X (ship_curve_data.gd). Godot Y-up: +X right, +Z back; rotation.y gives +X = (cos θ, 0, -sin θ).
	# So we need θ = atan2(-direction.z, direction.x) so +X points at (dx, dz). Works for all 360° including diagonals.
	var target_rotation_y = atan2(-direction.z, direction.x)
	
	# Snap ship to start position first
	ship.position = from_pos
	
	# Stern wake (kjølvann) only when moving forward, not during turn-in-place
	var current_rotation = ship.rotation.y
	var rotation_diff = fmod(target_rotation_y - current_rotation + PI, TAU) - PI
	var final_rotation_y = current_rotation + rotation_diff
	
	var tween = create_tween()
	_ship_movement_tweens[ship] = tween
	# Phase 1: turn in place to face movement direction (no wake)
	tween.tween_property(ship, "rotation:y", final_rotation_y, SHIP_TURN_DURATION)
	tween.tween_callback(_snap_ship_heading.bind(ship, target_rotation_y))
	# Set sail/oar/yard state based on heading relative to wind
	tween.tween_callback(_apply_sailing_state.bind(ship, target_rotation_y))
	tween.tween_callback(_show_ship_stern_wake.bind(ship))
	# Phase 2: move straight forward (only XZ so ShipMotion can keep Y on water surface)
	tween.tween_method(_set_ship_position_xz.bind(ship), from_pos, to_pos, SHIP_MOVE_DURATION)
	
	tween.finished.connect(_on_ship_movement_finished.bind(ship))


func _set_ship_position_xz(lerped_pos: Vector3, ship_node: Node3D) -> void:
	if is_instance_valid(ship_node):
		ship_node.position.x = lerped_pos.x
		ship_node.position.z = lerped_pos.z


func _show_ship_stern_wake(_ship: Node3D) -> void:
	pass


func _apply_sailing_state(ship: Node3D, heading_y: float) -> void:
	if is_instance_valid(ship):
		ShipSailingController.update_sailing_state(ship, heading_y)


func _snap_ship_heading(ship: Node3D, heading_y: float) -> void:
	if is_instance_valid(ship):
		ship.rotation.y = heading_y


func _on_ship_movement_finished(ship: Node3D) -> void:
	if ship in _ship_movement_tweens:
		_ship_movement_tweens.erase(ship)


## True if the ship node is an AI unit that has arrived (tile_pos in goal water tiles).
func _is_ship_at_goal(ship_node: Node) -> bool:
	var goal_tiles = _get_goal_water_tiles()
	for ai in GameState.ai_players:
		for unit in ai.units:
			if unit.get("node") == ship_node:
				return unit.tile_pos in goal_tiles
	return false


## True if the ship has an unresolved event (can open event modal).
func _ship_has_unresolved_event(ship_node: Node) -> bool:
	var unit = _get_unit_for_ship(ship_node)
	if unit.is_empty():
		return false
	return unit.get("event") != null and not unit.get("event_resolved", false)


## Water tiles near the human player's settlement. Ships at these tiles have "arrived" and hide oars/sail.
func _get_goal_water_tiles() -> Array:
	if not world_grid or not world_grid.has_method("get_human_settlement_tile") or not world_grid.has_method("get_water_tiles_in_radius"):
		return []
	var langhus_tile: Vector2i = world_grid.get_human_settlement_tile()
	return world_grid.get_water_tiles_in_radius(langhus_tile, 1.0, 5.0, [])


## Set oars, sail, and yard angle based on heading relative to wind, or idle when at_goal.
func _set_ship_oars_sail_visible(ship: Node3D, at_goal: bool) -> void:
	if not ship or not is_instance_valid(ship):
		return
	if at_goal:
		ShipSailingController.set_idle(ship)
	else:
		ShipSailingController.update_sailing_state(ship, ship.rotation.y)


## After each turn, hide oars and sail on ships that are at goal (water near langhus); show on others.
## Ships that are returning home are still underway, so always show oars/sail for them.
func _update_ships_arrival_visibility() -> void:
	var goal_tiles = _get_goal_water_tiles()
	for ai in GameState.ai_players:
		for unit in ai.units:
			var node = unit.get("node")
			if not node or not is_instance_valid(node):
				continue
			var at_goal: bool = (unit.tile_pos in goal_tiles) and not unit.get("returning", false)
			_set_ship_oars_sail_visible(node as Node3D, at_goal)


## Apply player color to hull (bordgang, stavn). Flag color is set at ship creation.
## player_color_index: -1 = random (outside ships), else player index for color.
func _apply_ship_colors(ship: Node3D, player_color_index: int) -> void:
	var hull = ship.get_node_or_null("Hull")
	if not hull:
		return
	var mesh_instance = hull.get_node_or_null("UnifiedHull") as MeshInstance3D
	if not mesh_instance:
		return
	var color: Color
	if player_color_index >= 0 and player_color_index < GameSession.players.size():
		var pl = GameSession.players[player_color_index]
		color = ShipMaterials.TOP_STRAKE_COLORS[pl.color_index % 12] if pl else ShipMaterials.get_random_top_strake_color()
	else:
		color = ShipMaterials.get_random_top_strake_color()
	mesh_instance.set_surface_override_material(2, ShipMaterials.top_strake_paint(color))
	mesh_instance.set_surface_override_material(4, ShipMaterials.top_strake_paint(color))


## Apply hull, sail, and flag colors from naust UI overrides.
## overrides: "top_strake", "stem_ornament", "sail_1", "sail_2", "flag" (int 0-11)
func _apply_ship_colors_from_overrides(ship: Node3D, overrides: Dictionary) -> void:
	var hull_node = ship.get_node_or_null("Hull")
	var hull = hull_node.get_node_or_null("UnifiedHull") as MeshInstance3D if hull_node else null
	if hull:
		if overrides.has("top_strake"):
			var c: Color = ShipMaterials.TOP_STRAKE_COLORS[int(overrides["top_strake"]) % ShipMaterials.TOP_STRAKE_COLORS.size()]
			hull.set_surface_override_material(2, ShipMaterials.top_strake_paint(c))
		if overrides.has("stem_ornament"):
			var c: Color = ShipMaterials.TOP_STRAKE_COLORS[int(overrides["stem_ornament"]) % ShipMaterials.TOP_STRAKE_COLORS.size()]
			hull.set_surface_override_material(4, ShipMaterials.top_strake_paint(c))
	var mast_rigging = ship.find_child("MastAndRigging", true, false)
	if mast_rigging:
		if overrides.has("sail_1") and overrides.has("sail_2"):
			var sail_node = mast_rigging.find_child("Sail", true, false)
			if sail_node is MeshInstance3D:
				var color1: Color = ShipMaterials.TOP_STRAKE_COLORS[int(overrides["sail_1"]) % ShipMaterials.TOP_STRAKE_COLORS.size()]
				var color2: Color = ShipMaterials.TOP_STRAKE_COLORS[int(overrides["sail_2"]) % ShipMaterials.TOP_STRAKE_COLORS.size()]
				var mat1 := ShipMaterials.sail_colored(color1)
				var mat2 := ShipMaterials.sail_colored(color2)
				(sail_node as MeshInstance3D).set_surface_override_material(0, mat1)
				(sail_node as MeshInstance3D).set_surface_override_material(1, mat2)
				(sail_node as MeshInstance3D).set_surface_override_material(2, mat1)
				(sail_node as MeshInstance3D).set_surface_override_material(3, mat2)
		if overrides.has("flag"):
			var flag_node = mast_rigging.find_child("Flag", true, false)
			if flag_node is MeshInstance3D:
				var flag_color: Color = ShipMaterials.TOP_STRAKE_COLORS[int(overrides["flag"]) % ShipMaterials.TOP_STRAKE_COLORS.size()]
				(flag_node as MeshInstance3D).material_override = ShipMaterials.sail_colored(flag_color)
