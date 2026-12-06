extends TurnParticipant
class_name AiTurnParticipant
## Plays all non-human players (AI chieftains and outside visitors) each turn.


func on_new_game() -> void:
	OutsidePlayerController.reset()


func on_turn_start() -> void:
	AiShipBuilder.build_for_all_ai_players()
	# Outside visitor: random chance each turn that a fremmed (homeless) ship spawns at map edge
	OutsidePlayerController.maybe_spawn()


func move_units(occupied: Array) -> int:
	return AiShipController.process_ai_turn(
		GameState.world_grid, GameState.ai_players, occupied,
		func(u, o, n): GameState.unit_moved.emit(u, o, n),
		GameState.on_ship_exit)


func on_events_generated() -> void:
	AiDecisionEngine.new().process_all_ai_decisions()
