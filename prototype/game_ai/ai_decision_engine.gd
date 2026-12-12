extends RefCounted
class_name AiDecisionEngine
## Per-turn decision making for AI players. Determines langhus slots, event choices, etc.
## Simplified first iteration: mainly handles event resolution.

const ResourceConstants = preload("res://game_engine/economy/resource_constants.gd")
const BuildingConstants = preload("res://game_engine/buildings/building_constants.gd")
const Player = preload("res://game_engine/player/player.gd")
const PlayerValueModel = preload("res://game_engine/economy/player_value_model.gd")
const ResourceValues = preload("res://game_engine/economy/resource_values.gd")
const Resources = preload("res://game_engine/economy/resources.gd")

## Food sufficient: if food (crops and fish) >= pop * this (half a year of food), AI stops adding farmers and may swap
## farmer slots to shipbuilding.
const FOOD_BUFFER_PER_FAMILY := SettlementEconomy.FOOD_PER_FAMILY_PER_YEAR / 2
## Ship resources → slot that produces them. AI switches to produce what it lacks.
const SHIP_RESOURCE_TO_SLOT: Dictionary = {
	"planks": "SlotCarpenter",
	"iron": "SlotSmith",
	"ship_parts": "SlotShipbuilder",
	"cloth": "SlotWeaver",
	"sail": "SlotSailmaker",
}
## Raw input → slots that produce it (AI produces raw first when refined slot lacks inputs).
const INPUT_TO_SLOTS: Dictionary = {
	ResourceConstants.Id.LUMBER: ["SlotLumber", "SlotLumber2"],
	ResourceConstants.Id.WOOL: ["SlotHearder"],
	ResourceConstants.Id.BOG_IRON: ["SlotBogiron"],
}
## Market value below base * this = consider swapping to produce something else.
const LOW_MARKET_VALUE_THRESHOLD := 0.5

var _resolver: AiEventResolver


func _init() -> void:
	_resolver = AiEventResolver.new()


## If food is low, activate an extra farmer slot (swap out a non-crop slot if at capacity).
func _adjust_slots_for_food(player_id: String) -> void:
	var p = GameState.get_player(player_id)
	var food: int = SettlementEconomy.food_in(p.resources) if p else 0
	var pop: int = GameState.get_player_langhus_population(player_id)
	if pop <= 0:
		return
	if food >= pop * FOOD_BUFFER_PER_FAMILY:
		return  # Enough food for N turns – don't add more farmers
	var slots: Dictionary = p.active_langhus_slots if p else {}
	var farms := SettlementEconomy.farmer_slots(pop)
	var farmer_count: int = 0
	for sid in farms:
		if slots.get(sid, false):
			farmer_count += 1
	if farmer_count >= farms.size():
		return
	var slot_to_activate: String = ""
	for sid in farms:
		if not slots.get(sid, false):
			slot_to_activate = sid
			break
	if slot_to_activate.is_empty():
		return
	var owner := GameState.get_player(player_id)
	if owner != null and not Workplace.can_staff(owner, slot_to_activate):
		if not PlayerCommand.apply(player_id, "build_workplace", {"slot_id": slot_to_activate}).ok:
			return
	var at_capacity: bool = slots.size() >= pop
	var swap_out: String = ""
	if at_capacity:
		var non_crop: Array[String] = []
		for sid in slots:
			if ResourceConstants.SLOT_TO_RESOURCE_ID.get(sid, "") != ResourceConstants.Id.CROPS:
				non_crop.append(sid)
		if non_crop.is_empty():
			return
		swap_out = non_crop[randi() % non_crop.size()]
		GameState.perform_action(player_id, "langhus_slot_toggle", {"slot_id": swap_out, "active": false})
	AiWorkplace.staff(player_id, slot_to_activate)
	var swap_str: String = " (bytter ut %s)" % swap_out if not swap_out.is_empty() else ""
	ObserverLog.log_player(player_id, "  [AI Produksjon] '%s' prioriterer mat – aktiverer %s%s (mat=%d, folk=%d, trenger %d)" % [
		GameState.get_player_display_name(player_id), slot_to_activate, swap_str, food, pop, pop * FOOD_BUFFER_PER_FAMILY])


