class_name AiInvestment
extends RefCounted
## Sticky workplace / housing goals, material reserves and net production value (#188 / #182 §7).
## Numbers come from Workplace, SettlementEconomy and ResourceConstants — not duplicated tables.


const GOAL_LONGHOUSE := "longhouse"


## Expected output units next turn if the slot is staffed and has inputs (sailmaker uses cloth).
static func expected_output(slot_id: String, resources: Dictionary) -> int:
	if slot_id == PlayerConstants.LanghusSlot.SAILMAKER:
		return SettlementEconomy.sail_units(int(resources.get(ResourceConstants.Id.CLOTH, 0)))
	if not AiSlotPlanner.has_inputs(slot_id, resources):
		return 0
	return SettlementEconomy.RESOURCES_PER_SLOT_PER_TURN


## Monthly net value = output×value − input×value. value_of(rid) -> float.
static func monthly_net_value(slot_id: String, resources: Dictionary, value_of: Callable) -> float:
	var rid: String = str(ResourceConstants.SLOT_TO_RESOURCE_ID.get(slot_id, ""))
	if rid.is_empty() or rid == ResourceConstants.Id.HONOR:
		return 0.0
	var out_n := expected_output(slot_id, resources)
	if out_n <= 0 and not ResourceConstants.SLOT_INPUT.get(slot_id, {}).is_empty():
		# Score as if inputs will be supplied (planning); still use full rate for raw slots.
		out_n = SettlementEconomy.RESOURCES_PER_SLOT_PER_TURN
		if slot_id == PlayerConstants.LanghusSlot.SAILMAKER:
			out_n = ResourceConstants.SAIL_UNITS_PER_TURN
	var revenue: float = float(out_n) * float(value_of.call(rid))
	var cost: float = 0.0
	var inputs: Dictionary = ResourceConstants.SLOT_INPUT.get(slot_id, {})
	for in_rid in inputs:
		cost += float(inputs[in_rid]) * float(value_of.call(str(in_rid)))
	return revenue - cost


## 12 months of expected net minus local value of the build cost. Free slots: just 12×net.
static func build_score(slot_id: String, resources: Dictionary, value_of: Callable) -> float:
	var net := monthly_net_value(slot_id, resources, value_of)
	if Workplace.is_free(slot_id):
		return 12.0 * net
	var spend: float = 0.0
	for rid in Workplace.cost_of(slot_id):
		spend += float(Workplace.cost_of(slot_id)[rid]) * float(value_of.call(str(rid)))
	return 12.0 * net - spend


## Full material cost still reserved for the sticky goal (empty when built / unknown).
## Amounts are the unpaid build cost; stock above that is spendable elsewhere.
static func goal_materials(player: Player, goal: String) -> Dictionary:
	if player == null or goal.is_empty():
		return {}
	if goal == GOAL_LONGHOUSE:
		if Longhouse.has_room(player):
			return {}
		return {ResourceConstants.Id.LUMBER: Longhouse.lumber_cost()}
	if not Workplace.is_known(goal):
		return {}
	if Workplace.is_built(player, goal) or Workplace.is_free(goal):
		return {}
	var out := {}
	for rid in Workplace.cost_of(goal):
		out[str(rid)] = int(Workplace.cost_of(goal)[rid])
	return out


## Resources reserved for the goal (must not be spent elsewhere).
static func reserved_resources(player: Player, goal: String) -> Dictionary:
	return goal_materials(player, goal)


## Spendable amount of rid after subtracting the goal reserve.
static func spendable(player: Player, goal: String, rid: String) -> int:
	var have := player.get_resource(rid) if player else 0
	var reserved: Dictionary = reserved_resources(player, goal)
	return maxi(0, have - int(reserved.get(rid, 0)))


static func is_goal_complete(player: Player, goal: String) -> bool:
	if player == null or goal.is_empty():
		return true
	if goal == GOAL_LONGHOUSE:
		return Longhouse.has_room(player)
	if Workplace.is_free(goal):
		return player.is_slot_active(goal)
	return Workplace.is_built(player, goal) and player.is_slot_active(goal)


static func is_goal_impossible(player: Player, goal: String) -> bool:
	if player == null or goal.is_empty():
		return true
	if goal == GOAL_LONGHOUSE:
		return not player.settlement_founded
	return not Workplace.is_known(goal)


