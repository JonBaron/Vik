extends "res://game_rendering/ui/common/game_modal_overlay.gd"
## Naust (boathouse) UI overlay. Ship size selection, resource display, build ship button.
## Builds ships through GameState.perform_action, the same command the AI uses.

const BuildingConstants = preload("res://game_engine/buildings/building_constants.gd")
const Resources = preload("res://game_engine/economy/resources.gd")
const ShipGenerator = preload("res://game_rendering/ship/ship_generator.gd")
const ShipMaterials = preload("res://game_rendering/ship/ship_materials.gd")
const ShipNameGenerator = preload("res://game_engine/ship/ship_name_generator.gd")
const COLOR_BUTTON_STYLE_BASE = preload("res://game_rendering/ui/naust/color_button_style_base.tres")

const SHIP_RESOURCES: Array[String] = ["planks", "iron", "ship_parts", "cloth"]
const ROM_MIN: int = 2
const ROM_MAX: int = 8

@onready var _modal_rect: Control = $CenterContainer
@onready var _resources_bar: VBoxContainer = $CenterContainer/MainPanel/ResourcesBar/ResourcesRow
@onready var _info_label: Label = $CenterContainer/MainPanel/ShipInfoPanel/InfoLabel
@onready var _size_minus_btn: Button = $CenterContainer/MainPanel/ShipSizePanel/SizeMinusBtn
@onready var _size_plus_btn: Button = $CenterContainer/MainPanel/ShipSizePanel/SizePlusBtn
@onready var _size_label: Label = $CenterContainer/MainPanel/ShipSizePanel/SizeLabel
@onready var _ship_name_edit: LineEdit = $CenterContainer/MainPanel/BuildShipRow/ShipNameEdit
@onready var _random_name_btn: Button = $CenterContainer/MainPanel/BuildShipRow/RandomNameBtn
@onready var _build_btn: Button = $CenterContainer/MainPanel/BuildShipRow/BuildShipBtn
@onready var _preview_container: SubViewportContainer = $CenterContainer/MainPanel/ShipPreviewContainer
@onready var _preview_viewport: SubViewport = $CenterContainer/MainPanel/ShipPreviewContainer/SubViewport
@onready var _seil_stripe1_btn: Button = $CenterContainer/MainPanel/ColorOptionsPanel/SeilStripe1Btn
@onready var _seil_stripe2_btn: Button = $CenterContainer/MainPanel/ColorOptionsPanel/SeilStripe2Btn
@onready var _bordgang_btn: Button = $CenterContainer/MainPanel/ColorOptionsPanel/BordgangBtn
@onready var _stavn_btn: Button = $CenterContainer/MainPanel/ColorOptionsPanel/StavnBtn

var _selected_rom: int = 2
var _sail_color_1_index: int = 0
var _sail_color_2_index: int = 0
var _top_strake_color_index: int = 0
var _stem_ornament_color_index: int = 0
var _preview_ship: Node3D = null
var _preview_camera: Camera3D = null
var _preview_sun: DirectionalLight3D = null
var _preview_azimuth_deg: float = 80.0
var _preview_pitch_deg: float = 15.0
var _preview_dragging: bool = false


func _ready() -> void:
	super._ready()
	gui_input.connect(_on_root_gui_input)
	GameState.resources_changed.connect(_update_display)
	_size_minus_btn.pressed.connect(_on_size_minus)
	_size_plus_btn.pressed.connect(_on_size_plus)
	_seil_stripe1_btn.pressed.connect(_on_sail_stripe1_cycle)
	_seil_stripe2_btn.pressed.connect(_on_sail_stripe2_cycle)
	_bordgang_btn.pressed.connect(_on_bordgang_cycle)
	_stavn_btn.pressed.connect(_on_stavn_cycle)
	_build_btn.pressed.connect(_on_build_ship)
	_random_name_btn.pressed.connect(_on_random_name)
	_preview_container.gui_input.connect(_on_preview_gui_input)
	_preview_container.mouse_default_cursor_shape = Control.CURSOR_DRAG
	call_deferred("_load_colors_from_player")
	call_deferred("_update_display")
	call_deferred("_apply_color_buttons")
	call_deferred("_setup_ship_preview")
	call_deferred("_prefill_ship_name")


func _prefill_ship_name() -> void:
	if is_instance_valid(_ship_name_edit):
		_ship_name_edit.text = ShipNameGenerator.get_suggested_name()


func _on_random_name() -> void:
	if is_instance_valid(_ship_name_edit):
		_ship_name_edit.text = ShipNameGenerator.get_suggested_name()