## If AI lacks resources for shipbuilding, switch a slot to produce what's missing.
## May swap out crop slots when food buffer is sufficient (food >= pop * FOOD_BUFFER_PER_FAMILY).
## Understands production chain: if refined slot lacks inputs, activate raw slot first (lumber→planks, bog_iron→iron, etc.).
func _adjust_slots_for_shipbuilding(player_id: String) -> void:
	var p = GameState.get_player(player_id)
	if p == null:
		return
	var res: Dictionary = p.resources
	var owned_roms: Array = []
	var home_idx := -1
	for i in GameSession.players.size():
		if GameState.get_player_id_at_index(i) == player_id:
			home_idx = i
			break
	if home_idx >= 0:
		for unit in GameState.get_player_ships(home_idx):
			owned_roms.append(unit.rom)
	var honor := int(res.get(ResourceConstants.Id.HONOR, 0))
	var prefer_rowboat := SettlementEconomy.food_in(res) < maxi(p.langhus_population, 0) * SettlementEconomy.FOOD_PER_FAMILY_PER_YEAR
	var planned := BuildingConstants.choose_ai_ship_rom(BuildingConstants.MAX_SHIP_ROM, honor, owned_roms,
		FamilyCrew.crew_households(p, GameState.tick_count), prefer_rowboat)
	var need_rom := planned if planned > 0 else BuildingConstants.MIN_SHIP_ROM
	var cost: Dictionary = BuildingConstants.get_ship_cost(need_rom, true)
	if GameState.has_player_resources(player_id, cost):
		return
	var food: int = SettlementEconomy.food_in(res)
	var pop: int = GameState.get_player_langhus_population(player_id)
	var can_swap_crop_slots: bool = pop > 0 and food >= pop * FOOD_BUFFER_PER_FAMILY
	var worst_rid: String = ""
	var worst_gap: int = 0
	for rid in cost:
		var have: int = res.get(rid, 0)
		var need: int = cost[rid]
		var gap: int = maxi(0, need - have)
		if gap <= worst_gap:
			continue
		worst_gap = gap
		worst_rid = rid
	if worst_rid.is_empty():
		return
	var slot_to_activate: String = ""
	var target_rid: String = worst_rid
	var refined_slot: String = SHIP_RESOURCE_TO_SLOT.get(worst_rid, "")
	if not refined_slot.is_empty() and GameState.has_slot_inputs(player_id, refined_slot):
		slot_to_activate = refined_slot
	else:
		# Lacks inputs for refined slot – produce raw material first
		var input_rid: String = ResourceConstants.REFINED_TO_INPUT.get(worst_rid, "")
		if not input_rid.is_empty():
			var raw_slots: Array = INPUT_TO_SLOTS.get(input_rid, [])
			for rs in raw_slots:
				var pl = GameState.get_player(player_id)
				if pl and not pl.is_slot_active(rs):
					slot_to_activate = rs
					target_rid = input_rid
					break
	if slot_to_activate.is_empty():
		return
	var slots: Dictionary = p.active_langhus_slots if p else {}
	if slots.get(slot_to_activate, false):
		return
	var at_capacity: bool = slots.size() >= pop
	var swap_out: String = ""
	var swap_missing_input: bool = false
	if at_capacity:
		# First: swap out a refined slot that can't produce (missing inputs) – it yields 0 anyway
		for sid in slots:
			if sid in ResourceConstants.FARMER_SLOTS and not can_swap_crop_slots:
				continue
			if ResourceConstants.SLOT_TO_RESOURCE_ID.get(sid, "") == target_rid:
				continue
			if ResourceConstants.SLOT_INPUT.has(sid) and not GameState.has_slot_inputs(player_id, sid):
				swap_out = sid
				swap_missing_input = true
				break
		# Else: swap one that produces something we have excess of (or crop slot if food sufficient)
		if swap_out.is_empty():
			for sid in slots:
				if sid in ResourceConstants.FARMER_SLOTS and not can_swap_crop_slots:
					continue
				var produced: String = ResourceConstants.SLOT_TO_RESOURCE_ID.get(sid, "")
				if produced.is_empty():
					continue
				if produced == target_rid:
					continue
				var have_produced: int = res.get(produced, 0)
				var need_produced: int = cost.get(produced, 0)
				if have_produced >= need_produced:
					swap_out = sid
					break
		if swap_out.is_empty():
			return
		GameState.perform_action(player_id, "langhus_slot_toggle", {"slot_id": swap_out, "active": false})
	GameState.perform_action(player_id, "langhus_slot_toggle", {"slot_id": slot_to_activate, "active": true})
	var have: int = res.get(target_rid, 0)
	var need: int = cost.get(worst_rid, 0) if target_rid == worst_rid else 3
	var chain_str: String = " (råvare til %s)" % worst_rid if target_rid != worst_rid else ""
	var swap_str: String = ""
	if not swap_out.is_empty():
		if swap_missing_input:
			swap_str = " (bytter ut %s – mangler input)" % swap_out
		elif swap_out in ResourceConstants.FARMER_SLOTS:
			swap_str = " (bytter ut %s – nok mat for et halvt år)" % swap_out
		else:
			var produced: String = ResourceConstants.SLOT_TO_RESOURCE_ID.get(swap_out, "")
			var had: int = res.get(produced, 0)
			swap_str = " (bytter ut %s – hadde overskudd av %s: %d)" % [swap_out, produced, had]
	ObserverLog.log_player(player_id, "  [AI Produksjon] '%s' prioriterer skip – aktiverer %s for %s%s%s (har %d, trenger %d)" % [
		GameState.get_player_display_name(player_id), slot_to_activate, target_rid, chain_str, swap_str, have, need])


