class_name TurnSave
extends RefCounted
## Clock fields on the game_state save. Season is stored for the header and derived from the tick on load.


static func write(data: Dictionary) -> void:
	data["tick_count"] = GameState.tick_count
	data["season"] = GameState.season


static func read(gs: Dictionary) -> void:
	GameState.clock.set_tick(int(gs.get("tick_count", 0)))