func _on_root_gui_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if not is_instance_valid(_modal_rect) or not _modal_rect.is_inside_tree():
		return
	var r: Rect2 = _modal_rect.get_global_rect()
	if not r.has_point(event.global_position):
		closed.emit()
		get_viewport().set_input_as_handled()


func _input(event: InputEvent) -> void:
	super._input(event)
	if _preview_dragging and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_preview_dragging = false


func _save_rom_to_player() -> void:
	var p = GameState.get_player(GameState.get_current_human_player_id())
	if p:
		p.naust_preferred_rom = _selected_rom
		for pl in GameSession.players:
			if pl and pl.is_human:
				pl.naust_preferred_rom = _selected_rom
				break


func _on_size_minus() -> void:
	_selected_rom = maxi(ROM_MIN, _selected_rom - 1)
	_save_rom_to_player()
	_update_display()
	_rebuild_preview_ship()


func _on_size_plus() -> void:
	_selected_rom = mini(ROM_MAX, _selected_rom + 1)
	_save_rom_to_player()
	_update_display()
	_rebuild_preview_ship()


func _load_colors_from_player() -> void:
	var p = GameState.get_player(GameState.get_current_human_player_id())
	if p:
		_sail_color_1_index = p.sail_color_1 % ShipMaterials.TOP_STRAKE_COLORS.size()
		_sail_color_2_index = p.sail_color_2 % ShipMaterials.TOP_STRAKE_COLORS.size()
		_top_strake_color_index = p.top_strake_color % ShipMaterials.TOP_STRAKE_COLORS.size()
		_stem_ornament_color_index = p.stem_ornament_color % ShipMaterials.TOP_STRAKE_COLORS.size()
		_selected_rom = clampi(p.naust_preferred_rom, ROM_MIN, ROM_MAX)


func _save_colors_to_player() -> void:
	var p = GameState.get_player(GameState.get_current_human_player_id())
	if p:
		p.sail_color_1 = _sail_color_1_index
		p.sail_color_2 = _sail_color_2_index
		p.top_strake_color = _top_strake_color_index
		p.stem_ornament_color = _stem_ornament_color_index
		# Sync to GameSession human (may be same or different object)
		for pl in GameSession.players:
			if pl and pl.is_human:
				pl.sail_color_1 = _sail_color_1_index
				pl.sail_color_2 = _sail_color_2_index
				pl.top_strake_color = _top_strake_color_index
				pl.stem_ornament_color = _stem_ornament_color_index
				break


func _on_sail_stripe1_cycle() -> void:
	_sail_color_1_index = (_sail_color_1_index + 1) % ShipMaterials.TOP_STRAKE_COLORS.size()
	_save_colors_to_player()
	_apply_color_buttons()
	_apply_preview_colors()


func _on_sail_stripe2_cycle() -> void:
	_sail_color_2_index = (_sail_color_2_index + 1) % ShipMaterials.TOP_STRAKE_COLORS.size()
	_save_colors_to_player()
	_apply_color_buttons()
	_apply_preview_colors()


func _on_bordgang_cycle() -> void:
	_top_strake_color_index = (_top_strake_color_index + 1) % ShipMaterials.TOP_STRAKE_COLORS.size()
	_save_colors_to_player()
	_apply_color_buttons()
	_apply_preview_colors()


func _on_stavn_cycle() -> void:
	_stem_ornament_color_index = (_stem_ornament_color_index + 1) % ShipMaterials.TOP_STRAKE_COLORS.size()
	_save_colors_to_player()
	_apply_color_buttons()
	_apply_preview_colors()


func _apply_color_buttons() -> void:
	_apply_color_to_button(_seil_stripe1_btn, ShipMaterials.TOP_STRAKE_COLORS[_sail_color_1_index], "Seil stripe")
	_apply_color_to_button(_seil_stripe2_btn, ShipMaterials.TOP_STRAKE_COLORS[_sail_color_2_index], "Seil stripe")
	_apply_color_to_button(_bordgang_btn, ShipMaterials.TOP_STRAKE_COLORS[_top_strake_color_index], "Bordgang")
	_apply_color_to_button(_stavn_btn, ShipMaterials.TOP_STRAKE_COLORS[_stem_ornament_color_index], "Stavn")


func _apply_color_to_button(btn: Button, color: Color, label: String) -> void:
	btn.text = label
	btn.tooltip_text = label
	# Bruk color_button_style_base.tres som mal (design i resource), kun overstyr farge
	var base: StyleBoxFlat = COLOR_BUTTON_STYLE_BASE as StyleBoxFlat
	if base:
		for state in ["normal", "pressed", "hover"]:
			var style: StyleBoxFlat = base.duplicate()
			style.bg_color = color.darkened(0.15) if state == "pressed" else (color.lightened(0.1) if state == "hover" else color)
			style.border_color = color.lightened(0.2)
			btn.add_theme_stylebox_override(state, style)
	# Kontrast: lys tekst på mørk bakgrunn (font_color/font_color_light fra theme)
	var luminance := color.r * 0.299 + color.g * 0.587 + color.b * 0.114
	var dark_text: Color = btn.get_theme_color("font_color", "Button")
	btn.add_theme_color_override("font_color", dark_text if luminance >= 0.5 else Color.WHITE)


