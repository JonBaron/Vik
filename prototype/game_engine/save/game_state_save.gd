class_name GameStateSave
extends RefCounted
## Ordered save sections. A new field is written in that area's own file.
## Write order matches the historical game_state key set: placeholders, fleet,
## exploration, settlements, then the local player's real snapshot.


static func to_dict() -> Dictionary:
	var data: Dictionary = {}
	TurnSave.write(data)
	LocalPlayerSave.write_placeholder(data)
	FleetSave.write(data)
	ExplorationSave.write(data)
	SettlementSave.write(data)
	LocalPlayerSave.write(data)
	return data


static func apply(gs: Dictionary) -> void:
	TurnSave.read(gs)
	LocalPlayerSave.read(gs)
	SettlementSave.read(gs)
	FleetSave.read(gs)
	ExplorationSave.read(gs)
