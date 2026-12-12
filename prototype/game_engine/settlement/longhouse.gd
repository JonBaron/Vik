class_name Longhouse
extends RefCounted
## Housing capacity. Level N holds N families. The lumber cost is the same number as the first house.


static func lumber_cost() -> int:
	return FoundingService.HOUSE_LUMBER


static func has_room(player: Player) -> bool:
	return player != null and player.settlement_founded and player.langhus_population < player.longhouse_level


## Pay the lumber and raise the house one level. A refusal changes nothing.
static func upgrade(player: Player) -> bool:
	if player == null or not player.settlement_founded:
		return false
	var cost := lumber_cost()
	if not player.remove_resource(ResourceConstants.Id.LUMBER, cost):
		return false
	player.longhouse_level += 1
	return true