## Prefer sticky goal; else best positive build_score among unbuilt paid slots (stable slot id ties).
static func pick_workplace_goal(player: Player, value_of: Callable) -> String:
	if player == null or not player.settlement_founded:
		return ""
	var current := str(player.ai_investment_goal)
	if not current.is_empty() and not is_goal_complete(player, current) and not is_goal_impossible(player, current):
		return current
	var best := ""
	var best_score := 0.0
	for slot_id in ResourceConstants.SLOT_TO_RESOURCE_ID:
		var sid := str(slot_id)
		if Workplace.is_free(sid) or Workplace.is_built(player, sid):
			continue
		var score := build_score(sid, player.resources, value_of)
		if score <= 0.0:
			continue
		if score > best_score or (is_equal_approx(score, best_score) and (best.is_empty() or sid < best)):
			best_score = score
			best = sid
	return best


## Staff or build toward the goal; activate a raw input slot when refined inputs are missing.
static func pursue(player_id: String) -> void:
	var player := GameState.get_player(player_id)
	if player == null or not player.settlement_founded:
		return
	var value_of := func(rid: String) -> float:
		return PlayerValueModel.get_subjective_value(player_id, rid)
	var goal := pick_workplace_goal(player, value_of)
	if goal != str(player.ai_investment_goal):
		player.ai_investment_goal = goal
		if not goal.is_empty():
			ObserverLog.log_player(player_id, "  [AI Investering] '%s' mål=%s" % [
				GameState.get_player_display_name(player_id), goal])
	if goal.is_empty() or is_goal_complete(player, goal):
		if is_goal_complete(player, goal):
			player.ai_investment_goal = ""
		return
	if goal == GOAL_LONGHOUSE:
		return  # AiHousing owns the upgrade action; reserve is via ai_investment_goal.
	var mats := goal_materials(player, goal)
	var missing := false
	for rid in mats:
		if player.get_resource(str(rid)) < int(mats[rid]):
			missing = true
			break
	if missing:
		_produce_for_materials(player_id, player, mats)
		return
	if not Workplace.is_built(player, goal) and not Workplace.is_free(goal):
		var built := PlayerCommand.apply(player_id, "build_workplace", {"slot_id": goal})
		if not built.ok:
			ObserverLog.log_player(player_id, "  [AI Investering] '%s' avviser bygg %s (%s)" % [
				GameState.get_player_display_name(player_id), goal, str(built.get("reason", "?"))])
			return
		ObserverLog.log_player(player_id, "  [AI Investering] '%s' bygger %s" % [
			GameState.get_player_display_name(player_id), goal])
	if not AiSlotPlanner.has_inputs(goal, player.resources):
		_produce_inputs_for_slot(player_id, player, goal)
		return
	_ensure_staff_capacity(player_id, player, goal)
	if AiWorkplace.staff(player_id, goal):
		ObserverLog.log_player(player_id, "  [AI Investering] '%s' bemanner %s" % [
			GameState.get_player_display_name(player_id), goal])
		player.ai_investment_goal = ""


static func _ensure_staff_capacity(player_id: String, player: Player, goal: String) -> void:
	var pop := maxi(player.langhus_population, 0)
	if player.active_langhus_slots.size() < pop or player.is_slot_active(goal):
		return
	var food := SettlementEconomy.food_in(player.resources)
	var need_food := food < pop * (SettlementEconomy.FOOD_PER_FAMILY_PER_YEAR / 2)
	for sid in player.active_langhus_slots.keys():
		var slot := str(sid)
		if slot == goal:
			continue
		var produced := str(ResourceConstants.SLOT_TO_RESOURCE_ID.get(slot, ""))
		if need_food and produced == ResourceConstants.Id.CROPS:
			continue
		PlayerCommand.apply(player_id, "langhus_slot_toggle", {"slot_id": slot, "active": false})
		return


static func _produce_for_materials(player_id: String, player: Player, mats: Dictionary) -> void:
	if mats.has(ResourceConstants.Id.LUMBER) or mats.has(ResourceConstants.Id.PLANKS):
		if not player.is_slot_active(PlayerConstants.LanghusSlot.LUMBER):
			AiWorkplace.staff(player_id, PlayerConstants.LanghusSlot.LUMBER)
		if mats.has(ResourceConstants.Id.PLANKS) and Workplace.can_staff(player, "SlotCarpenter"):
			AiWorkplace.staff(player_id, "SlotCarpenter")


static func _produce_inputs_for_slot(player_id: String, player: Player, slot_id: String) -> void:
	var inputs: Dictionary = ResourceConstants.SLOT_INPUT.get(slot_id, {})
	for rid in inputs:
		var raw: String = str(ResourceConstants.REFINED_TO_INPUT.get(str(rid), ""))
		if raw.is_empty():
			continue
		for sid in ResourceConstants.SLOT_TO_RESOURCE_ID:
			if str(ResourceConstants.SLOT_TO_RESOURCE_ID[sid]) == raw:
				AiWorkplace.staff(player_id, str(sid))
				return
