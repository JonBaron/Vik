class_name ExplorationPerspective
extends RefCounted
## Presentation only. An empty ID is unrestricted observer mode.
var player_id: String = ""

func knowledge() -> ExplorationKnowledge:
	var player := GameState.get_player(player_id)
	return player.exploration if player else null

func tile_state(pos: Vector2i) -> int:
	var k := knowledge()
	if k == null or k.is_visible(pos):
		return 2
	return 1 if k.is_discovered(pos) else 0

func ship_visible(unit: ShipUnit) -> bool:
	var k := knowledge()
	if k == null:
		return true
	if unit == null:
		return false
	if not unit.is_outside and GameState.get_player_id_at_index(unit.home_player_index) == player_id:
		return true
	return not unit.docked and k.is_visible(unit.tile_pos)

func select_ship(unit: ShipUnit) -> void:
	player_id = GameState.get_player_id_at_index(unit.home_player_index) if unit and not unit.is_outside else ""
