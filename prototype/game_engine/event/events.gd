extends RefCounted
class_name Events
## Event system for ship-arrived events (e.g. Trade). Generate in GameState when ship at goal; resolve in World on Yes/No.

const Resources = preload("res://game_engine/economy/resources.gd")
const ResourceConstants = preload("res://game_engine/economy/resource_constants.gd")
const PlayerValueModel = preload("res://game_engine/economy/player_value_model.gd")
const Player = preload("res://game_engine/player/player.gd")
const ResourceValues = preload("res://game_engine/economy/resource_values.gd")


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
			ev = _generate_work_seekers_event(target_player_id)
			if not ev.is_empty():
				return ev
		# Fremmed skip: prefer trade (handel) when possible
		ev = _generate_trade_event(unit, target_player_id)
		if not ev.is_empty():
			return ev
		# Fallback to Raid/WorkSeekers if target has nothing to trade
	var r := randf()
	if r < 0.20:
		ev = _generate_raid_event()
		if not ev.is_empty():
			ev["target_player_id"] = target_player_id
			return ev
	if r < 0.40:
		ev = _generate_work_seekers_event(target_player_id)
		if not ev.is_empty():
			return ev
	if not is_outside:
		ev = _generate_trade_event(unit, target_player_id)
		if not ev.is_empty():
			return ev
	return {}


