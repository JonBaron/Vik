extends RefCounted
class_name Events
## Ship-arrived event dispatcher. Each type lives in its own file under game_engine/event/.

## Share of outside-ship visits that bring settlers (WorkSeekers): how small settlements grow.
const SETTLER_CHANCE := 0.5


## Generate a ship_arrived event for a unit that is at goal. Call from GameState.advance_turn for units at goal without event.
## target_player_id: the player whose base the ship arrived at (receives the event).
## Returns event dict: { type, title, body, data, target_player_id }.
static func generate_ship_arrived_event(unit: ShipUnit, target_player_id: String = "human") -> Dictionary:
	var ev: Dictionary
	var is_outside: bool = unit.is_outside
	if is_outside:
		if randf() < SETTLER_CHANCE:
			ev = WorkSeekersEvent.generate(target_player_id)
			if not ev.is_empty():
				return ev
		# Fremmed skip: prefer trade (handel) when possible
		ev = TradeEvent.generate(unit, target_player_id)
		if not ev.is_empty():
			return ev
		# Fallback to Raid/WorkSeekers if target has nothing to trade
	var r := randf()
	if r < 0.20:
		ev = RaidEvent.generate()
		if not ev.is_empty():
			ev["target_player_id"] = target_player_id
			return ev
	if r < 0.40:
		ev = WorkSeekersEvent.generate(target_player_id)
		if not ev.is_empty():
			return ev
	if not is_outside:
		ev = TradeEvent.generate(unit, target_player_id)
		if not ev.is_empty():
			return ev
	return {}


## Apply the player's choice (yes/no) for the unit's event. Sets unit.event_resolved = true.
## target_player_id: the player whose base the ship arrived at (from event.target_player_id).
static func apply_event_choice(unit: ShipUnit, choice: String, target_player_id: String = "human") -> void:
	if unit.event_resolved or not unit.has_event():
		return
	unit.event_resolved = true
	var ev: Dictionary = unit.event
	if ev.is_empty():
		return
	var tid: String = ev.get("target_player_id", target_player_id)
	if tid.is_empty():
		tid = target_player_id
	var ev_type: String = ev.get("type", "")
	match ev_type:
		"Raiders":
			RaidEvent.apply(unit, tid)
		"WorkSeekers":
			WorkSeekersEvent.apply(tid, ev, choice)
		"Trade":
			TradeEvent.apply(unit, ev, choice, tid)
		_:
			pass


## Wrappers kept for tests that call the private helpers directly.
static func _generate_trade_event(unit: ShipUnit, target_player_id: String) -> Dictionary:
	return TradeEvent.generate(unit, target_player_id)


static func _generate_raid_event() -> Dictionary:
	return RaidEvent.generate()


static func _generate_work_seekers_event(target_player_id: String) -> Dictionary:
	return WorkSeekersEvent.generate(target_player_id)


static func _apply_raid(unit: ShipUnit, target_player_id: String) -> void:
	RaidEvent.apply(unit, target_player_id)


static func _apply_work_seekers(target_player_id: String, ev: Dictionary, choice: String) -> void:
	WorkSeekersEvent.apply(target_player_id, ev, choice)
