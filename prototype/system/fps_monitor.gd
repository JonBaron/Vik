extends Node
## Autoload: measures rendering performance in debug runs (e.g. started from the Godot editor).
## Every REPORT_SEC it prints mean and minimum FPS, the slowest frame and the number of hitches;
## a hitch (frame >= FrameStats.HITCH_MS) is printed at once with the scene and Godot's own
## Performance monitors, so hangs can be tied to what the game was doing. F4 toggles an on-screen
## counter. Off in release exports and headless runs (tests, console simulation).
## The editor's Debugger > Monitors tab shows the same Performance monitors as graphs.

const REPORT_SEC: float = 10.0
const OVERLAY_REFRESH_SEC: float = 0.5
## At most one hitch line per this many seconds; the rest are counted in the next report.
const HITCH_LOG_INTERVAL_SEC: float = 1.0

var stats := FrameStats.new()
var _elapsed := 0.0
var _overlay_elapsed := 0.0
var _overlay: Label = null
var _last_usec := 0
var _last_hitch_log_usec := -1000000000


static func is_enabled() -> bool:
	return OS.is_debug_build() and DisplayServer.get_name() != "headless"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not is_enabled():
		set_process(false)
		set_process_input(false)
		return
	_create_overlay()
	print("FpsMonitor: logs FPS every %.0f s and hitches >= %.0f ms; F4 shows the counter" % [
		REPORT_SEC, FrameStats.HITCH_MS])


## Wall-clock frame time: Godot caps the process delta (max_physics_steps_per_frame), which would
## hide long hangs.
func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _last_usec == 0:
		_last_usec = now
		return
	var delta := (now - _last_usec) / 1000000.0
	_last_usec = now
	if stats.add(delta) and now - _last_hitch_log_usec >= HITCH_LOG_INTERVAL_SEC * 1000000.0:
		_last_hitch_log_usec = now
		print("FPS: heng %.0f ms i %s (%s)" % [delta * 1000.0, _scene_name(), monitors()])
	_elapsed += delta
	if _elapsed >= REPORT_SEC:
		print("FPS: %s i %s (%s)" % [stats.summary(), _scene_name(), monitors()])
		stats.reset()
		_elapsed = 0.0
	if _overlay.visible:
		_overlay_elapsed += delta
		if _overlay_elapsed >= OVERLAY_REFRESH_SEC:
			_overlay_elapsed = 0.0
			_overlay.text = overlay_text()


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == InputActions.KEY_FPS:
		_overlay.visible = not _overlay.visible
		_overlay.text = overlay_text()


## Godot's built-in Performance monitors for the frame just drawn.
static func monitors() -> String:
	return "prosess %.1f ms, fysikk %.1f ms, %d draw calls, %d objekter, %d noder, %.0f MB" % [
		Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
		Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0,
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0]


static func overlay_text() -> String:
	var fps := Performance.get_monitor(Performance.TIME_FPS)
	return "%.0f FPS  %.1f ms\n%d draw calls" % [fps, 1000.0 / maxf(fps, 1.0),
		int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))]


func _scene_name() -> String:
	var scene := get_tree().current_scene
	return String(scene.name) if scene else "?"


func _create_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 128
	add_child(layer)
	_overlay = Label.new()
	_overlay.visible = false
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_overlay.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_overlay.offset_left = -220.0
	_overlay.offset_right = -12.0
	_overlay.offset_top = 56.0
	_overlay.add_theme_font_size_override("font_size", 18)
	var panel := StyleBoxFlat.new()
	panel.bg_color = Color(0.0, 0.0, 0.0, 0.55)
	panel.set_corner_radius_all(4)
	panel.content_margin_left = 8.0
	panel.content_margin_right = 8.0
	panel.content_margin_top = 4.0
	panel.content_margin_bottom = 4.0
	_overlay.add_theme_stylebox_override("normal", panel)
	layer.add_child(_overlay)
