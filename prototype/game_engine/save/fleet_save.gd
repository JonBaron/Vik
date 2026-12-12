class_name FleetSave
extends RefCounted
## Fleet block. Ship fields live on ShipUnit.to_dict / FleetService.


static func write(data: Dictionary) -> void:
	data["fleet"] = GameState.serialize_fleet()


static func read(gs: Dictionary) -> void:
	GameState.fleet_service.restore_fleet(gs.get("fleet", {}))