## Put every idle family to work in the most valuable slot that can produce (AiSlotPlanner).
func _fill_idle_slots(player_id: String) -> void:
	var p = GameState.get_player(player_id)
	if not p:
		return
	var pop: int = GameState.get_player_langhus_population(player_id)
	var open_farms := SettlementEconomy.farmer_slots(pop)
	var values: Dictionary = {}
	for rid in ResourceConstants.SLOT_TO_RESOURCE_ID.values():
		values[rid] = PlayerValueModel.get_subjective_value(player_id, rid)
	var filled: Array[String] = []
	while p.active_langhus_slots.size() < pop:
		var slot_id := AiSlotPlanner.pick_slot_for_idle(p.active_langhus_slots, open_farms, p.resources, values)
		if slot_id.is_empty():
			break
		if AiWorkplace.staff(player_id, slot_id):
			filled.append(slot_id)
			continue
		if AiWorkplace.staff(player_id, PlayerConstants.LanghusSlot.LUMBER):
			filled.append(PlayerConstants.LanghusSlot.LUMBER)
			continue
		if AiWorkplace.staff(player_id, PlayerConstants.LanghusSlot.LUMBER2):
			filled.append(PlayerConstants.LanghusSlot.LUMBER2)
			continue
		break
	if not filled.is_empty():
		ObserverLog.log_player(player_id, "  [AI Produksjon] '%s' setter %d ledige familier i arbeid: %s" % [
			GameState.get_player_display_name(player_id), filled.size(), ", ".join(filled)])


