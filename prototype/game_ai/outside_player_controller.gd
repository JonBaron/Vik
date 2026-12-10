extends RefCounted
class_name OutsidePlayerController
## "Outside" visitors: ships with no langhus base that spawn at the map edge,
## sail to a settlement, trigger a random event, then leave the map.
##
## Called once per turn from GameState.advance_turn().
## Requires signal request_outside_ship_spawn(target_idx: int, rom: int) on GameState.

## Chance (0–1) each turn that an outside ship spawns. Independent of how many are already at sea.
const SPAWN_CHANCE := 0.25
## Outside ships are mostly small; larger visitors become possible much later.


## Called each turn. Returns true if a spawn was requested.
static func maybe_spawn() -> bool:
	if randf() > SPAWN_CHANCE:
		return false

	# Pick a random target settlement
	if GameSession.players.is_empty():
		return false
	var target_idx: int = randi() % GameSession.players.size()

	var elapsed_years := int(GameState.tick_count / TurnClock.TICKS_PER_YEAR)
	var ceiling := BuildingConstants.unlocked_ship_rom(elapsed_years)
	var rom := BuildingConstants.MIN_SHIP_ROM
	if ceiling > rom and randf() < 0.15:
		rom = randi_range(rom + 1, ceiling)
	GameState.request_outside_ship_spawn.emit(target_idx, rom)
	var pl = GameSession.players[target_idx] if target_idx < GameSession.players.size() else null
	var target_name: String = pl.display_name if pl else "?"
	ObserverLog.log("  [Fremmed] Fremmed skip er på vei mot '%s'" % target_name)
	return true


## Called at start of new game. No-op since spawn is independent of previous state.
static func reset() -> void:
	pass
