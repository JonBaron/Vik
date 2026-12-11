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

## Perspective a new or loaded game starts in: the human player, or in AI-only games the first
## settlement (player 1). Observer mode is only ever an explicit choice.
static func start_player_id(has_human: bool, human_id: String, first_id: String) -> String:
	return human_id if has_human else first_id

## Switches to the owner's knowledge. Foreign or unknown ships keep the current perspective: only an
## explicit observer choice may reveal the whole map.
func select_ship(unit: ShipUnit) -> void:
	var owner := _owner_id(unit)
	if owner != "":
		player_id = owner

## Whether following this ship reveals nothing the current perspective does not already see.
func can_follow(unit: ShipUnit) -> bool:
	return knowledge() == null or _owner_id(unit) != "" or ship_visible(unit)

func _owner_id(unit: ShipUnit) -> String:
	if unit == null or unit.is_outside:
		return ""
	return GameState.get_player_id_at_index(unit.home_player_index)
