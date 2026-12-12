class_name ExplorationSave
extends RefCounted
## Per-player exploration block. Tile and contact fields live on ExplorationKnowledge.


static func write(data: Dictionary) -> void:
	data["exploration"] = GameState.serialize_exploration()


static func read(gs: Dictionary) -> void:
	GameState.exploration.restore_exploration(gs.get("exploration", {}))
