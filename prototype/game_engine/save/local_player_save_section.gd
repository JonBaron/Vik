class_name LocalPlayerSaveSection
extends RefCounted
## Human player keys in game_state (resources, slots, families, ship colours).


static func write_placeholders(data: Dictionary) -> void:
	data["resources"] = {}
	data["langhus_population"] = 0
	data["active_langhus_slots"] = []
	data["ship_colors"] = {}


static func write_into(data: Dictionary) -> void:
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


static func read_from(data: Dictionary) -> void:
	GameState.players.apply_loaded_human_state(data)
