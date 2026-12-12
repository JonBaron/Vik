class_name WorldHudController
extends RefCounted
## Turn info, resources, pause, observer log, auto-tick timer.


const Resources = preload("res://game_engine/economy/resources.gd")

const AUTO_TICK_INTERVAL_SEC: float = ShipWorldMovement.SHIP_MOVE_CYCLE_DURATION_SEC
const AI_ONLY_MAX_TURNS: int = 200

var _host: Node3D
var terrain_renderer: TerrainRenderer

var _auto_tick_timer: Timer = null
var _game_paused: bool = false
var _paused_label: Label = null
var _debug_timer_label: Label = null
var _log_panel: PanelContainer = null
var _log_label: RichTextLabel = null
var _log_toggle_btn: Button = null


func setup(p_host: Node3D, p_terrain: TerrainRenderer) -> void:
	_host = p_host
	terrain_renderer = p_terrain


func is_paused() -> bool:
	return _game_paused


func set_paused_for_event(paused: bool) -> void:
	_game_paused = paused
	if _auto_tick_timer and is_instance_valid(_auto_tick_timer):
		if paused:
			_auto_tick_timer.stop()
		else:
			_auto_tick_timer.start()


func create_paused_and_debug_labels() -> void:
	var ui := _host.get_node_or_null("UI") as CanvasLayer
	if not ui:
		return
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
	ui.add_child(_paused_label)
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
	_debug_timer_label.offset_top = -180
	_debug_timer_label.offset_bottom = -96
	_debug_timer_label.visible = false
	ui.add_child(_debug_timer_label)


func create_observer_log_ui() -> void:
	if _log_panel and is_instance_valid(_log_panel) and _log_panel.get_parent():
		return
	var ui := _host.get_node_or_null("UI") as CanvasLayer
	if not ui:
		return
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
	_log_label = RichTextLabel.new()
	_log_label.name = "ObserverLogLabel"
	_log_label.bbcode_enabled = false
	_log_label.scroll_following = true
	_log_label.selection_enabled = false
	_log_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_log_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["Consolas", "Courier New", "Monaco", "DejaVu Sans Mono", "Liberation Mono"])
	_log_label.add_theme_font_override("normal_font", mono)
	_log_label.add_theme_font_size_override("normal_font_size", 13)
	_log_label.add_theme_color_override("default_color", Color(0.95, 0.92, 0.80))
	_log_panel.add_child(_log_label)
	var existing := ObserverLog.get_all()
	if not existing.is_empty():
		_log_label.text = existing
	if not ObserverLog.message_logged.is_connected(_on_observer_log_message):
		ObserverLog.message_logged.connect(_on_observer_log_message)


func start_auto_tick_timer() -> void:
	if _auto_tick_timer and is_instance_valid(_auto_tick_timer):
		_auto_tick_timer.queue_free()
	_auto_tick_timer = Timer.new()
	_auto_tick_timer.name = "AutoTickTimer"
	_auto_tick_timer.wait_time = AUTO_TICK_INTERVAL_SEC
	_auto_tick_timer.autostart = false
	_auto_tick_timer.timeout.connect(_on_auto_tick)
	_host.add_child(_auto_tick_timer)
	_auto_tick_timer.start()
	print("World: Auto-advancing turns every %.1fs" % AUTO_TICK_INTERVAL_SEC)


func toggle_pause() -> void:
	_game_paused = not _game_paused
	if _paused_label:
		_paused_label.visible = _game_paused
	if _auto_tick_timer and is_instance_valid(_auto_tick_timer):
		if _game_paused:
			_auto_tick_timer.stop()
		else:
			_auto_tick_timer.start()


func toggle_log_panel() -> void:
	if _log_panel:
		_log_panel.visible = not _log_panel.visible
		if _log_toggle_btn:
			_log_toggle_btn.text = "Logg ▲" if _log_panel.visible else "Logg ▼"


func on_turn_button_hover(entered: bool) -> void:
	var btn = _host.get_node_or_null("UI/EnTurnBtn") as Control
	if btn:
		btn.modulate = Color(1.15, 1.15, 1.15) if entered else Color.WHITE


func update_turn_info() -> void:
	_prepare_readouts()
	var label = _host.get_node_or_null("UI/TurnInfo") as Label
	if label:
		label.text = calendar_line(GameState.tick_count)
	update_resources_info()


func update_resources_info() -> void:
	_prepare_readouts()
	var res_label = _host.get_node_or_null("UI/ResourcesInfo") as Label
	if not res_label:
		return
	res_label.text = status_text(_shown_player_id())


## Month, season, year and turn from the engine clock. Tick 0 is March of year 1.
static func calendar_line(tick: int) -> String:
	var month := TurnClock.MONTH_NAMES[TurnClock.month_at(tick)]
	month = month.substr(0, 1).to_upper() + month.substr(1)
	var season := SeasonPhase.SEASON_NAMES[TurnClock.season_at(tick)].to_lower()
	var year := tick / TurnClock.TICKS_PER_YEAR + 1
	return "%s (%s) – år %d | Tur %d" % [month, season, year, tick]


