class_name TurnSaveSection
extends RefCounted
## Tick and season keys in game_state.


static func write_into(data: Dictionary) -> void:
	data["tick_count"] = GameState.tick_count
	data["season"] = GameState.season


static func read_from(data: Dictionary) -> void:
	GameState.clock.set_tick(int(data.get("tick_count", 0)))
