class_name TradeService
extends RefCounted
## Ship cargo, trade destinations, arrival events and their resolution.

const ResourceConstants = preload("res://game_engine/economy/resource_constants.gd")
const BuildingConstants = preload("res://game_engine/buildings/building_constants.gd")
const PlayerValueModel = preload("res://game_engine/economy/player_value_model.gd")
const ResourceValues = preload("res://game_engine/economy/resource_values.gd")
const Events = preload("res://game_engine/event/events.gd")

var _players: PlayerRegistry
var _fleet: ShipFleet


func _init(players: PlayerRegistry, fleet: ShipFleet) -> void:
	_players = players
	_fleet = fleet


# --- Cargo ---


## Resources needed for AI's next ship (next must be larger than current max).
func _shipbuilding_reserve() -> Dictionary:
	var next_rom: int = maxi(2, _fleet.max_ai_rom() + 1)
	return BuildingConstants.get_ship_cost(next_rom, true)


## Tradeable resource with the lowest subjective value that the player has in excess of the
## shipbuilding reserve. Empty if nothing to trade.
func _surplus_resource(player_id: String, reserve: Dictionary) -> String:
	var best_rid: String = ""
	var best_value: float = INF
	for rid in ResourceValues.get_tradeable_resources():
		if rid in ResourceConstants.FOOD_IDS or rid == ResourceConstants.Id.HONOR:
			continue
		var excess: int = maxi(0, _players.get_resource(player_id, rid) - reserve.get(rid, 0))
		if excess < 1:
			continue
		var v: float = PlayerValueModel.get_sell_value(player_id, rid)
		if v < best_value:
			best_value = v
			best_rid = rid
	return best_rid


## Resource the ship from player_idx would load. Used to pick destination.
func cargo_resource_for_trade(player_idx: int) -> String:
	var player_id: String = _players.id_at_index(player_idx)
	if player_id.is_empty():
		return ""
	return _surplus_resource(player_id, _shipbuilding_reserve())


## Pick trade destination for an AI ship: { "cargo_rid": String, "target_idx": int }.
## cargo_rid may be empty if nothing to trade; target_idx falls back to home_idx when no other players.
## Destination: whoever values the cargo highest (random if no cargo).
func pick_ai_ship_trade_target(home_idx: int) -> Dictionary:
	var cargo_rid: String = cargo_resource_for_trade(home_idx)
	var owner := _players.get_player(_players.id_at_index(home_idx))
	var target_idx := -1
	if owner:
		var known := owner.exploration.known_settlements()
		# No access to the other settlement's live inventory or market valuation.
		for i in GameSession.players.size():
			if i != home_idx and known.has(_players.id_at_index(i)):
				target_idx = i
				break
	return {"cargo_rid": cargo_rid, "target_idx": target_idx}



## Load half of the home player's excess of their most sellable resource, capped at capacity.
## Never sends what the next ship build needs.
func load_ship_cargo(unit: ShipUnit) -> void:
	var player_idx: int = unit.home_player_index
	var player_id: String = _players.id_at_index(player_idx)
	if player_id.is_empty():
		return
	var owner_name: String = _players.name_at_index(player_idx)
	var reserve: Dictionary = _shipbuilding_reserve()
	var best_rid: String = _surplus_resource(player_id, reserve)
	if best_rid.is_empty():
		ObserverLog.log_player(player_id, "  [Last] '%s' sitt skip avgår uten last (kun overskudd sendes)" % owner_name)
		return
	var excess: int = maxi(0, _players.get_resource(player_id, best_rid) - reserve.get(best_rid, 0))
	var load_amount: int = mini(mini(maxi(1, excess / 2), unit.cargo_capacity), excess)
	_players.remove_resource(player_id, best_rid, load_amount)
	unit.cargo[best_rid] = load_amount
	ObserverLog.log_player(player_id, "  [Last] '%s' sitt skip laster %d %s (overskudd, kapasitet %d)" % [owner_name, load_amount, best_rid, unit.cargo_capacity])


## Outside visitors bring physical goods, not currency.
func load_outside_ship_cargo(unit: ShipUnit) -> void:
	var goods: Array = ResourceValues.get_tradeable_resources()
	if goods.is_empty():
		return
	var rid: String = goods[randi() % goods.size()]
	var amount := unit.add_cargo(rid, randi_range(10, 10 + unit.rom * 2))
	ObserverLog.log_player(_players.id_at_index(unit.target_player_index), "  [Last] Fremmed skip har %d %s for byttehandel" % [amount, rid])


## Ship is back home: move its cargo into the home settlement.
func unload_cargo(unit: ShipUnit) -> void:
	var player_id: String = _players.id_at_index(unit.home_player_index)
	if player_id.is_empty() or unit.docked:
		return
	var reward := unit.complete_voyage_honor()
	if reward > 0:
		_award_honor(player_id, unit, reward, "hjemkomst")
	var parts: Array[String] = []
	for rid in unit.cargo:
		var qty: int = unit.cargo[rid]
		if qty > 0 and ResourceValues.is_cargo(str(rid)):
			_players.add_resource(player_id, rid, qty)
			parts.append("%d %s" % [qty, rid])
	unit.cargo.clear()
	if not parts.is_empty():
		ObserverLog.log_player(player_id, "  [Hjemkomst] '%s' losser last: %s" % [_players.name_at_index(unit.home_player_index), ", ".join(parts)])


func _award_honor(player_id: String, unit: ShipUnit, amount: int, source: String) -> void:
	_players.add_resource(player_id, ResourceConstants.Id.HONOR, amount)
	ObserverLog.log_player(player_id, "  [Ære] %s +%d (%s, skip %d, ferd %d)" % [player_id, amount, source, unit.id, unit.voyage_start_tick()])
	if GameState.game_log:
		GameState.game_log.log_move(player_id, "honor_earned", {"source": source, "amount": amount, "ship_id": unit.id, "voyage_tick": unit.voyage_start_tick()})


