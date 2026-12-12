class_name AiWorkplace
extends RefCounted
## Until the field exists, the founded family keeps logging. Four lumber builds the first field
## and the family moves onto it. Later strategy is left to the planner.


const FIRST_FIELD := "SlotFarmer"
const FIELD_LUMBER := 4


## True while the first field is still unbuilt, so other slot changes must not drop the logging.
static func guard_startup(player_id: String) -> bool:
	var player := GameState.get_player(player_id)
	if player == null or not player.settlement_founded or Workplace.is_built(player, FIRST_FIELD):
		return false
	if player.get_resource(ResourceConstants.Id.LUMBER) < FIELD_LUMBER:
		if not player.is_slot_active(PlayerConstants.LanghusSlot.LUMBER):
			PlayerCommand.apply(player_id, "langhus_slot_toggle", {
				"slot_id": PlayerConstants.LanghusSlot.LUMBER, "active": true})
		return true
	var built := PlayerCommand.apply(player_id, "build_workplace", {"slot_id": FIRST_FIELD})
	if not built.ok:
		return true
	if player.is_slot_active(PlayerConstants.LanghusSlot.LUMBER):
		PlayerCommand.apply(player_id, "langhus_slot_toggle", {
			"slot_id": PlayerConstants.LanghusSlot.LUMBER, "active": false})
	PlayerCommand.apply(player_id, "langhus_slot_toggle", {"slot_id": FIRST_FIELD, "active": true})
	return false


## After other plans, a short food store puts someone back on a field that is already built.
static func keep_the_field(player_id: String) -> void:
	var player := GameState.get_player(player_id)
	if player == null or not player.settlement_founded or not Workplace.is_built(player, FIRST_FIELD):
		return
	var pop := maxi(player.langhus_population, 0)
	if pop == 0:
		return
	if SettlementEconomy.food_in(player.resources) >= pop * SettlementEconomy.FOOD_PER_FAMILY_PER_YEAR:
		return
	for slot_id in player.active_langhus_slots:
		if str(ResourceConstants.SLOT_TO_RESOURCE_ID.get(slot_id, "")) == ResourceConstants.Id.CROPS:
			return
	if player.active_langhus_slots.size() >= pop:
		var drop := ""
		for slot_id in player.active_langhus_slots.keys():
			if str(ResourceConstants.SLOT_TO_RESOURCE_ID.get(slot_id, "")) != ResourceConstants.Id.CROPS:
				drop = str(slot_id)
				break
		if drop.is_empty():
			return
		PlayerCommand.apply(player_id, "langhus_slot_toggle", {"slot_id": drop, "active": false})
	staff(player_id, FIRST_FIELD)


## Build a paid workplace when it is missing and affordable, then staff it. Never staff an unbuilt slot.
## Respects lumber/planks reserved for the sticky investment goal (#188).
static func staff(player_id: String, slot_id: String) -> bool:
	var player := GameState.get_player(player_id)
	if player == null or not Workplace.is_known(slot_id):
		return false
	if not Workplace.can_staff(player, slot_id):
		var goal := str(player.ai_investment_goal)
		if not goal.is_empty() and goal != slot_id:
			for rid in Workplace.cost_of(slot_id):
				if AiInvestment.spendable(player, goal, str(rid)) < int(Workplace.cost_of(slot_id)[rid]):
					return false
		var built := PlayerCommand.apply(player_id, "build_workplace", {"slot_id": slot_id})
		if not built.ok:
			return false
	var result := PlayerCommand.apply(player_id, "langhus_slot_toggle", {"slot_id": slot_id, "active": true})
	return bool(result.ok)