## Bottom readout for the knowledge perspective. An empty id is the observer and shows no settlement.
static func status_text(player_id: String) -> String:
	if player_id.is_empty():
		return "Observer"
	var player := GameState.get_player(player_id)
	if player == null:
		return "Observer"
	var families := player.families.size() if not player.families.is_empty() else player.langhus_population
	var header := "Spiller %d – %s | Folk: %d | Familier: %d | Ære: %d" % [
		_player_number(player_id), player.display_name, _people_count(player), families,
		player.get_resource(ResourceConstants.Id.HONOR)]
	return header + "\n" + _goods_line(player)


static func _player_number(player_id: String) -> int:
	for i in GameSession.players.size():
		var player = GameSession.players[i]
		if player != null and player.id == player_id:
			return i + 1
	return 0


static func _people_count(player: Player) -> int:
	var count := 0
	for family in player.families:
		if family.people.is_empty():
			count += family.members.size()
			continue
		for person in family.people:
			if person.is_alive():
				count += 1
	return count


## Every physical good in the registry, including zeroes. Prestige (honor) is not a good.
static func _goods_line(player: Player) -> String:
	var parts: PackedStringArray = []
	for resource in Resources.get_all():
		if resource.category == ResourceConstants.Category.PRESTIGE:
			continue
		parts.append("%s: %d" % [resource.name, player.get_resource(resource.id)])
	return " | ".join(parts)


func _shown_player_id() -> String:
	if _host == null:
		return ""
	var view = _host.get("_exploration_view")
	if view == null:
		return ""
	return str(view.player_id)


func _prepare_readouts() -> void:
	for node_name in ["TurnInfo", "ControlsHint", "ResourcesInfo"]:
		var label := _host.get_node_or_null("UI/" + node_name) as Label
		if label == null:
			continue
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.add_theme_color_override("font_color", Color(0.96, 0.93, 0.84))
		label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
		label.add_theme_constant_override("shadow_offset_x", 1)
		label.add_theme_constant_override("shadow_offset_y", 1)
	layout_readouts()


## Keep the calendar and the help text in the free band at the top, and the stats along the bottom.
func layout_readouts() -> void:
	if _host == null:
		return
	var turn := _host.get_node_or_null("UI/TurnInfo") as Label
	var hint := _host.get_node_or_null("UI/ControlsHint") as Label
	var stats := _host.get_node_or_null("UI/ResourcesInfo") as Label
	var viewport := _host.get_viewport()
	if turn == null or hint == null or stats == null or viewport == null:
		return
	var width := viewport.get_visible_rect().size.x
	var top_left := 270.0
	var top_right := 570.0
	var turn_top := 8.0
	if width < top_left + top_right + 120.0:
		top_left = 12.0
		top_right = 12.0
		turn_top = 292.0
	_pin_top(turn, top_left, top_right, turn_top, turn_top + 32.0)
	_pin_top(hint, top_left, top_right, turn_top + 32.0, turn_top + 86.0)
	stats.visible = true
	stats.anchor_left = 0.0
	stats.anchor_top = 1.0
	stats.anchor_right = 1.0
	stats.anchor_bottom = 1.0
	stats.offset_left = 12.0
	stats.offset_right = -12.0
	stats.offset_top = -84.0
	stats.offset_bottom = -8.0
	stats.grow_horizontal = Control.GROW_DIRECTION_BOTH


func _pin_top(label: Label, left: float, right: float, top: float, bottom: float) -> void:
	label.anchor_left = 0.0
	label.anchor_top = 0.0
	label.anchor_right = 1.0
	label.anchor_bottom = 0.0
	label.offset_left = left
	label.offset_right = -right
	label.offset_top = top
	label.offset_bottom = bottom
	label.grow_horizontal = Control.GROW_DIRECTION_BOTH


func update_debug_timer_label() -> void:
	layout_readouts()
	if not _debug_timer_label or not _auto_tick_timer:
		return
	var time_left: float = _auto_tick_timer.time_left if _auto_tick_timer.is_stopped() == false else 0.0
	var phase: int = GameState.get_phase()
	var tween_progress: float = terrain_renderer.season.transition_progress() if terrain_renderer else -1.0
	var tween_active: bool = tween_progress >= 0.0
	tween_progress = maxf(tween_progress, 0.0)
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


func _on_log_toggle() -> void:
	toggle_log_panel()


## Appends without re-parsing the whole text, and keeps only ObserverLog's last lines so long games do
## not slow down (#91).
func _on_observer_log_message(msg: String) -> void:
	if not _log_label:
		return
	if _log_label.get_paragraph_count() > ObserverLog.MAX_LINES * 2:
		_log_label.text = ObserverLog.get_all() + "\n"
	else:
		_log_label.append_text(msg + "\n")


func _on_auto_tick() -> void:
	if _game_paused:
		return
	if not GameSession.has_human_player() and GameState.tick_count >= AI_ONLY_MAX_TURNS:
		_auto_tick_timer.stop()
		ObserverLog.log("=== AI-kun avsluttet etter %d runder ===" % AI_ONLY_MAX_TURNS)
		return
	if _host.has_method("advance_turn_from_hud"):
		_host.advance_turn_from_hud()
