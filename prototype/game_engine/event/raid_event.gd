class_name RaidEvent
extends RefCounted
## Visitors take whatever cargo space they have from the target settlement.

const TYPE := "Raiders"

const Resources = preload("res://game_engine/economy/resources.gd")
const ResourceConstants = preload("res://game_engine/economy/resource_constants.gd")
const Player = preload("res://game_engine/player/player.gd")


static func generate(_unit: ShipUnit, _target_player_id: String) -> Dictionary:
	return {
		"type": TYPE,
		"title": "Plyndrere",
		"body": "Skipet viser seg å være plyndrere. De tar alt de kommer over.",
		"data": {}
	}


static func apply(unit: ShipUnit, _choice: String, target_player_id: String, _ev: Dictionary) -> void:
	var all_resources: Array = Resources.get_all()
	var loot_parts: Array[String] = []
	for rt in all_resources:
		if rt.id == ResourceConstants.Id.HONOR:
			continue
		var amount: int = GameState.get_player_resource(target_player_id, rt.id)
		if amount > 0:
			var taken: int = unit.add_cargo(rt.id, amount)
			if taken > 0:
				GameState.remove_player_resource(target_player_id, rt.id, taken)
				loot_parts.append("%d %s" % [taken, rt.name])
			if taken < amount:
				break
	var loot_str: String = ", ".join(loot_parts) if not loot_parts.is_empty() else "ingenting (tomt lager)"
	ObserverLog.log("    [Raid] '%s' mistet: %s" % [_display_name(target_player_id), loot_str])


static func _display_name(player_id: String) -> String:
	for p in GameSession.players:
		var pl = p as Player
		if pl and pl.id == player_id:
			return pl.display_name
	return player_id
