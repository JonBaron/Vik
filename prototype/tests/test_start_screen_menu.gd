extends "res://tests/test_suite.gd"
## The start screen menu has one "Start" button for the AI auto game; human games are dev buttons.
## Run: godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_start_screen_menu.gd


func _run_tests() -> void:
	var screen := (load("res://start_screen/start_screen.tscn") as PackedScene).instantiate()
	var menu := screen.get_node("MenuButtons")
	check_eq(menu.get_child_count(), 1, "one menu button")
	var start := screen.get_node("MenuButtons/AiOnlyBtn") as Button
	check(start != null and start.text == "Start", "the menu button is Start")
	var dev := screen.get_node("DevButtons")
	check((dev.get_node_or_null("NewGameBtn") as Button) != null, "Nytt spill is a dev button")
	check((dev.get_node_or_null("LoadGameBtn") as Button) != null, "Last spill is a dev button")
	var logo := screen.get_node("Logo") as TextureRect
	check(logo != null and logo.texture != null, "the Vik logo overlays the start screen")
	check_eq(logo.mouse_filter, Control.MOUSE_FILTER_IGNORE, "the logo does not block the menu")
	check(logo.anchor_right - logo.anchor_left > 0.4, "the logo scales with the window")
	check(screen.get_node("Background") is ColorRect, "the static splash is not the background")
	screen.free()