## When market is flooded with a resource (low value), swap that production to something scarcer (higher value).
## General mechanism: applies to any resource, not just crops.
func _adjust_slots_for_market_value(player_id: String) -> void:
	var p = GameState.get_player(player_id)
	var res: Dictionary = p.resources if p else {}
	var slots: Dictionary = p.active_langhus_slots if p else {}
	var pop: int = GameState.get_player_langhus_population(player_id)
	var food: int = SettlementEconomy.food_in(res)
	var can_swap_crop_slots: bool = pop > 0 and food >= pop * FOOD_BUFFER_PER_FAMILY
	# Build resource → slots map
	var rid_to_slots: Dictionary = {}
	for sid in ResourceConstants.SLOT_TO_RESOURCE_ID:
		var rid: String = ResourceConstants.SLOT_TO_RESOURCE_ID[sid]
		if rid == ResourceConstants.Id.HONOR:
			continue
		if not rid_to_slots.has(rid):
			rid_to_slots[rid] = []
		rid_to_slots[rid].append(sid)
	# Find active slot producing lowest-value resource (candidate to swap out)
	var swap_out_sid: String = ""
	var swap_out_rid: String = ""
	var lowest_value: float = INF
	var goal := str(p.ai_investment_goal)
	for sid in slots:
		if not slots.get(sid, false):
			continue
		if not goal.is_empty() and str(sid) == goal:
			continue  # Keep staffing the sticky investment goal (#188).
		var produced: String = ResourceConstants.SLOT_TO_RESOURCE_ID.get(sid, "")
		if produced.is_empty():
			continue
		if produced == ResourceConstants.Id.CROPS and not can_swap_crop_slots:
			continue
		var price: int = Market.public_price(produced)
		if price <= 0:
			continue
		var value: float = PlayerValueModel.get_subjective_value(player_id, produced)
		if value >= float(price) * LOW_MARKET_VALUE_THRESHOLD:
			continue  # Not low enough to swap
		if value < lowest_value:
			lowest_value = value
			swap_out_sid = sid
			swap_out_rid = produced
	if swap_out_sid.is_empty():
		return
	# Find resource with highest value that we can produce (have inputs) and a slot for it
	var best_rid: String = ""
	var best_value: float = -INF
	var best_slot: String = ""
	for rid in rid_to_slots:
		if rid == swap_out_rid:
			continue
		var slot_list: Array = rid_to_slots[rid]
		for sid in slot_list:
			if slots.get(sid, false):
				continue  # Already active
			if not GameState.has_slot_inputs(player_id, sid):
				continue
			var v: float = PlayerValueModel.get_subjective_value(player_id, rid)
			if v > best_value:
				best_value = v
				best_rid = rid
				best_slot = sid
	if best_slot.is_empty() or best_value <= lowest_value:
		return
	GameState.perform_action(player_id, "langhus_slot_toggle", {"slot_id": swap_out_sid, "active": false})
	# staff() builds only when spendable stock covers the cost (respects investment reserve).
	if not AiWorkplace.staff(player_id, best_slot):
		GameState.perform_action(player_id, "langhus_slot_toggle", {"slot_id": swap_out_sid, "active": true})
		return
	var rt = Resources.get_by_id(swap_out_rid)
	var from_name: String = rt.name if rt else swap_out_rid
	rt = Resources.get_by_id(best_rid)
	var to_name: String = rt.name if rt else best_rid
	ObserverLog.log_player(player_id, "  [AI Produksjon] '%s' marked flommet av %s (verdi %.2f) – bytter %s til %s (verdi %.2f)" % [
		GameState.get_player_display_name(player_id), from_name, lowest_value, swap_out_sid, to_name, best_value])


## Process decisions for one AI player this turn. Resolves events where this AI is the target (ship arrived at AI base).
func process_ai_decisions(player_id: String) -> void:
	if player_id.is_empty():
		return
	# Find units with events targeting this AI player (ship arrived at this AI's base)
	for unit in GameState.ships:
		if not unit.has_pending_event():
			continue
		var ev: Dictionary = unit.event
		var target_id: String = ev.get("target_player_id", "")
		if target_id != player_id:
			continue
		var ev_type: String = ev.get("type", "?")
		var ship_name: String = unit.name
		var home_idx: int = unit.home_player_index
		var chieftain: String = GameState.get_ai_player_name(home_idx)
		var choice = _resolver.resolve_event(unit, target_id)
		var host_name: String = GameState.get_player_display_name(target_id)
		ObserverLog.log_players([GameState.get_player_id_at_index(home_idx), target_id], "  [AI] '%s' sitt skip '%s' besøkte '%s' · hendelse='%s' → '%s'" % [chieftain, ship_name, host_name, ev_type, choice])
		GameState.perform_action(player_id, "resolve_event", {"unit": unit, "choice": choice})
		return  # One event per AI per turn


## Process decisions for all AI players.
func process_all_ai_decisions() -> void:
	for p in GameSession.players:
		var pl = p as Player
		if not pl:
			continue
		var pid: String = pl.id
		if pid.is_empty() or pl.is_human:
			continue
		var owner := GameState.get_player(pid)
		if owner == null or not owner.settlement_founded:
			continue
		if not AiWorkplace.guard_startup(pid):
			_adjust_slots_for_food(pid)
			AiInvestment.pursue(pid)
			AiHousing.consider(pid)
			# Ship material chain only when no sticky workplace goal (#119 owns fleet size).
			if str(GameState.get_player(pid).ai_investment_goal).is_empty():
				_adjust_slots_for_shipbuilding(pid)
			_fill_idle_slots(pid)
			_adjust_slots_for_market_value(pid)
		process_ai_decisions(pid)
		AiWorkplace.keep_the_field(pid)
