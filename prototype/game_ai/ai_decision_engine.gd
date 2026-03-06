extends RefCounted
class_name AiDecisionEngine
## Per-turn decision making for AI players. Determines langhus slots, event choices, etc.
## Simplified first iteration: mainly handles event resolution.

const ResourceConstants = preload("res://game_engine/economy/resource_constants.gd")
const BuildingConstants = preload("res://game_engine/buildings/building_constants.gd")

## Food sufficient: if crops >= pop * this, AI stops adding farmers and may swap farmer slots to shipbuilding.
const FOOD_SUFFICIENT_TURNS := 4
const CROP_SLOTS: Array[String] = ["SlotFarmer", "SlotFarmer2", "SlotFarmer3"]
## Ship resources → slot that produces them. AI switches to produce what it lacks.
const SHIP_RESOURCE_TO_SLOT: Dictionary = {
	"planks": "SlotCarpenter",
	"iron": "SlotSmith",
	"ship_parts": "SlotShipbuilder",
	"cloth": "SlotWeaver",
}
## Raw input → slots that produce it (AI produces raw first when refined slot lacks inputs).
const INPUT_TO_SLOTS: Dictionary = {
	ResourceConstants.Id.LUMBER: ["SlotLumber", "SlotLumber2"],
	ResourceConstants.Id.WOOL: ["SlotHearder"],
	ResourceConstants.Id.BOG_IRON: ["SlotBogiron"],
}

var _resolver: AiEventResolver


func _init() -> void:
	_resolver = AiEventResolver.new()


## If crops are low, activate an extra farmer slot (swap out a non-crop slot if at capacity).
func _adjust_slots_for_food(player_id: String) -> void:
	var crops: int = GameState.get_player_resource(player_id, ResourceConstants.Id.CROPS)
	var pop: int = GameState.get_player_langhus_population(player_id)
	if pop <= 0:
		return
	if crops >= pop * FOOD_SUFFICIENT_TURNS:
		return  # Enough food for N turns – don't add more farmers
	var slots: Dictionary = GameState.get_player(player_id).get("active_langhus_slots", {})
	var farmer_count: int = 0
	for sid in CROP_SLOTS:
		if slots.get(sid, false):
			farmer_count += 1
	if farmer_count >= CROP_SLOTS.size():
		return
	var slot_to_activate: String = ""
	for sid in CROP_SLOTS:
		if not slots.get(sid, false):
			slot_to_activate = sid
			break
	if slot_to_activate.is_empty():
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
	GameState.perform_action(player_id, "langhus_slot_toggle", {"slot_id": slot_to_activate, "active": true})
	var swap_str: String = " (bytter ut %s)" % swap_out if not swap_out.is_empty() else ""
	ObserverLog.log("  [AI Produksjon] '%s' prioriterer mat – aktiverer %s%s (crops=%d, folk=%d, trenger %d)" % [
		GameState._player_display_name(player_id), slot_to_activate, swap_str, crops, pop, pop * FOOD_SUFFICIENT_TURNS])


## If AI lacks resources for shipbuilding, switch a slot to produce what's missing.
## May swap out crop slots when food buffer is sufficient (crops >= pop * FOOD_SUFFICIENT_TURNS).
## Understands production chain: if refined slot lacks inputs, activate raw slot first (lumber→planks, bog_iron→iron, etc.).
func _adjust_slots_for_shipbuilding(player_id: String) -> void:
	var cost: Dictionary = BuildingConstants.get_ship_cost(2, true)
	if GameState.has_player_resources(player_id, cost):
		return
	var res: Dictionary = GameState.get_player(player_id).get("resources", {})
	var crops: int = res.get(ResourceConstants.Id.CROPS, 0)
	var pop: int = GameState.get_player_langhus_population(player_id)
	var can_swap_crop_slots: bool = pop > 0 and crops >= pop * FOOD_SUFFICIENT_TURNS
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
				if not GameState.get_player(player_id).get("active_langhus_slots", {}).get(rs, false):
					slot_to_activate = rs
					target_rid = input_rid
					break
	if slot_to_activate.is_empty():
		return
	var slots: Dictionary = GameState.get_player(player_id).get("active_langhus_slots", {})
	if slots.get(slot_to_activate, false):
		return
	var at_capacity: bool = slots.size() >= pop
	var swap_out: String = ""
	var swap_missing_input: bool = false
	if at_capacity:
		# First: swap out a refined slot that can't produce (missing inputs) – it yields 0 anyway
		for sid in slots:
			if sid in CROP_SLOTS and not can_swap_crop_slots:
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
				if sid in CROP_SLOTS and not can_swap_crop_slots:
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
		elif swap_out in CROP_SLOTS:
			swap_str = " (bytter ut %s – nok mat for %d runder)" % [swap_out, FOOD_SUFFICIENT_TURNS]
		else:
			var produced: String = ResourceConstants.SLOT_TO_RESOURCE_ID.get(swap_out, "")
			var had: int = res.get(produced, 0)
			swap_str = " (bytter ut %s – hadde overskudd av %s: %d)" % [swap_out, produced, had]
	ObserverLog.log("  [AI Produksjon] '%s' prioriterer skip – aktiverer %s for %s%s%s (har %d, trenger %d)" % [
		GameState._player_display_name(player_id), slot_to_activate, target_rid, chain_str, swap_str, have, need])


## Process decisions for one AI player this turn. Resolves events where this AI is the target (ship arrived at AI base).
func process_ai_decisions(player_id: String) -> void:
	if player_id.is_empty():
		return
	# Find units with events targeting this AI player (ship arrived at this AI's base)
	for ai in GameState.ai_players:
		for unit in ai.get("units", []):
			var ev = unit.get("event")
			if not ev or not (ev is Dictionary) or unit.get("event_resolved", false):
				continue
			var target_id: String = ev.get("target_player_id", "")
			if target_id != player_id:
				continue
			var ev_type: String = ev.get("type", "?")
			var ship_name: String = GameState._unit_name(unit)
			var home_idx: int = unit.get("home_player_index", -1)
			var chieftain: String = GameState._ai_player_name(home_idx)
			var choice = _resolver.resolve_event(unit, target_id)
			var host_name: String = GameState._player_display_name(target_id)
			ObserverLog.log("  [AI] '%s' sitt skip '%s' besøkte '%s' · hendelse='%s' → '%s'" % [chieftain, ship_name, host_name, ev_type, choice])
			GameState.perform_action(player_id, "resolve_event", {"unit": unit, "choice": choice})
			return  # One event per AI per turn


## Process decisions for all AI players.
func process_all_ai_decisions() -> void:
	for p in GameSession.players:
		var pid: String = p.get("id", "")
		if pid.is_empty() or p.get("is_human", true):
			continue
		_adjust_slots_for_food(pid)
		_adjust_slots_for_shipbuilding(pid)
		process_ai_decisions(pid)