## Trade event: ship offers its cargo; target settlement gives their most sellable resource in return.
## cargo_resource / cargo_amount come from the ship (unit.cargo).
## want_resource is what the ship wants from the target (target's lowest subjective value, different from cargo).
static func _generate_trade_event(unit: ShipUnit, target_player_id: String) -> Dictionary:
	# What does the ship carry?
	var cargo: Dictionary = unit.cargo
	var cargo_resource: String = ""
	var cargo_amount: int = 0
	for rid in cargo:
		if cargo[rid] > 0 and ResourceValues.is_tradeable(rid):
			cargo_resource = rid
			cargo_amount = cargo[rid]
			break
	if cargo_resource.is_empty() or cargo_amount <= 0:
		return {}  # Ship has nothing to trade
	# What does the target have to offer? Best to sell (lowest subjective value), excluding cargo type.
	var want_resource: String = PlayerValueModel.get_best_to_sell(target_player_id, 2, [cargo_resource])
	if want_resource.is_empty():
		return {}
	var target_has: int = GameState.get_player_resource(target_player_id, want_resource)
	# Relative commodity values determine an offer, never a currency payment.
	var offered_value: int = ResourceValues.get_base_silver_value(cargo_resource)
	var wanted_value: int = ResourceValues.get_base_silver_value(want_resource)
	var want_amount: int = mini(maxi(1, target_has / 2), unit.cargo_capacity - unit.cargo_total() + cargo_amount)
	want_amount = mini(want_amount, cargo_amount * offered_value / wanted_value)
	if want_amount <= 0:
		return {}
	cargo_amount = ceili(float(want_amount * wanted_value) / float(offered_value))
	if cargo_amount > int(cargo[cargo_resource]) or unit.cargo_total() - cargo_amount + want_amount > unit.cargo_capacity:
		return {}
	var name_cargo: String = _resource_name(cargo_resource)
	var name_want: String = _resource_name(want_resource)
	var body: String = "Fremmede tilbyr %d %s fra skipet sitt mot %d %s. Vil du bytte?" % [cargo_amount, name_cargo, want_amount, name_want]
	return {
		"type": "Trade",
		"title": "Handel",
		"body": body,
		"data": {
			"cargo_resource": cargo_resource,  # What ship offers (from cargo)
			"cargo_amount": cargo_amount,
			"want_resource": want_resource,    # What ship wants (from target)
			"want_amount": want_amount,
			# Legacy aliases so ai_event_resolver still works
			"resource_from": want_resource,
			"resource_to": cargo_resource,
			"amount": want_amount,
		},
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
		if ResourceValues.is_tradeable(rt.id):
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
	# Pick 1–3 resource types to request (random subset); a settlement with nothing to give takes them in for free
	var num_wanted: int = mini(player_offers.size(), 1 + randi() % 3)
	var shuffled: Array = player_offers.duplicate()
	shuffled.shuffle()
	var requested: Array = shuffled.slice(0, num_wanted)
	# Build description
	var parts: Array[String] = []
	for entry in requested:
		parts.append("%d %s" % [entry.amount, _resource_name(entry.id)])
	var body: String = "Reisende tilbyr seg å arbeide i langhuset ditt. De vil ha %s i bytte mot at en av dem blir. Vil du ta imot dem?" % [", ".join(parts)]
	if parts.is_empty():
		body = "Reisende ber om ly og tilbyr seg å arbeide i langhuset ditt. Vil du ta imot dem?"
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
	if ev_type == "Raiders":
		_apply_raid(unit, tid)
		return
	if ev_type == "WorkSeekers":
		_apply_work_seekers(tid, ev, choice)
		return
	if ev_type != "Trade" or choice != "yes":
		return
	var data: Dictionary = ev.get("data", {})
	var cargo_res: String = data.get("cargo_resource", "")
	var cargo_amt: int = int(data.get("cargo_amount", 0))
	var want_res: String = data.get("want_resource", "")
	var want_amt: int = int(data.get("want_amount", 0))
	if not ResourceValues.is_tradeable(cargo_res) or not ResourceValues.is_tradeable(want_res):
		return
	if cargo_res == want_res or cargo_amt <= 0 or want_amt <= 0:
		return
	if GameState.get_player(tid) == null or int(unit.cargo.get(cargo_res, 0)) < cargo_amt:
		return
	if GameState.get_player_resource(tid, want_res) < want_amt:
		return
	if unit.cargo_total() - cargo_amt + want_amt > unit.cargo_capacity:
		return
	# All checks precede mutation; partial cargo remains aboard.
	GameState.remove_player_resource(tid, want_res, want_amt)
	GameState.add_player_resource(tid, cargo_res, cargo_amt)
	unit.cargo[cargo_res] -= cargo_amt
	if unit.cargo[cargo_res] == 0:
		unit.cargo.erase(cargo_res)
	unit.add_cargo(want_res, want_amt)
	unit.voyage_traded = true
	ObserverLog.log("    [Handel] skip gir %d %s, tar %d %s" % [cargo_amt, cargo_res, want_amt, want_res])


## Raid: steal all resources from target, add them to the ship's cargo. Capped at cargo_capacity.
static func _apply_raid(unit: ShipUnit, target_player_id: String) -> void:
	var all_resources: Array = Resources.get_all()
	var loot_parts: Array[String] = []
	for rt in all_resources:
		if rt.id == ResourceConstants.Id.HONOR:
			continue
		var amount: int = GameState.get_player_resource(target_player_id, rt.id)
		if amount > 0:
			var taken: int = unit.add_cargo(rt.id, amount)
			if taken > 0:
				GameState.remove_player_resource(target_player_id, rt.id, taken)
				loot_parts.append("%d %s" % [taken, rt.name])
			if taken < amount:
				break  # Ship full
	var loot_str: String = ", ".join(loot_parts) if not loot_parts.is_empty() else "ingenting (tomt lager)"
	var raid_name: String = _display_name(target_player_id)
	ObserverLog.log("    [Raid] '%s' mistet: %s" % [raid_name, loot_str])


static func _apply_work_seekers(target_player_id: String, ev: Dictionary, choice: String) -> void:
	if choice != "yes":
		return
	var host := GameState.get_player(target_player_id)
	if host == null or not host.settlement_founded:
		return
	var honor: int = GameState.get_player_resource(target_player_id, ResourceConstants.Id.HONOR)
	if not FamilyDemographics.can_found_household(honor):
		ObserverLog.log("    [Arbeidssøkere] '%s' har %d ære, trenger %d – tar ikke imot" % [
			_display_name(target_player_id), honor, FamilyDemographics.NEW_HOUSEHOLD_HONOR])
		return
	var data: Dictionary = ev.get("data", {})
	var resources: Array = data.get("resources", [])
	# Verify player still has enough of each resource, then deduct
	for entry in resources:
		var rid: String = entry.get("id", "")
		var amount: int = int(entry.get("amount", 0))
		if not ResourceValues.is_tradeable(rid) or amount <= 0:
			return
		var have: int = GameState.get_player_resource(target_player_id, rid)
		if have < amount:
			return
	for entry in resources:
		var rid: String = entry.get("id", "")
		var amount: int = int(entry.get("amount", 0))
		if not ResourceValues.is_tradeable(rid) or amount <= 0:
			return
		GameState.remove_player_resource(target_player_id, rid, amount)
	# +1 population
	var old_pop: int = GameState.get_player_langhus_population(target_player_id)
	GameState.set_player_langhus_population(target_player_id, old_pop + 1)
	# Activate one new langhus slot for the new worker (using the correct player)
	var slot_ids: Array = []
	var target_p = GameState.get_player(target_player_id)
	for sid in ResourceConstants.SLOT_TO_RESOURCE_ID:
		if target_p and not target_p.active_langhus_slots.has(sid):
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
		var pl = p as Player
		if pl and pl.id == player_id:
			return pl.display_name
	return player_id
