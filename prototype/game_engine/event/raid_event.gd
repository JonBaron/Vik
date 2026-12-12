extends RefCounted
class_name RaidEvent
## Ship-arrived raid: steal resources into ship cargo.

const Resources = preload("res://game_engine/economy/resources.gd")
const ResourceConstants = preload("res://game_engine/economy/resource_constants.gd")
const Player = preload("res://game_engine/player/player.gd")


static func generate() -> Dictionary:
	return {
		"type": "Raiders",
		"title": "Plyndrere",
		"body": "Skipet viser seg å være plyndrere. De tar alt de kommer over.",
		"data": {}
	}


static func apply(unit: ShipUnit, target_player_id: String) -> void:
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
	var raid_name: String = _display_name(target_player_id)
	var raider_id := ""
	if unit.home_player_index >= 0:
		raider_id = GameState.get_player_id_at_index(unit.home_player_index)
	ObserverLog.log_players([target_player_id, raider_id], "    [Raid] '%s' mistet: %s" % [raid_name, loot_str])


static func _display_name(player_id: String) -> String:
	for p in GameSession.players:
		var pl = p as Player
		if pl and pl.id == player_id:
			return pl.display_name
	return player_id
