class_name WorldLoadingController
extends RefCounted
## Loading overlay. Talks to the world through _host, so world.gd only forwards.

var _host: Node3D


func _init(host: Node3D) -> void:
	_host = host


func _show_loading_screen() -> void:
	_host.loading_screen = _host.loading_overlay_scene.instantiate()
	_host.add_child(_host.loading_screen)

func _update_loading(percent: float, status: String) -> void:
	if _host._loading_start_time == 0:
		_host._loading_start_time = Time.get_ticks_msec()
	var elapsed_ms = Time.get_ticks_msec() - _host._loading_start_time
	var elapsed_sec = elapsed_ms / 1000.0
	print("[Loading %.2fs] %d%% - %s" % [elapsed_sec, int(percent), status])
	if _host.loading_screen:
		var bg = _host.loading_screen.get_node_or_null("LoadingOverlay")
		if bg and bg.has_method("set_progress"):
			bg.set_progress(percent, status)

func _hide_loading_screen() -> void:
	var total_time = (Time.get_ticks_msec() - _host._loading_start_time) / 1000.0
	print("[Loading %.2fs] Complete!" % total_time)
	_host._loading_start_time = 0
	if _host.loading_screen:
		var bg = _host.loading_screen.get_node_or_null("LoadingOverlay")
		if bg and bg.has_method("fade_out"):
			bg.fade_out(0.5)
		else:
			_host.loading_screen.queue_free()
		_host.loading_screen = null
