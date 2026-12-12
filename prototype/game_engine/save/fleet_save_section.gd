class_name FleetSaveSection
extends RefCounted
## Fleet blob under game_state.fleet.


static func write_into(data: Dictionary) -> void:
	data["fleet"] = GameState.serialize_fleet()


static func read_from(data: Dictionary) -> void:
	GameState.fleet_service.restore_fleet(data.get("fleet", {}))
