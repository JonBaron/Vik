extends RefCounted
class_name GameAiInterface
## Interface for AI players to interact with game_engine. Same capabilities as game_rendering.
## AI reads GameState for its player_id and performs actions via GameState.perform_action.

var player_id: String = ""


func _init(p_player_id: String = "") -> void:
	player_id = p_player_id


## Perform an action as this AI player. Wraps GameState.perform_action.
func perform_action(action: String, data: Dictionary = {}) -> bool:
	if player_id.is_empty():
		return false
	return GameState.perform_action(player_id, action, data)


## Get this player's resources.
func get_resources() -> Dictionary:
	var p = GameState.get_player(player_id)
	return p.resources.duplicate() if p else {}


## Get this player's resource amount.
func get_resource(resource_id: String) -> int:
	var res = get_resources()
	return res.get(resource_id, 0)


## Get this player's langhus slot state.
func is_langhus_slot_active(slot_id: String) -> bool:
	var p = GameState.get_player(player_id)
	var slots = p.active_langhus_slots if p else {}
	return slots.get(slot_id, false)


## Get this player's langhus population.
func get_langhus_population() -> int:
	return GameState.get_player_langhus_population(player_id)


## Get this player's idle worker count.
func get_langhus_idle_count() -> int:
	var total = get_langhus_population()
	var active = 0
	var p = GameState.get_player(player_id)
	var slots = p.active_langhus_slots if p else {}
	for _k in slots:
		active += 1
	return maxi(0, total - active)


## Get AI units (ships) for this player. Uses ai_players for now (legacy structure).
func get_ai_units() -> Array:
	var out: Array = []
	for ai in GameState.ai_players:
		if ai.get("id", "") == player_id:
			return ai.get("units", [])
	return out


## Get all AI players for ship iteration (legacy).
func get_all_ai_players() -> Array:
	return GameState.ai_players
