extends RefCounted
class_name Events
## Event system for ship-arrived events (e.g. Trade). Generate in GameState when ship at goal; resolve in World on Yes/No.

const Resources = preload("res://game_engine/economy/resources.gd")
const ResourceConstants = preload("res://game_engine/economy/resource_constants.gd")


## Generate a ship_arrived event for a unit that is at goal. Call from GameState.advance_turn for units at goal without event.
## target_player_id: the player whose base the ship arrived at (receives the event).
## Returns event dict: { type, title, body, data, target_player_id }.
static func generate_ship_arrived_event(_unit: Dictionary, target_player_id: String = "human") -> Dictionary:
	var r := randf()
	var ev: Dictionary
	if r < 0.20:
		ev = _generate_raid_event()
		if not ev.is_empty():
			ev["target_player_id"] = target_player_id
			return ev
	if r < 0.40:
		ev = _generate_work_seekers_event(target_player_id)
		if not ev.is_empty():
			return ev
	ev = _generate_trade_event(target_player_id)
	if not ev.is_empty():
		return ev
	return {}


static func _generate_trade_event(target_player_id: String) -> Dictionary:
	var all_resources: Array = Resources.get_all()
	if all_resources.is_empty():
		return {}
	var resource_ids: Array[String] = []
	for rt in all_resources:
		resource_ids.append(rt.id)
	# Pick a resource the target player has (amount > 0)
	var player_amounts: Array[Dictionary] = []
	for rid in resource_ids:
		var amount: int = GameState.get_player_resource(target_player_id, rid)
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
		"data": {"resource_from": resource_from, "resource_to": resource_to, "amount": half},
		"target_player_id": target_player_id
	}


static func _generate_raid_event() -> Dictionary:
	return {
		"type": "Raiders",
		"title": "Plyndrere",
		"body": "Skipet viser seg å være plyndrere. De tar alt de kommer over.",
		"data": {}
	}


static func _generate_work_seekers_event(target_player_id: String) -> Dictionary:
	# Resources they want in exchange for a worker (anything except food/crops)
	var all_resources: Array = Resources.get_all()
	var resource_ids: Array[String] = []
	for rt in all_resources:
		if rt.id != ResourceConstants.Id.CROPS:
			resource_ids.append(rt.id)
	if resource_ids.is_empty():
		return {}
	# What does the player have (non-food)?
	var player_offers: Array[Dictionary] = []
	for rid in resource_ids:
		var amount: int = GameState.get_player_resource(target_player_id, rid)
		if amount > 0:
			var take_amount: int = maxi(1, amount / 2)
			player_offers.append({"id": rid, "amount": take_amount})
	if player_offers.is_empty():
		return {}
	# Pick 1–3 resource types to request (random subset)
	var num_wanted: int = mini(player_offers.size(), 1 + randi() % 3)
	var shuffled: Array = player_offers.duplicate()
	shuffled.shuffle()
	var requested: Array = shuffled.slice(0, num_wanted)
	# Build description
	var parts: Array[String] = []
	for entry in requested:
		parts.append("%d %s" % [entry.amount, _resource_name(entry.id)])
	var body: String = "Reisende tilbyr seg å arbeide i langhuset ditt. De vil ha %s i bytte mot at en av dem blir. Vil du ta imot dem?" % [", ".join(parts)]
	return {
		"type": "WorkSeekers",
		"title": "Folk søker ly",
		"body": body,
		"data": {"resources": requested},
		"target_player_id": target_player_id
	}


static func _resource_name(resource_id: String) -> String:
	var rt = Resources.get_by_id(resource_id)
	if rt:
		return rt.name
	return resource_id


## Apply the player's choice (yes/no) for the unit's event. Sets unit["event_resolved"] = true.
## target_player_id: the player whose base the ship arrived at (from event.target_player_id).
static func apply_event_choice(unit: Dictionary, choice: String, target_player_id: String = "human") -> void:
	unit["event_resolved"] = true
	var ev = unit.get("event")
	if not ev or not (ev is Dictionary) or ev.is_empty():
		return
	var tid: String = ev.get("target_player_id", target_player_id)
	if tid.is_empty():
		tid = target_player_id
	var ev_type: String = ev.get("type", "")
	if ev_type == "Raiders":
		_apply_raid(tid)
		return
	if ev_type == "WorkSeekers":
		_apply_work_seekers(tid, ev, choice)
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
	if GameState.get_player_resource(tid, from_id) < amount:
		return
	GameState.remove_player_resource(tid, from_id, amount)
	GameState.add_player_resource(tid, to_id, amount)
	print("Events: Trade accepted – %d %s for %d %s (player %s)" % [amount, from_id, amount, to_id, tid])


static func _apply_raid(target_player_id: String) -> void:
	var all_resources: Array = Resources.get_all()
	var loot_parts: Array[String] = []
	for rt in all_resources:
		var amount: int = GameState.get_player_resource(target_player_id, rt.id)
		if amount > 0:
			GameState.remove_player_resource(target_player_id, rt.id, amount)
			loot_parts.append("%d %s" % [amount, rt.name])
	var loot_str: String = ", ".join(loot_parts) if not loot_parts.is_empty() else "ingenting (tomt lager)"
	var raid_name: String = _display_name(target_player_id)
	ObserverLog.log("    [Raid] '%s' mistet: %s" % [raid_name, loot_str])


static func _apply_work_seekers(target_player_id: String, ev: Dictionary, choice: String) -> void:
	if choice != "yes":
		return
	var data: Dictionary = ev.get("data", {})
	var resources: Array = data.get("resources", [])
	# Verify player still has enough of each resource, then deduct
	for entry in resources:
		var rid: String = entry.get("id", "")
		var amount: int = int(entry.get("amount", 0))
		if rid.is_empty() or amount <= 0:
			continue
		var have: int = GameState.get_player_resource(target_player_id, rid)
		if have < amount:
			return
	for entry in resources:
		var rid: String = entry.get("id", "")
		var amount: int = int(entry.get("amount", 0))
		if rid.is_empty() or amount <= 0:
			continue
		GameState.remove_player_resource(target_player_id, rid, amount)
	# +1 population
	var old_pop: int = GameState.get_player_langhus_population(target_player_id)
	GameState.set_player_langhus_population(target_player_id, old_pop + 1)
	# Activate one new langhus slot for the new worker (using the correct player)
	var slot_ids: Array = []
	for sid in ResourceConstants.SLOT_TO_RESOURCE_ID:
		if not GameState.get_player(target_player_id).get("active_langhus_slots", {}).has(sid):
			slot_ids.append(sid)
	var chosen_slot: String = ""
	if not slot_ids.is_empty():
		chosen_slot = slot_ids[randi() % slot_ids.size()]
		GameState.set_player_langhus_slot_active(target_player_id, chosen_slot, true)
	var new_pop: int = old_pop + 1
	var ws_name: String = _display_name(target_player_id)
	ObserverLog.log("    [Arbeidssøkere] '%s': befolkning %d → %d, ny slot: %s" % [ws_name, old_pop, new_pop, chosen_slot if chosen_slot != "" else "ingen ledig"])


static func _display_name(player_id: String) -> String:
	for p in GameSession.players:
		if p.get("id", "") == player_id:
			return p.get("name", player_id)
	return player_id
