class_name WorldSessionController
extends RefCounted
## New game, save and load. Talks to the world through _host, so world.gd only forwards.

var _host: Node3D


func _init(host: Node3D) -> void:
	_host = host


func new_game() -> void:
	print("World: Starting new game...")
	_host._spawn_initial_ship = true
	GameState.tick_count = 0
	ShipNameGenerator.reset()
	_host._show_loading_screen()
	await _host.get_tree().process_frame
	_host._update_loading(10, "Starter nytt spill...")
	_host.terrain_renderer.clear_terrain()
	_host._ship_presenter.clear_ships()
	_host._update_loading(30, "Genererer verden...")
	await _host.get_tree().process_frame
	GameSession.start_new_game(_host.world_grid)

func save_game() -> void:
	print("World: Saving game...")
	var notices: Array = _host._event_notices.to_array() if _host._event_notices else []
	if SaveSystem.save_game(_host.world_grid, "", 0.0, notices):
		print("World: Game saved successfully!")
	else:
		push_error("World: Failed to save game!")

func _on_save_and_exit() -> void:
	save_game()
	_host.get_tree().change_scene_to_file("res://start_screen/start_screen.tscn")

func _load_saved_game() -> void:
	_host._spawn_initial_ship = false
	var save_path: String = GameSession.pending_save_file
	GameSession.pending_save_file = ""
	var save_data = SaveSystem.load_game(save_path)
	if save_data.is_empty():
		push_warning("World: No save data, generating new world")
		GameSession.start_new_game(_host.world_grid)
		return
	_host._loaded_notices = save_data.get("farm_notices", [])
	_host._update_loading(30, "Gjenoppretter verden...")
	await _host.get_tree().process_frame
	# reset_for_new_game runs inside apply_world_data and consumes this note.
	ObserverLog.expect_loaded_save(save_path)
	SaveSystem.apply_world_data(_host.world_grid, save_data)
	GameSession.pending_load_ai_observation = false
	_host._update_loading(50, "Gjenoppretter spilltilstand...")
	await _host.get_tree().process_frame
	SaveSystem.apply_game_state(save_data)
