class_name SettlementEconomy
extends RefCounted
## Langhus: worker slots, production chains, food consumption and starvation for all players.

const ResourceConstants = preload("res://game_engine/economy/resource_constants.gd")
const PlayerConstants = preload("res://game_engine/player/player_constants.gd")
const PlayerValueModel = preload("res://game_engine/economy/player_value_model.gd")

## Resources produced per active slot per turn (one month; single source of truth for UI and production)
const RESOURCES_PER_SLOT_PER_TURN := 2
## Crops one family eats per year, spread evenly over the months (food_needed).
const FOOD_PER_FAMILY_PER_YEAR := 8
## Farms open from the start; more open as the settlement grows (farmer_slots).
const BASE_FARMER_SLOTS := 3

signal slots_changed
## Crops were insufficient for the local player; event dict has type "GameOverNoFood", title, body.
signal no_food(event_dict: Dictionary)
## The human player's population reached 0.
signal all_starved(reason: String)

var _players: PlayerRegistry


func _init(players: PlayerRegistry) -> void:
	_players = players


## Families every settlement starts with. More come by marriage and as settlers on visiting ships.
const START_FAMILIES := 1

## Population counts families; each active slot is worked by one whole family (Player.sync_families).
## A player at sea keeps the one family and no workplace. A founded farm starts on the free logging slot.
func setup_new_game_slots() -> void:
	var Slot = PlayerConstants.LanghusSlot
	for pid in _players.ids():
		var p: Player = _players.get_player(pid)
		p.active_langhus_slots.clear()
		p.langhus_population = START_FAMILIES
		if p.settlement_founded:
			p.set_slot_active(Slot.LUMBER, true)
	slots_changed.emit()


## Click active → deactivate. Click empty → activate (or swap a random active slot if at capacity).
## Returns false when the slot or the player is unknown. The caller rejects a closed farm first.
func click_slot(player_id: String, slot_id: String) -> bool:
	if slot_id not in ResourceConstants.SLOT_TO_RESOURCE_ID:
		return false
	var p := _players.get_player(player_id)
	if not p:
		return false
	if p.is_slot_active(slot_id):
		p.set_slot_active(slot_id, false)
	elif not Workplace.can_staff(p, slot_id):
		return false
	elif p.active_langhus_slots.size() < p.langhus_population:
		p.set_slot_active(slot_id, true)
	else:
		var candidates: Array = p.active_langhus_slots.keys()
		if not candidates.is_empty():
			p.set_slot_active(candidates[randi() % candidates.size()], false)
			p.set_slot_active(slot_id, true)
	slots_changed.emit()
	return true


## Farms open for a population: enough to feed every family (one farm feeds a year's
## production / FOOD_PER_FAMILY_PER_YEAR families), at least BASE_FARMER_SLOTS.
static func farmer_slots(population: int) -> Array[String]:
	var families_per_farm := RESOURCES_PER_SLOT_PER_TURN * TurnClock.TICKS_PER_YEAR / FOOD_PER_FAMILY_PER_YEAR
	var count := clampi(ceili(population / float(families_per_farm)), BASE_FARMER_SLOTS, ResourceConstants.FARMER_SLOTS.size())
	return ResourceConstants.FARMER_SLOTS.slice(0, count)


## Returns false if activating would exceed population or the farm is not open yet.
func set_slot_active(player_id: String, slot_id: String, active: bool) -> bool:
	var p := _players.get_player(player_id)
	if not p:
		return false
	if active:
		if slot_id not in ResourceConstants.SLOT_TO_RESOURCE_ID:
			return false
		if p.active_langhus_slots.size() >= p.langhus_population and not p.is_slot_active(slot_id):
			return false
		if slot_id in ResourceConstants.FARMER_SLOTS and slot_id not in farmer_slots(p.langhus_population):
			return false
		if not Workplace.can_staff(p, slot_id):
			return false
		p.set_slot_active(slot_id, true)
	else:
		p.set_slot_active(slot_id, false)
	if player_id == _players.get_human_id():
		slots_changed.emit()
	return true


