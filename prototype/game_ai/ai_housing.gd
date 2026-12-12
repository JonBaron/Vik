class_name AiHousing
extends RefCounted
## Until the planner in #188: a full house with honor and a food reserve saves five lumber for one more level.
## The lumber is cut at home. Nothing is bought, and the field stays while another workplace can move.


const FOOD_PER_NEXT_FAMILY := 4


static func consider(player_id: String) -> void:
	var player := GameState.get_player(player_id)
	if player == null or not player.settlement_founded or Longhouse.has_room(player):
		return
	if not FamilyDemographics.can_found_household(FamilyDemographics.settlement_honor(player)):
		return
	var pop := maxi(player.langhus_population, 0)
	var reserve := FOOD_PER_NEXT_FAMILY * (pop + 1)
	if SettlementEconomy.food_in(player.resources) < reserve:
		return
	# Housing becomes the sticky goal so workplace spend respects the lumber reserve (#188).
	var workplace_goal := str(player.ai_investment_goal)
	if not workplace_goal.is_empty() and workplace_goal != AiInvestment.GOAL_LONGHOUSE:
		if not AiInvestment.goal_materials(player, workplace_goal).is_empty():
			return
	player.ai_investment_goal = AiInvestment.GOAL_LONGHOUSE
	if player.get_resource(ResourceConstants.Id.LUMBER) >= Longhouse.lumber_cost():
		PlayerCommand.apply(player_id, "upgrade_longhouse")
		player.ai_investment_goal = ""
		return
	if player.is_slot_active(PlayerConstants.LanghusSlot.LUMBER):
		return
	if player.active_langhus_slots.size() >= pop:
		var drop := _slot_to_free(player)
		if drop.is_empty():
			return
		PlayerCommand.apply(player_id, "langhus_slot_toggle", {"slot_id": drop, "active": false})
	PlayerCommand.apply(player_id, "langhus_slot_toggle", {"slot_id": PlayerConstants.LanghusSlot.LUMBER, "active": true})


static func _slot_to_free(player: Player) -> String:
	var farmer := PlayerConstants.LanghusSlot.FARMER
	var other := ""
	for slot_id in player.active_langhus_slots.keys():
		var sid := str(slot_id)
		if sid != farmer:
			other = sid
			break
	if not other.is_empty():
		return other
	if player.is_slot_active(farmer):
		return farmer
	return ""
