extends RefCounted
class_name AiSlotPlanner
## Which langhus slot an idle AI family takes. Data in, data out, so it can be tested without a world.

const ResourceConstants = preload("res://game_engine/economy/resource_constants.gd")


## An inactive slot that can produce this turn: farms only when open (open_farms), refined slots only
## with their inputs in stock. Picks the resource with the highest value (resource id -> value per
## unit); ties go to the first slot in ResourceConstants.SLOT_TO_RESOURCE_ID. "" when none.
static func pick_slot_for_idle(active: Dictionary, open_farms: Array, resources: Dictionary, values: Dictionary) -> String:
	var best_slot := ""
	var best_value := -INF
	for slot_id in ResourceConstants.SLOT_TO_RESOURCE_ID:
		if slot_id == "SlotJarl" or active.get(slot_id, false):
			continue
		if slot_id in ResourceConstants.FARMER_SLOTS and slot_id not in open_farms:
			continue
		if not has_inputs(slot_id, resources):
			continue
		var rid: String = ResourceConstants.SLOT_TO_RESOURCE_ID[slot_id]
		var value: float = values.get(rid, 0.0)
		if value > best_value:
			best_value = value
			best_slot = slot_id
	return best_slot


static func has_inputs(slot_id: String, resources: Dictionary) -> bool:
	var inputs: Dictionary = ResourceConstants.SLOT_INPUT.get(slot_id, {})
	for rid in inputs:
		var have: int = resources.get(rid, 0)
		if have < int(inputs[rid]):
			return false
	return true
