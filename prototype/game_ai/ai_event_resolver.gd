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
	var choice: String
	match ev_type:
		"Trade":
			choice = _resolve_trade(unit, target_player_id)
		"Raiders":
			choice = "no"  # AI refuses; raid happens regardless
		"WorkSeekers":
			choice = "yes"  # AI usually accepts more population
		_:
			choice = "no"
	_log_event_effect(ev_type, ev.get("data", {}), choice, target_player_id)
	return choice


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
		print("    [Trade] %s has %d %s, needs %d → refuse" % [target_player_id, have, resource_from, amount])
		return "no"
	if have >= amount * 2:
		return "yes"
	return "yes" if randf() < 0.5 else "no"


func _log_event_effect(ev_type: String, data: Dictionary, choice: String, target_player_id: String) -> void:
	match ev_type:
		"Trade":
			var r_from: String = data.get("resource_from", "?")
			var r_to: String = data.get("resource_to", "?")
			var amount: int = int(data.get("amount", 0))
			if choice == "yes":
				print("    [Trade effect] %s gives %d %s, receives %d %s" % [target_player_id, amount, r_from, amount, r_to])
			else:
				print("    [Trade effect] %s refused trade (%s)" % [target_player_id, r_from])
		"Raiders":
			var loot: int = int(data.get("loot_amount", 0))
			var loot_res: String = data.get("loot_resource", "?")
			print("    [Raiders effect] %s raided — loses %d %s" % [target_player_id, loot, loot_res])
		"WorkSeekers":
			if choice == "yes":
				print("    [WorkSeekers effect] %s accepts workers (+1 population)" % target_player_id)
			else:
				print("    [WorkSeekers effect] %s refused work seekers" % target_player_id)
		_:
			print("    [Event '%s'] %s → %s (no known effect logged)" % [ev_type, target_player_id, choice])
