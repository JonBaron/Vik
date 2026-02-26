extends RefCounted
class_name AiEventResolver
## Resolves ship-arrived events for AI players. AI chooses yes/no based on simple logic.
## Call when an AI unit has an unresolved event.

func _init() -> void:
	pass


## Resolve the event for the given unit. Returns the choice made.
func resolve_event(unit: Dictionary, target_player_id: String) -> String:
	var ev = unit.get("event")
	if not ev or not (ev is Dictionary) or ev.is_empty():
		return "no"
	var ev_type: String = ev.get("type", "")
	match ev_type:
		"Trade":
			return _resolve_trade(unit, target_player_id)
		"Raiders":
			return "no"  # Always refuse (raid happens regardless, but we don't "accept")
		"WorkSeekers":
			return "yes"  # AI usually accepts (more population)
		_:
			return "no"


func _resolve_trade(unit: Dictionary, target_player_id: String) -> String:
	var ev = unit.get("event", {})
	var data = ev.get("data", {})
	var resource_from: String = data.get("resource_from", "")
	var resource_to: String = data.get("resource_to", "")
	var amount: int = int(data.get("amount", 0))
	if resource_from.is_empty() or resource_to.is_empty() or amount <= 0:
		return "no"
	var have: int = GameState.get_player_resource(target_player_id, resource_from)
	if have < amount:
		return "no"
	# Simple heuristic: accept if we have surplus (more than 2x amount)
	if have >= amount * 2:
		return "yes"
	# Random otherwise
	return "yes" if randf() < 0.5 else "no"
