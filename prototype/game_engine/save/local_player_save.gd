class_name LocalPlayerSave
extends RefCounted
## The turn-trigger player's snapshot at the top level of game_state.
## Empty placeholders are written first so the key set matches saves from before sections existed.


static func write_placeholder(data: Dictionary) -> void:
	data["resources"] = {}
	data["langhus_population"] = 0
	data["active_langhus_slots"] = []
	data["ship_colors"] = {}


static func write(data: Dictionary) -> void:
	var player: Player = GameState.get_local_player()
	if player == null:
		return
	data["resources"] = player.resources.duplicate()
	data["langhus_population"] = player.langhus_population
	data["active_langhus_slots"] = player.active_langhus_slots.keys()
	player.sync_families()
	data["families"] = player.families_to_array()
	data["family_serial"] = player.family_serial
	data["ship_colors"] = {
		"sail_1": player.sail_color_1,
		"sail_2": player.sail_color_2,
		"top_strake": player.top_strake_color,
		"stem_ornament": player.stem_ornament_color,
	}


static func read(gs: Dictionary) -> void:
	GameState.players.apply_loaded_human_state(gs)
