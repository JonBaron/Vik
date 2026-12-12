class_name ExplorationSaveSection
extends RefCounted
## Per-player exploration under game_state.exploration.


static func write_into(data: Dictionary) -> void:
	data["exploration"] = GameState.serialize_exploration()


static func read_from(data: Dictionary) -> void:
	GameState.exploration.restore_exploration(data.get("exploration", {}))
