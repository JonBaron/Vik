extends RefCounted
class_name AiEventResolver
## Resolves ship-arrived events for AI players. AI chooses yes/no based on value model.
## Call when an AI unit has an unresolved event.

const PlayerValueModel = preload("res://game_engine/economy/player_value_model.gd")
const Player = preload("res://game_engine/player/player.gd")

func _init() -> void:
	pass


## Resolve the event for the given unit. Returns the choice made.
func resolve_event(unit: ShipUnit, target_player_id: String) -> String:
	var ev: Dictionary = unit.event
	if ev.is_empty():
		return "no"
	var ev_type: String = ev.get("type", "")
	var choice: String
	match ev_type:
		"Trade":
			choice = _resolve_trade(unit, target_player_id)
		"Raiders":
			choice = "no"  # AI refuses; raid happens regardless
		"WorkSeekers":
			choice = "yes" if _can_receive_settlers(target_player_id) else "no"
		_:
			choice = "no"
	_log_event_effect(unit, ev_type, ev.get("data", {}), choice, target_player_id)
	return choice


## Food for one more family, and enough collective honor to found the household.
func _can_receive_settlers(player_id: String) -> bool:
	if not _can_feed_one_more(player_id):
		return false
	var p: Player = GameState.get_player(player_id)
	if p == null:
		return false
	return FamilyDemographics.can_found_household(FamilyDemographics.settlement_honor(p))


## Food for half a year for every family, the newcomers included.
func _can_feed_one_more(player_id: String) -> bool:
	var p = GameState.get_player(player_id)
	if p == null:
		return false
	return SettlementEconomy.food_in(p.resources) >= (p.langhus_population + 1) * AiDecisionEngine.FOOD_BUFFER_PER_FAMILY


func _resolve_trade(unit: ShipUnit, target_player_id: String) -> String:
	var ev: Dictionary = unit.event
	var data = ev.get("data", {})
	var want_res: String = data.get("want_resource", data.get("resource_from", ""))
	var want_amt: int = int(data.get("want_amount", data.get("amount", 0)))
	var cargo_res: String = data.get("cargo_resource", data.get("resource_to", ""))
	var cargo_amt: int = int(data.get("cargo_amount", data.get("amount", 0)))
	if want_res.is_empty() or want_amt <= 0 or cargo_res.is_empty() or cargo_amt <= 0:
		return "no"
	var have: int = GameState.get_player_resource(target_player_id, want_res)
	if have < want_amt:
		var home_id := GameState.get_player_id_at_index(unit.home_player_index)
		ObserverLog.log_players([target_player_id, home_id], "    [Handel] '%s' har %d %s, trenger %d → nekter" % [_display_name(target_player_id), have, want_res, want_amt])
		return "no"
	# Value-based: accept if value received (cargo) - value given (want) >= threshold
	var value_received: float = PlayerValueModel.get_buy_value(target_player_id, cargo_res) * cargo_amt
	var value_given: float = PlayerValueModel.get_sell_value(target_player_id, want_res) * want_amt
	var net: float = value_received - value_given
	const THRESHOLD := 0.0
	if net >= THRESHOLD:
		return "yes"
	return "no"


func _log_event_effect(unit: ShipUnit, ev_type: String, data: Dictionary, choice: String, target_player_id: String) -> void:
	var display_name := _display_name(target_player_id)
	var home_id := GameState.get_player_id_at_index(unit.home_player_index) if unit else ""
	var parties: Array = [target_player_id, home_id]
	match ev_type:
		"Trade":
			var cargo_res: String = data.get("cargo_resource", data.get("resource_to", "?"))
			var want_res: String = data.get("want_resource", data.get("resource_from", "?"))
			var cargo_amt: int = int(data.get("cargo_amount", data.get("amount", 0)))
			var want_amt: int = int(data.get("want_amount", data.get("amount", 0)))
			var val_rec: float = PlayerValueModel.get_buy_value(target_player_id, cargo_res) * cargo_amt
			var val_giv: float = PlayerValueModel.get_sell_value(target_player_id, want_res) * want_amt
			var net: float = val_rec - val_giv
			var val_str: String = "mottatt=%.1f gitt=%.1f netto=%.1f" % [val_rec, val_giv, net]
			if choice == "yes":
				ObserverLog.log_players(parties, "    [Handel] '%s' gir %d %s, får %d %s (%s)" % [display_name, want_amt, want_res, cargo_amt, cargo_res, val_str])
			else:
				ObserverLog.log_players(parties, "    [Handel] '%s' nekter handel (%s) (%s)" % [display_name, want_res, val_str])
		"Raiders":
			ObserverLog.log_players(parties, "    [Raid] '%s' ble raidet" % display_name)
		"WorkSeekers":
			if choice == "yes":
				ObserverLog.log_players(parties, "    [Arbeidssøkere] '%s' tar imot arbeidere" % display_name)
			else:
				ObserverLog.log_players(parties, "    [Arbeidssøkere] '%s' avviser søkerne" % display_name)
		_:
			ObserverLog.log_players(parties, "    [Hendelse '%s'] '%s' → '%s'" % [ev_type, display_name, choice])


## Map player_id (e.g. "ai_0", "human") to display name using GameSession.players.
func _display_name(player_id: String) -> String:
	for p in GameSession.players:
		var pl = p as Player
		if pl and pl.id == player_id:
			return pl.display_name
	return player_id
