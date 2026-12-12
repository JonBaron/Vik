extends RefCounted
class_name Events
## Chooses a ship-arrived event and forwards generate/apply to the type in the table.
## A new event type is a new file plus one row in TYPES and one row in ARRIVALS.

const TradeEventScript = preload("res://game_engine/event/trade_event.gd")
const RaidEventScript = preload("res://game_engine/event/raid_event.gd")
const WorkSeekersEventScript = preload("res://game_engine/event/work_seekers_event.gd")

## Share of outside-ship visits that bring settlers (WorkSeekers): how small settlements grow.
const SETTLER_CHANCE := 0.5

## type name -> script with static generate(unit, target_player_id) and apply(unit, choice, target, ev).
const TYPES = {
	"Trade": TradeEventScript,
	"Raiders": RaidEventScript,
	"WorkSeekers": WorkSeekersEventScript,
}

## Arrival attempts in draw order. phase outside/inside is skipped for the other kind of ship.
## "chance" draws its own randf(); "below" uses the single shared randf() drawn at the first shared row.
const ARRIVALS: Array = [
	{"phase": "outside", "type": "WorkSeekers", "chance": SETTLER_CHANCE},
	{"phase": "outside", "type": "Trade"},
	{"phase": "shared", "type": "Raiders", "below": 0.20},
	{"phase": "shared", "type": "WorkSeekers", "below": 0.40},
	{"phase": "inside", "type": "Trade"},
]


## Generate a ship_arrived event for a unit that is at goal. Call from GameState.advance_turn for units at goal without event.
## target_player_id: the player whose base the ship arrived at (receives the event).
## Returns event dict: { type, title, body, data, target_player_id }.
static func generate_ship_arrived_event(unit: ShipUnit, target_player_id: String = "human") -> Dictionary:
	var is_outside: bool = unit.is_outside
	var shared_roll: float = -1.0
	var rolled_shared: bool = false
	for entry in ARRIVALS:
		var row: Dictionary = entry
		var phase: String = str(row.get("phase", ""))
		if phase == "outside" and not is_outside:
			continue
		if phase == "inside" and is_outside:
			continue
		if phase == "shared":
			if not rolled_shared:
				shared_roll = randf()
				rolled_shared = true
			if row.has("below") and shared_roll >= float(row["below"]):
				continue
		elif row.has("chance"):
			if randf() >= float(row["chance"]):
				continue
		var type_name: String = str(row.get("type", ""))
		var ev: Dictionary = _generate_type(type_name, unit, target_player_id)
		if ev.is_empty():
			continue
		if type_name == "Raiders":
			ev["target_player_id"] = target_player_id
		return ev
	return {}


static func _generate_type(type_name: String, unit: ShipUnit, target_player_id: String) -> Dictionary:
	var script: GDScript = TYPES.get(type_name) as GDScript
	if script == null:
		return {}
	var generated: Variant = script.call("generate", unit, target_player_id)
	return generated if generated is Dictionary else {}


static func _generate_trade_event(unit: ShipUnit, target_player_id: String) -> Dictionary:
	return _generate_type("Trade", unit, target_player_id)


static func _generate_raid_event() -> Dictionary:
	return _generate_type("Raiders", null, "")


static func _generate_work_seekers_event(target_player_id: String) -> Dictionary:
	return _generate_type("WorkSeekers", null, target_player_id)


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
	var script: GDScript = TYPES.get(ev_type) as GDScript
	if script == null:
		return
	script.call("apply", unit, choice, tid, ev)
