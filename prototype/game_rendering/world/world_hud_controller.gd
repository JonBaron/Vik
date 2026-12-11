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
	_debug_timer_label.offset_top = -110
	_debug_timer_label.offset_bottom = -40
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
	var label = _host.get_node_or_null("UI/TurnInfo") as Label
	if label:
		label.text = "Runde %d\n%s, år %d" % [GameState.tick_count, GameState.get_season_display_name(), GameState.get_year()]
	update_resources_info()


func update_resources_info() -> void:
	var res_label = _host.get_node_or_null("UI/ResourcesInfo") as Label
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


func update_debug_timer_label() -> void:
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