func get_population(player_id: String) -> int:
	var p := _players.get_player(player_id)
	return p.langhus_population if p else 0


func set_population(player_id: String, value: int) -> void:
	var p := _players.get_player(player_id)
	if p:
		p.langhus_population = value


## True if player has enough inputs for the slot's production chain.
func has_slot_inputs(player_id: String, slot_id: String) -> bool:
	var inputs: Dictionary = ResourceConstants.SLOT_INPUT.get(slot_id, {})
	for input_rid in inputs:
		if _players.get_resource(player_id, input_rid) < inputs[input_rid]:
			return false
	return true


# --- Local player queries (UI) ---


func is_local_slot_active(slot_id: String) -> bool:
	var p := _players.get_local_player()
	return p.is_slot_active(slot_id) if p else false


## How much of the slot's resource the local player produces next turn (0 if inactive or missing inputs).
func local_slot_production(slot_id: String) -> int:
	var p := _players.get_local_player()
	return slot_production(p.id, slot_id) if p else 0


func slot_production(player_id: String, slot_id: String) -> int:
	var p := _players.get_player(player_id)
	if not p or not p.is_slot_active(slot_id):
		return 0
	if slot_id == PlayerConstants.LanghusSlot.SAILMAKER:
		return sail_units(_players.get_resource(p.id, ResourceConstants.Id.CLOTH))
	if not has_slot_inputs(p.id, slot_id):
		return 0
	return RESOURCES_PER_SLOT_PER_TURN


## Sail units one sailmaker can sew from this much cloth, at most SAIL_UNITS_PER_TURN.
static func sail_units(cloth: int) -> int:
	return clampi(cloth / ResourceConstants.SAIL_CLOTH_PER_UNIT, 0, ResourceConstants.SAIL_UNITS_PER_TURN)


func local_resource_production(resource_id: String) -> int:
	var p := _players.get_local_player()
	return resource_production(p.id, resource_id) if p else 0


func resource_production(player_id: String, resource_id: String) -> int:
	var total: int = 0
	for slot_id in ResourceConstants.SLOT_TO_RESOURCE_ID:
		if ResourceConstants.SLOT_TO_RESOURCE_ID[slot_id] == resource_id:
			total += slot_production(player_id, slot_id)
	return total


func local_idle_count() -> int:
	var p := _players.get_local_player()
	return idle_count(p.id) if p else 0


func idle_count(player_id: String) -> int:
	var p := _players.get_player(player_id)
	return maxi(0, p.langhus_population - p.active_langhus_slots.size()) if p else 0


# --- Turn ---


## Production + food consumption for ALL players, then game-over check for the human.
func process_turn(tick: int) -> void:
	var local_id: String = _players.get_turn_trigger_id()
	for pid in _players.ids():
		var owner := _players.get_player(pid)
		if owner == null or not owner.settlement_founded:
			continue
		_close_unopened_farms(pid)
		_produce(pid)
		_feed(pid, pid == local_id, tick)
	if GameSession.has_human_player() and get_population(_players.get_human_id()) <= 0:
		all_starved.emit("Alle er døde av sult")


## A settlement that shrank keeps only the farms open for its population.
func _close_unopened_farms(pid: String) -> void:
	var p := _players.get_player(pid)
	var open := farmer_slots(p.langhus_population)
	for slot_id in p.active_langhus_slots.keys():
		if slot_id in ResourceConstants.FARMER_SLOTS and slot_id not in open:
			p.set_slot_active(slot_id, false)


## Consume inputs and produce only when all inputs are available.
func _produce(pid: String) -> void:
	var p := _players.get_player(pid)
	for slot_id in p.active_langhus_slots:
		var resource_id: String = ResourceConstants.SLOT_TO_RESOURCE_ID.get(slot_id, "")
		if resource_id == "" or resource_id == ResourceConstants.Id.HONOR:
			continue
		if resource_id == ResourceConstants.Id.SAIL:
			var units := sail_units(_players.get_resource(pid, ResourceConstants.Id.CLOTH))
			if units <= 0:
				continue
			_players.remove_resource(pid, ResourceConstants.Id.CLOTH, units * ResourceConstants.SAIL_CLOTH_PER_UNIT)
			_players.add_resource(pid, resource_id, units)
			continue
		if not has_slot_inputs(pid, slot_id):
			continue
		var inputs: Dictionary = ResourceConstants.SLOT_INPUT.get(slot_id, {})
		for input_rid in inputs:
			_players.remove_resource(pid, input_rid, inputs[input_rid])
		_players.add_resource(pid, resource_id, RESOURCES_PER_SLOT_PER_TURN)


