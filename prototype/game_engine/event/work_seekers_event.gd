extends RefCounted
class_name WorkSeekersEvent
## Ship-arrived settlers: optional resource payment for +1 population.

const Resources = preload("res://game_engine/economy/resources.gd")
const ResourceConstants = preload("res://game_engine/economy/resource_constants.gd")
const ResourceValues = preload("res://game_engine/economy/resource_values.gd")
const Player = preload("res://game_engine/player/player.gd")


static func generate(target_player_id: String) -> Dictionary:
	var all_resources: Array = Resources.get_all()
	var resource_ids: Array[String] = []
	for rt in all_resources:
		if ResourceValues.is_tradeable(rt.id):
			resource_ids.append(rt.id)
	if resource_ids.is_empty():
		return {}
	var player_offers: Array[Dictionary] = []
	for rid in resource_ids:
		var amount: int = GameState.get_player_resource(target_player_id, rid)
		if amount > 0:
			var take_amount: int = maxi(1, amount / 2)
			player_offers.append({"id": rid, "amount": take_amount})
	var num_wanted: int = mini(player_offers.size(), 1 + randi() % 3)
	var shuffled: Array = player_offers.duplicate()
	shuffled.shuffle()
	var requested: Array = shuffled.slice(0, num_wanted)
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


static func apply(target_player_id: String, ev: Dictionary, choice: String) -> void:
	if choice != "yes":
		return
	var host := GameState.get_player(target_player_id)
	if host == null or not host.settlement_founded:
		return
	var honor: int = GameState.get_player_resource(target_player_id, ResourceConstants.Id.HONOR)
	if not FamilyDemographics.can_found_household(honor):
		ObserverLog.log_player(target_player_id, "    [Arbeidssøkere] '%s' har %d ære, trenger %d – tar ikke imot" % [
			_display_name(target_player_id), honor, FamilyDemographics.NEW_HOUSEHOLD_HONOR])
		return
	if not Longhouse.has_room(host):
		ObserverLog.log_player(target_player_id, "    [Arbeidssøkere] '%s' har fullt langhus (nivå %d) – tar ikke imot" % [
			_display_name(target_player_id), host.longhouse_level])
		return
	var data: Dictionary = ev.get("data", {})
	var resources: Array = data.get("resources", [])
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
	var old_pop: int = GameState.get_player_langhus_population(target_player_id)
	GameState.set_player_langhus_population(target_player_id, old_pop + 1)
	var slot_ids: Array = []
	var target_p = GameState.get_player(target_player_id)
	for sid in ResourceConstants.SLOT_TO_RESOURCE_ID:
		if target_p and not target_p.active_langhus_slots.has(sid) and Workplace.can_staff(target_p, sid):
			slot_ids.append(sid)
	var chosen_slot: String = ""
	if not slot_ids.is_empty():
		chosen_slot = slot_ids[randi() % slot_ids.size()]
		GameState.set_player_langhus_slot_active(target_player_id, chosen_slot, true)
	var new_pop: int = old_pop + 1
	var ws_name: String = _display_name(target_player_id)
	ObserverLog.log_player(target_player_id, "    [Arbeidssøkere] '%s': befolkning %d → %d, ny slot: %s" % [ws_name, old_pop, new_pop, chosen_slot if chosen_slot != "" else "ingen ledig"])


static func _resource_name(resource_id: String) -> String:
	var rt = Resources.get_by_id(resource_id)
	if rt:
		return rt.name
	return resource_id


static func _display_name(player_id: String) -> String:
	for p in GameSession.players:
		var pl = p as Player
		if pl and pl.id == player_id:
			return pl.display_name
	return player_id
