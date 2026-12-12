extends RefCounted
class_name OutsidePlayerController
## "Outside" visitors: ships with no langhus base that spawn at the map edge,
## sail to a settlement, trigger a random event, then leave the map.
##
## Called once per turn from GameState.advance_turn().
## Spawns through GameState.spawn_outside_ship.

## Outside ships expected per year; the chance each turn is this spread over the turns of a year.
## Independent of how many are already at sea.
const SPAWNS_PER_YEAR := 2.0
const SPAWN_CHANCE := SPAWNS_PER_YEAR / TurnClock.TICKS_PER_YEAR
## Outside ships are mostly small; larger visitors become possible much later.


## Called each turn. Returns true if a spawn was requested.
static func maybe_spawn() -> bool:
	if randf() > SPAWN_CHANCE:
		return false

	# Only a founded farm can be visited. A player still at sea is not a destination.
	var founded: Array[int] = []
	for i in GameSession.players.size():
		var owner := GameState.get_player(GameState.get_player_id_at_index(i))
		if owner and owner.settlement_founded:
			founded.append(i)
	if founded.is_empty():
		return false
	var target_idx: int = founded[randi() % founded.size()]

	var elapsed_years := int(GameState.tick_count / TurnClock.TICKS_PER_YEAR)
	var ceiling := BuildingConstants.unlocked_ship_rom(elapsed_years)
	var rom := BuildingConstants.MIN_SHIP_ROM
	if ceiling > rom and randf() < 0.15:
		rom = randi_range(rom + 1, ceiling)
	if GameState.spawn_outside_ship(target_idx, rom) == null:
		return false
	var pl = GameSession.players[target_idx] if target_idx < GameSession.players.size() else null
	var target_name: String = pl.display_name if pl else "?"
	ObserverLog.log_player(pl.id if pl else "", "  [Fremmed] Fremmed skip er på vei mot '%s'" % target_name)
	return true


## Called at start of new game. No-op since spawn is independent of previous state.
static func reset() -> void:
	pass
