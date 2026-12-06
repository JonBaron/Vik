class_name TurnParticipant
extends RefCounted
## Hooks GameState calls during new game and advance_turn.
## Implemented outside game_engine (e.g. game_ai) and registered with GameState.register_turn_participant(),
## so the engine never depends on who acts for the non-human players.


func on_new_game() -> void:
	pass


## Before ships move: build ships, spawn visitors.
func on_turn_start() -> void:
	pass


## Move units. occupied: tile positions taken at turn start. Returns number of units that moved.
func move_units(_occupied: Array) -> int:
	return 0


## After ship-arrived events are generated: resolve pending events/decisions.
func on_events_generated() -> void:
	pass