## Crops `families` eat in the month at `tick`; the months of a year add up to FOOD_PER_FAMILY_PER_YEAR each.
static func food_needed(families: int, tick: int) -> int:
	var month := posmod(tick, TurnClock.TICKS_PER_YEAR)
	var per_year := maxi(families, 0) * FOOD_PER_FAMILY_PER_YEAR
	return per_year * (month + 1) / TurnClock.TICKS_PER_YEAR - per_year * month / TurnClock.TICKS_PER_YEAR


## Food in a resource dictionary: everything in ResourceConstants.FOOD_IDS.
static func food_in(resources: Dictionary) -> int:
	var total := 0
	for rid in ResourceConstants.FOOD_IDS:
		total += int(resources.get(rid, 0))
	return total


func _feed(pid: String, is_local: bool, tick: int) -> void:
	var p := _players.get_player(pid)
	var crops_id: String = ResourceConstants.Id.CROPS
	var slots: Dictionary = p.active_langhus_slots
	var pop: int = p.langhus_population
	var needed: int = food_needed(pop, tick)
	var food_consumed: int = 0
	for rid in ResourceConstants.FOOD_IDS:
		var eaten: int = mini(needed - food_consumed, _players.get_resource(pid, rid))
		if eaten > 0:
			_players.remove_resource(pid, rid, eaten)
			food_consumed += eaten
	if food_consumed >= needed or pop <= 0:
		return
	p.langhus_population = pop - 1
	ObserverLog.log_player(pid, "    [Sult] '%s': ikke nok mat (hadde %d, trengte %d) – 1 familie døde, familier %d → %d" % [
		_players.display_name(pid), food_consumed, needed, pop, pop - 1])
	# Drop slots if over population. Prefer dropping non-crop slots to preserve food production.
	while slots.size() > maxi(0, pop - 1):
		var crop_slots: Array[String] = []
		var non_crop_slots: Array[String] = []
		for sid in slots.keys():
			if ResourceConstants.SLOT_TO_RESOURCE_ID.get(sid, "") == crops_id:
				crop_slots.append(sid)
			else:
				non_crop_slots.append(sid)
		var pool: Array[String] = non_crop_slots if not non_crop_slots.is_empty() else crop_slots
		slots.erase(pool[randi() % pool.size()])
	if is_local:
		slots_changed.emit()
	no_food.emit({
		"type": "GameOverNoFood",
		"title": "Mangler mat",
		"body": "Det var ikke nok mat. En familie i langhuset sultet ihjel.",
		"player_id": pid,
		"data": {}
	})


## Resource snapshot and subjective market values for every player.
func log_snapshot() -> void:
	for pid in _players.ids():
		var p: Player = _players.get_player(pid)
		var non_zero: Array[String] = []
		for rid in p.resources:
			if p.resources[rid] > 0:
				non_zero.append("%s:%d" % [rid, p.resources[rid]])
		var res_str: String = ", ".join(non_zero) if not non_zero.is_empty() else "tomt"
		ObserverLog.log_player(pid, "  [Ressurser] '%s' · folk=%d slots=%d · %s" % [_players.display_name(pid), p.langhus_population, p.active_langhus_slots.size(), res_str])
	# Relative vareverdier, ikke valuta. Hvert samfunn får sin egen markedslinje.
	var market_ids: Array = _players.ids()
	ObserverLog.log_players(market_ids, "  [Marked] (relativ verdi/stk, endres hver runde)")
	for pid in market_ids:
		ObserverLog.log_player(pid, "  [Marked] '%s': %s" % [_players.display_name(pid), PlayerValueModel.format_market_values(pid)])