# --- Events ---


## Give each ship that is near a settlement it didn't come from an arrival event for that settlement's owner.
func generate_arrival_events(world_grid) -> void:
	if not world_grid or not world_grid.has_method("get_settlement_player_at_tile"):
		return
	for unit in _fleet.ships:
		if unit.has_event() or unit.returning or unit.docked or unit.task == ShipUnit.TASK_MARKET:
			continue
		# Outside visitors must reach water the farm can see. The old 5-tile ring includes sea the
		# watcher never sees, and on open water the ship stopped there.
		var reach := 5.0
		if unit.is_outside:
			reach = float(ExplorationKnowledge.HOME_RADIUS)
		var near_idx: int = world_grid.get_settlement_player_at_tile(unit.tile_pos, reach)
		if near_idx < 0 or near_idx == unit.home_player_index:
			continue
		var target_player_id: String = _players.id_at_index(near_idx)
		if target_player_id.is_empty():
			continue
		# A physical arrival establishes contact even when there is no trade offer.
		# Outside visitors have no local home and cannot create a local contact.
		if not unit.is_outside and unit.home_player_index >= 0:
			var visitor := _players.get_player(_players.id_at_index(unit.home_player_index))
			var host := _players.get_player(target_player_id)
			if visitor and host:
				var visitor_new := not visitor.exploration.has_contact(host.id)
				var first_contact := SettlementContacts.meet(visitor, world_grid.get_settlement_tile(unit.home_player_index),
					host, world_grid.get_settlement_tile(near_idx), GameState.tick_count)
				if first_contact:
					if visitor_new:
						_award_honor(visitor.id, unit, 5, "første kontakt")
					ObserverLog.log_players([visitor.id, host.id], "  [Kontakt] '%s' møtte '%s' (tur %d)" % [visitor.display_name, host.display_name, GameState.tick_count])
					if GameState.game_log:
						GameState.game_log.log_move(visitor.id, "settlement_contact", {"other_id": host.id, "ship_id": unit.id, "tick": GameState.tick_count})
		var ev = Events.generate_ship_arrived_event(unit, target_player_id)
		if ev.is_empty():
			continue
		unit.event = ev
		unit.event_resolved = false
		GameState.ship_arrived.emit(unit, near_idx)
		var ev_type: String = ev.get("type", "?")
		var target_name: String = _players.name_at_index(near_idx)
		var home_id := _players.id_at_index(unit.home_player_index)
		ObserverLog.log_players([home_id, target_player_id], "  [Hendelse] '%s' sitt skip '%s' ankom '%s' sitt langhus → '%s'" % [_players.name_at_index(unit.home_player_index), unit.name, target_name, ev_type])
		if ev_type == "Trade":
			_log_trade_offer(unit, ev.get("data", {}), target_name, target_player_id)


func _log_trade_offer(unit: ShipUnit, data: Dictionary, target_name: String, target_player_id: String) -> void:
	var cargo_res: String = data.get("cargo_resource", "?")
	var cargo_amt: int = int(data.get("cargo_amount", 0))
	var want_res: String = data.get("want_resource", "?")
	var want_amt: int = int(data.get("want_amount", 0))
	var owner_id: String = _players.id_at_index(unit.home_player_index)
	var val_rec: float = PlayerValueModel.get_buy_value(owner_id, want_res) * want_amt if not owner_id.is_empty() else 0.0
	var val_giv: float = PlayerValueModel.get_sell_value(owner_id, cargo_res) * cargo_amt if not owner_id.is_empty() else 0.0
	ObserverLog.log_players([owner_id, target_player_id], "  [Handel] Skip tilbyr %d %s, vil ha %d %s fra '%s' (skip-eier: mottatt=%.1fæ gitt=%.1fæ)" % [cargo_amt, cargo_res, want_amt, want_res, target_name, val_rec, val_giv])


## Apply player_id's choice to the ship's event; the ship then heads home.
## Returns false when this player has no pending event on the ship. Barter itself stays in Events.
func resolve_event(player_id: String, unit: ShipUnit, choice: String, world_grid) -> bool:
	if not unit.has_pending_event() or unit.event.get("target_player_id", "") != player_id:
		return false
	var ev_type: String = unit.event.get("type", "unknown")
	var target_id: String = unit.event.get("target_player_id", PlayerRegistry.HUMAN_ID)
	var home_idx: int = unit.home_player_index
	ObserverLog.log_players([player_id, _players.id_at_index(home_idx)], "  [Løser] '%s' svarte '%s' på '%s' fra '%s'" % [_players.display_name(player_id), choice, ev_type, _players.name_at_index(home_idx)])
	Events.apply_event_choice(unit, choice, target_id)
	unit.returning = true
	unit.port_turns = ShipUnit.PORT_TURNS
	if world_grid and home_idx >= 0:
		unit.set_heading_toward(world_grid.get_settlement_tile(home_idx))
	return true


func log_ship_states() -> void:
	for unit in _fleet.ships:
		var state := "hjemme på land" if unit.docked else ("returnerer" if unit.returning else ("har hendelse" if unit.has_pending_event() else "navigerer"))
		var home_id := _players.id_at_index(unit.home_player_index)
		if home_id.is_empty():
			home_id = _players.id_at_index(unit.target_player_index)
		ObserverLog.log_player(home_id, "  [Skip] '%s' (hjem: '%s') pos=(%d,%d) · %s" % [unit.name, _players.name_at_index(unit.home_player_index), unit.tile_pos.x, unit.tile_pos.y, state])