func _setup_ship_preview() -> void:
	if not is_instance_valid(_preview_viewport):
		return
	# Use own World3D so we don't render the game's water/terrain
	_preview_viewport.world_3d = World3D.new()
	# Environment
	var env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.25, 0.28, 0.32, 1.0)  # Opaque - no sea/water visible
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.58, 0.55)
	env.ambient_light_energy = 0.8  # Myk diffust belysning, mindre harde skygger
	var world_env = WorldEnvironment.new()
	world_env.environment = env
	_preview_viewport.add_child(world_env)
	# Camera: azimuth 0° = bow (+X), 90° = starboard (+Z). Dra for å rotere.
	const CAM_DISTANCE: float = 12.0
	var target := Vector3(0, 4.0, 0)
	_preview_camera = Camera3D.new()
	_preview_sun = DirectionalLight3D.new()
	_preview_sun.light_color = Color(1.0, 0.97, 0.92)
	_preview_sun.light_energy = 0.55  # Mykere, mindre intens
	_preview_sun.shadow_enabled = false  # Ingen harde skygger
	_preview_viewport.add_child(_preview_camera)
	_preview_viewport.add_child(_preview_sun)
	_update_preview_camera()
	_rebuild_preview_ship()


func _update_preview_camera() -> void:
	if not is_instance_valid(_preview_camera) or not is_instance_valid(_preview_sun):
		return
	const CAM_DISTANCE: float = 12.0
	const LIGHT_AZIMUTH_DEG: float = 225.0  # 45° styrbord baug (225 = 45+180, lys fra foran)
	const LIGHT_PITCH_DEG: float = 25.0
	var target := Vector3(0, 4.0, 0)
	var pitch := deg_to_rad(_preview_pitch_deg)
	var azi := deg_to_rad(_preview_azimuth_deg)
	var cam_pos := target + Vector3(
		CAM_DISTANCE * cos(pitch) * cos(azi),
		CAM_DISTANCE * sin(pitch),
		CAM_DISTANCE * cos(pitch) * sin(azi)
	)
	_preview_camera.transform = Transform3D.IDENTITY.looking_at(target - cam_pos, Vector3.UP).translated(cam_pos)
	# Lys fra ~45° styrbord baug (uavhengig av kamera)
	var light_pitch := deg_to_rad(LIGHT_PITCH_DEG)
	var light_azi := deg_to_rad(LIGHT_AZIMUTH_DEG)
	var light_pos := target + Vector3(
		CAM_DISTANCE * cos(light_pitch) * cos(light_azi),
		CAM_DISTANCE * sin(light_pitch),
		CAM_DISTANCE * cos(light_pitch) * sin(light_azi)
	)
	_preview_sun.position = light_pos
	_preview_sun.look_at(target, Vector3.UP)


func _on_preview_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_preview_dragging = event.pressed
			if _preview_dragging:
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and _preview_dragging:
		_preview_azimuth_deg -= event.relative.x * 0.5
		_preview_pitch_deg = clampf(_preview_pitch_deg - event.relative.y * 0.3, -30.0, 60.0)
		_update_preview_camera()
		get_viewport().set_input_as_handled()


func _rebuild_preview_ship() -> void:
	if not is_instance_valid(_preview_viewport) or _preview_camera == null:
		return
	if _preview_ship:
		_preview_ship.queue_free()
		_preview_ship = null
	var flag_color: Color = ShipMaterials.TOP_STRAKE_COLORS[_stem_ornament_color_index % ShipMaterials.TOP_STRAKE_COLORS.size()]
	# Preview matches build rules: rowboats have no mast (#116/#136).
	var with_mast := BuildingConstants.ship_wants_rig(_selected_rom, true)
	_preview_ship = ShipGenerator.create_ship_from_rom(_selected_rom, false, with_mast, false, 0, flag_color, true)
	_preview_ship.position = Vector3.ZERO
	_preview_viewport.add_child(_preview_ship)
	_apply_preview_colors()


