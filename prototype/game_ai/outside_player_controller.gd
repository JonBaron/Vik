extends RefCounted
class_name OutsidePlayerController
## "Outside" visitors: ships with no langhus base that spawn at the map edge,
## sail to a settlement, trigger a random event, then leave the map.
##
## Called once per turn from GameState.advance_turn().
## Requires signal request_outside_ship_spawn(target_idx: int, rom: int) on GameState.

## Chance (0–1) each turn that an outside ship spawns when no other outside ship is at sea.
const SPAWN_CHANCE := 0.25
## Minimum turns between spawns regardless of chance roll.
const MIN_TURNS_BETWEEN_SPAWNS := 5
## Outside ships always arrive as a large langskip (max rom = large ship).
const OUTSIDE_ROM := 8

## Last tick_count when an outside ship was spawned; persists across instances.
static var _last_spawn_turn: int = -100


## Called each turn. Returns true if a spawn was requested.
static func maybe_spawn() -> bool:
	# Only one outside ship allowed at a time
	for ai in GameState.ai_players:
		for unit in ai.get("units", []):
			if unit.get("is_outside", false):
				return false

	var turns_since_last: int = GameState.tick_count - _last_spawn_turn
	if turns_since_last < MIN_TURNS_BETWEEN_SPAWNS:
		return false
	if randf() > SPAWN_CHANCE:
		return false

	# Pick a random target settlement
	if GameSession.players.is_empty():
		return false
	var target_idx: int = randi() % GameSession.players.size()

	GameState.request_outside_ship_spawn.emit(target_idx, OUTSIDE_ROM)
	_last_spawn_turn = GameState.tick_count
	var target_name: String = GameSession.players[target_idx].get("name", "?") if target_idx < GameSession.players.size() else "?"
	ObserverLog.log("  [Fremmed] Fremmed skip er på vei mot '%s'" % target_name)
	return true


## Reset spawn cooldown — call at start of new game.
static func reset() -> void:
	_last_spawn_turn = -100
