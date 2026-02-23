extends RefCounted
class_name Events
## Event system for ship-arrived events (e.g. Trade). Generate in GameState when ship at goal; resolve in World on Yes/No.

const Resources = preload("res://game_engine/economy/resources.gd")
const ResourceConstants = preload("res://game_engine/economy/resource_constants.gd")


## Generate a ship_arrived event for a unit that is at goal. Call from GameState.advance_turn for units at goal without event.
## Returns event dict: { type: String, title: String, body: String, data: Dictionary } or null if none generated.
## 20% Raid, 20% WorkSeekers (take all food, +1 population, random slot), else Trade.
static func generate_ship_arrived_event(unit: Dictionary) -> Dictionary:
	var r := randf()
	if r < 0.20:
		var raid = _generate_raid_event()
		if not raid.is_empty():
			return raid
	if r < 0.40:
		return _generate_work_seekers_event()
	var trade = _generate_trade_event()
	if trade.is_empty():
		return {}
	return trade


static func _generate_trade_event() -> Dictionary:
	var all_resources: Array = Resources.get_all()
	if all_resources.is_empty():
		return {}
	var resource_ids: Array[String] = []
	for rt in all_resources:
		resource_ids.append(rt.id)
	# Pick a resource the player has (amount > 0)
	var player_amounts: Array[Dictionary] = []
	for rid in resource_ids:
		var amount: int = GameState.get_resource(rid)
		if amount > 0:
			player_amounts.append({"id": rid, "amount": amount})
	if player_amounts.is_empty():
		return {}
	var from_entry: Dictionary = player_amounts[randi() % player_amounts.size()]
	var resource_from: String = from_entry.id
	var half: int = maxi(1, from_entry.amount / 2)
	# Pick a different resource to offer
	var others: Array[String] = []
	for rid in resource_ids:
		if rid != resource_from:
			others.append(rid)
	if others.is_empty():
		return {}
	var resource_to: String = others[randi() % others.size()]
	var name_from: String = _resource_name(resource_from)
	var name_to: String = _resource_name(resource_to)
	var title: String = "Handel"
	var body: String = "Fremmede tilbyr å bytte %d %s mot %d %s. Vil du bytte?" % [half, name_from, half, name_to]
	return {
		"type": "Trade",
		"title": title,
		"body": body,
		"data": {"resource_from": resource_from, "resource_to": resource_to, "amount": half}
	}


static func _generate_raid_event() -> Dictionary:
	return {
		"type": "Raiders",
		"title": "Plyndrere",
		"body": "Skipet viser seg å være plyndrere. De tar alt de kommer over.",
		"data": {}
	}


static func _generate_work_seekers_event() -> Dictionary:
	return {
		"type": "WorkSeekers",
		"title": "Folk søker ly",
		"body": "Reisende kommer og ber om ly og mat. De spiser opp maten du har, men en av dem blir og arbeider i langhuset.",
		"data": {}
	}


static func _resource_name(resource_id: String) -> String:
	var rt = Resources.get_by_id(resource_id)
	if rt:
		return rt.name
	return resource_id


## Apply the player's choice (yes/no) for the unit's event. Sets unit["event_resolved"] = true.
static func apply_event_choice(unit: Dictionary, choice: String) -> void:
	unit["event_resolved"] = true
	var ev = unit.get("event")
	if not ev or not (ev is Dictionary) or ev.is_empty():
		return
	var ev_type: String = ev.get("type", "")
	if ev_type == "Raiders":
		_apply_raid()
		return
	if ev_type == "WorkSeekers":
		_apply_work_seekers()
		return
	if ev_type != "Trade":
		return
	if choice != "yes":
		return
	var data = ev.get("data", {})
	var from_id: String = data.get("resource_from", "")
	var to_id: String = data.get("resource_to", "")
	var amount: int = int(data.get("amount", 0))
	if from_id.is_empty() or to_id.is_empty() or amount <= 0:
		return
	if GameState.get_resource(from_id) < amount:
		return
	GameState.remove_resource(from_id, amount)
	GameState.add_resource(to_id, amount)
	print("Events: Trade accepted – %d %s for %d %s" % [amount, from_id, amount, to_id])


static func _apply_raid() -> void:
	var all_resources: Array = Resources.get_all()
	for rt in all_resources:
		var amount: int = GameState.get_resource(rt.id)
		if amount > 0:
			GameState.remove_resource(rt.id, amount)
	print("Events: Raid – all resources taken.")


static func _apply_work_seekers() -> void:
	# Take all food (crops)
	var crops_amount: int = GameState.get_resource(ResourceConstants.Id.CROPS)
	if crops_amount > 0:
		GameState.remove_resource(ResourceConstants.Id.CROPS, crops_amount)
	# +1 population
	GameState.langhus_population += 1
	# Set one random langhus slot to active (the new worker)
	var slot_ids: Array = []
	for sid in ResourceConstants.SLOT_TO_RESOURCE_ID:
		slot_ids.append(sid)
	var chosen_slot: String = ""
	if not slot_ids.is_empty():
		chosen_slot = slot_ids[randi() % slot_ids.size()]
		GameState.set_langhus_slot_active(chosen_slot, true)
	print("Events: Work seekers – food taken, +1 population, slot %s active." % chosen_slot)