func _apply_preview_colors() -> void:
	if not is_instance_valid(_preview_ship):
		return
	var hull = _preview_ship.get_node_or_null("Hull/UnifiedHull") as MeshInstance3D
	if hull:
		hull.set_surface_override_material(2, ShipMaterials.top_strake_paint(ShipMaterials.TOP_STRAKE_COLORS[_top_strake_color_index]))
		hull.set_surface_override_material(4, ShipMaterials.top_strake_paint(ShipMaterials.TOP_STRAKE_COLORS[_stem_ornament_color_index]))
	var color1: Color = ShipMaterials.TOP_STRAKE_COLORS[_sail_color_1_index]
	var color2: Color = ShipMaterials.TOP_STRAKE_COLORS[_sail_color_2_index]
	var mast_rigging = _preview_ship.find_child("MastAndRigging", true, false)
	if mast_rigging:
		var sail_node = mast_rigging.find_child("Sail", true, false)
		if sail_node is MeshInstance3D:
			var mat1 := ShipMaterials.sail_colored(color1)
			var mat2 := ShipMaterials.sail_colored(color2)
			(sail_node as MeshInstance3D).set_surface_override_material(0, mat1)
			(sail_node as MeshInstance3D).set_surface_override_material(1, mat2)
			(sail_node as MeshInstance3D).set_surface_override_material(2, mat1)
			(sail_node as MeshInstance3D).set_surface_override_material(3, mat2)
		var flag_node = mast_rigging.find_child("Flag", true, false)
		if flag_node is Pennant:
			(flag_node as Pennant).set_color(ShipMaterials.TOP_STRAKE_COLORS[_stem_ornament_color_index])


func _update_display(_resource_id: String = "", _amount: int = 0) -> void:
	if not is_instance_valid(_size_label):
		return
	_size_label.text = BuildingConstants.get_ship_type_name(_selected_rom)
	_size_minus_btn.disabled = _selected_rom <= ROM_MIN
	_size_plus_btn.disabled = _selected_rom >= ROM_MAX
	_update_ship_info()

	var cost: Dictionary = BuildingConstants.get_ship_cost(_selected_rom, true)
	var player_id: String = GameState.get_current_human_player_id()
	var p = GameState.get_player(player_id)
	var res: Dictionary = p.resources if p else {}

	var can_afford: bool = true
	for resource_block in _resources_bar.get_children():
		var resource_id: String = resource_block.name
		if resource_id not in SHIP_RESOURCES:
			continue
		var icon = resource_block.get_node_or_null("ResourceIcon") as TextureRect
		var amount_label = resource_block.get_node_or_null("AmountLabel") as Label
		if icon:
			var rt = Resources.get_by_id(resource_id)
			icon.tooltip_text = rt.name if rt else resource_id
		if amount_label:
			var have: int = res.get(resource_id, 0)
			var need: int = cost.get(resource_id, 0)
			amount_label.text = "%d / %d" % [have, need]
			if have < need:
				can_afford = false
				amount_label.add_theme_color_override("font_color", Color(1.0, 0.5, 0.5))
			else:
				amount_label.remove_theme_color_override("font_color")

	_build_btn.disabled = not can_afford


func _update_ship_info() -> void:
	if not is_instance_valid(_info_label):
		return
	var dims: Dictionary = ShipGenerator.get_ship_dimensions_from_rom(_selected_rom)
	var mast_height_m: float = dims.length * 0.48
	_info_label.text = """Lengde: %.1f m
Bredde: %.1f m
Lasterom: %d
Last: %d
Årepar: %d
Mannskap: %d
Mast: %.1f m""" % [
		dims.length,
		dims.beam,
		dims.lasterom,
		ShipUnit.cargo_capacity_for(_selected_rom),
		dims.oar_pairs,
		dims.total_crew,
		mast_height_m
	]


func _on_build_ship() -> void:
	var player_id: String = GameState.get_current_human_player_id()
	var p = GameState.get_player(player_id)
	var res: Dictionary = p.resources if p else {}
	if BuildingConstants.max_affordable_rom(res, true) < _selected_rom:
		return
	var human_idx: int = 0
	for i in range(GameSession.players.size()):
		var pl = GameSession.players[i]
		if pl and pl.is_human:
			human_idx = i
			break
	if not GameState.can_crew_ship(human_idx, _selected_rom):
		return
	var ship_name: String = _ship_name_edit.text.strip_edges()
	var overrides: Dictionary = {
		"sail_1": _sail_color_1_index,
		"sail_2": _sail_color_2_index,
		"top_strake": _top_strake_color_index,
		"stem_ornament": _stem_ornament_color_index,
		"flag": _stem_ornament_color_index,
	}
	if not ship_name.is_empty():
		overrides["ship_name"] = ship_name
	if not GameState.perform_action(player_id, "build_ship", {"rom": _selected_rom, "with_sail": true, "overrides": overrides}):
		return
	closed.emit()
