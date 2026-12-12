extends "res://tests/test_suite.gd"

var _saved: Dictionary = {}
var _host: Player
var _pid: String


func _run_tests() -> void:
	Market.reset()
	check_eq(Events.SETTLER_CHANCE, 0.5, "settler visits stay at the same rate")
	_pid = GameState.players.ids()[0]
	_host = GameState.get_player(_pid)
	_saved = _host.resources.duplicate()
	_host.built_workplaces.clear()
	check(not Workplace.is_built(_host, "SlotShipbuilder"), "the farm has no naust")
	_test_spawn_purse()
	_test_host_buys()
	_test_ship_buys()
	_test_local_ship_uses_owner()
	_test_barter_fallback()
	_test_food_and_refusals()
	_test_price_is_rechecked()
	_test_save()
	_test_ai_choice()
	_test_explicit_barter()
	_host.resources = _saved
	Market.reset()


func _test_spawn_purse() -> void:
	var visitor: ShipUnit = GameState.register_outside_ship("Fremmed", 1, Vector2i(0, 0), 0.0, 0)
	check(visitor != null, "a foreign ship can arrive")
	check_eq(visitor.trade_silver, TradeEvent.OUTSIDE_SILVER, "a foreign ship brings 20 silver")
	GameState.dock_ship(visitor)


func _test_host_buys() -> void:
	_clear()
	_host.resources["silver"] = 7
	var ship := _outside(20)
	ship.cargo["iron"] = 4
	var offer: Dictionary = TradeEvent.generate(ship, _pid)
	check_eq(str(offer.get("data", {}).get("pay", "")), "silver", "the visit is paid in silver")
	check_eq(str(offer.get("data", {}).get("buyer", "")), "host", "the farm buys the cargo")
	check_eq(int(offer.get("data", {}).get("amount", 0)), 1, "seven silver buys one iron")
	check_eq(int(offer.get("data", {}).get("price", 0)), 4, "the offer stores the public price")
	check_eq(str(offer.get("data", {}).get("host_id", "")), _pid, "the offer names the host")
	var pressure: int = int(Market.pressure.get("iron", 0))
	TradeEvent.apply(ship, offer, "yes", _pid)
	check_eq(_host.get_resource("silver"), 3, "the farm pays the public price")
	check_eq(ship.trade_silver, 24, "the ship receives the same silver")
	check_eq(_host.get_resource("iron"), 1, "the iron is stored on land")
	check_eq(int(ship.cargo.get("iron", 0)), 3, "the rest of the cargo stays aboard")
	check_eq(int(Market.pressure.get("iron", 0)), pressure, "a local sale does not move the market")
	check(ship.voyage_traded, "the visit counts as trade")
	TradeEvent.apply(ship, offer, "yes", _pid)
	check_eq(_host.get_resource("silver"), 3, "a second yes without silver for another unit changes nothing")


func _test_ship_buys() -> void:
	_clear()
	_host.resources["lumber"] = 6
	var ship := _outside(20)
	var offer: Dictionary = TradeEvent.generate(ship, _pid)
	check_eq(str(offer.get("data", {}).get("buyer", "")), "ship", "the ship buys the farm's surplus")
	check_eq(str(offer.get("data", {}).get("resource", "")), "lumber", "one good is offered")
	check_eq(int(offer.get("data", {}).get("amount", 0)), 6, "the whole surplus fits the purse and the hold")
	TradeEvent.apply(ship, offer, "yes", _pid)
	check_eq(_host.get_resource("lumber"), 0, "the farm gives the lumber")
	check_eq(_host.get_resource("silver"), 12, "the farm is paid")
	check_eq(ship.trade_silver, 8, "the ship spends its own silver")
	check_eq(int(ship.cargo.get("lumber", 0)), 6, "the lumber is aboard")
	check_eq(_host.get_resource("silver") + ship.trade_silver, 20, "no silver is created")


func _test_local_ship_uses_owner() -> void:
	var owner_id := "ai_silver_owner"
	var owner: Player = GameState.get_player(owner_id)
	if owner == null:
		owner = Player.new(owner_id, false, "Nabo", 1)
		owner.init_resources(["silver", "lumber"])
		GameState.players._players[owner_id] = owner
	if _index_of(owner_id) < 0:
		GameSession.players.append(owner)
	var owner_saved: Dictionary = owner.resources.duplicate()
	owner.resources = {"silver": 8, "lumber": 0}
	_clear()
	_host.resources["lumber"] = 3
	var ship := ShipUnit.new(40, "Nabo", 1)
	ship.home_player_index = _index_of(owner_id)
	ship.trade_silver = 99
	var offer: Dictionary = TradeEvent.generate(ship, _pid)
	check_eq(str(offer.get("data", {}).get("pay", "")), "silver", "a neighbour ship can pay with its owner's silver")
	TradeEvent.apply(ship, offer, "yes", _pid)
	check_eq(owner.get_resource("silver"), 2, "the owner's balance pays")
	check_eq(ship.trade_silver, 99, "a home ship has no second purse")
	check_eq(_host.get_resource("silver"), 6, "the host is paid by the owner")
	owner.resources = owner_saved


func _test_barter_fallback() -> void:
	_clear()
	_host.resources["iron"] = 8
	var ship := _outside(0)
	ship.cargo["wool"] = 6
	var offer: Dictionary = TradeEvent.generate(ship, _pid)
	check(str(offer.get("data", {}).get("pay", "")) != "silver", "without silver the visit is goods for goods")
	TradeEvent.apply(ship, offer, "yes", _pid)
	check_eq(_host.get_resource("silver"), 0, "barter does not mint silver")
	check_eq(ship.trade_silver, 0, "barter does not pay the ship in silver")
	check(_host.get_resource("wool") > 0, "the farm receives wool")
	check(int(ship.cargo.get("iron", 0)) > 0, "the ship receives iron")


func _test_food_and_refusals() -> void:
	_clear()
	_host.resources["silver"] = 20
	_host.resources["fish"] = 10
	var ship := _outside(20)
	ship.cargo["fish"] = 4
	check(TradeEvent.generate(ship, _pid).is_empty(), "food is not a local offer")
	ship.cargo.clear()
	ship.cargo["iron"] = 2
	var short := {
		"type": "Trade",
		"data": {"pay": "silver", "buyer": "host", "resource": "iron", "amount": 8, "price": 4, "ship_id": ship.id, "host_id": _pid},
	}
	TradeEvent.apply(ship, short, "yes", _pid)
	check_eq(int(ship.cargo.get("iron", 0)), 2, "a short cargo is not sold")
	check_eq(_host.get_resource("silver"), 20, "a refused sale keeps the silver")
	ship.cargo.clear()
	ship.cargo["fish"] = ship.cargo_capacity
	_host.resources["lumber"] = 4
	check(TradeEvent.generate(ship, _pid).is_empty(), "a full hold is not offered a purchase")


func _test_price_is_rechecked() -> void:
	_clear()
	_host.resources["silver"] = 4
	var ship := _outside(0)
	ship.cargo["iron"] = 2
	var offer: Dictionary = TradeEvent.generate(ship, _pid)
	check_eq(int(offer.get("data", {}).get("amount", 0)), 1, "the offer uses the price at the visit")
	Market.pressure["iron"] = 5
	TradeEvent.apply(ship, offer, "yes", _pid)
	check_eq(_host.get_resource("silver"), 4, "a higher price at the handshake is refused")
	check_eq(int(ship.cargo.get("iron", 0)), 2, "the cargo stays when the price no longer fits")
	Market.pressure.erase("iron")
	_clear()
	_host.resources["silver"] = 20
	ship = _outside(0)
	ship.cargo["iron"] = 2
	var forged := {
		"type": "Trade",
		"data": {"pay": "silver", "buyer": "host", "resource": "iron", "amount": 1, "price": 1, "ship_id": ship.id, "host_id": _pid},
	}
	TradeEvent.apply(ship, forged, "yes", _pid)
	check_eq(_host.get_resource("silver"), 20, "a price other than the public price is refused")
	check_eq(int(ship.cargo.get("iron", 0)), 2, "a forged price leaves the cargo")


func _test_save() -> void:
	var ship := _outside(20)
	var restored: ShipUnit = ShipUnit.from_dict(ship.to_dict())
	check_eq(restored.trade_silver, 20, "the foreign purse is saved")
	var old: Dictionary = ship.to_dict()
	old.erase("trade_silver")
	check_eq(ShipUnit.from_dict(old).trade_silver, 0, "an old ship without a purse loads as 0")
	ship.event = {"type": "Trade", "data": {"pay": "silver", "resource": "iron", "amount": 1, "price": 4, "buyer": "host"}}
	var pending: ShipUnit = ShipUnit.from_dict(ship.to_dict())
	check_eq(str(pending.event.get("data", {}).get("pay", "")), "silver", "a pending silver offer is saved")


func _test_ai_choice() -> void:
	_clear()
	_host.resources["silver"] = 8
	_host.resources["iron"] = 0
	var ship := _outside(0)
	ship.cargo["iron"] = 1
	var offer: Dictionary = TradeEvent.generate(ship, _pid)
	ship.event = offer
	var ai := AiEventResolver.new()
	check_eq(ai.resolve_event(ship, _pid), "yes", "a farm short of iron accepts the purchase")
	_host.resources["iron"] = 100
	check_eq(ai.resolve_event(ship, _pid), "no", "a farm full of iron declines the purchase")
	_clear()
	_host.resources["lumber"] = 100
	ship = _outside(20)
	offer = TradeEvent.generate(ship, _pid)
	ship.event = offer
	check_eq(ai.resolve_event(ship, _pid), "yes", "a farm with surplus lumber accepts the sale")
	_host.resources["lumber"] = 0
	ship.cargo.clear()
	ship.event = {"type": "Trade", "data": {"pay": "silver", "buyer": "ship", "resource": "lumber", "amount": 1}}
	check_eq(ai.resolve_event(ship, _pid), "no", "a farm without the good declines the sale")


func _test_explicit_barter() -> void:
	_clear()
	_host.resources["iron"] = 6
	_host.resources["silver"] = 5
	var ship := _outside(20)
	ship.cargo["wool"] = 4
	ship.event = {"type": "Trade", "target_player_id": _pid, "data": {"cargo_resource": "wool", "cargo_amount": 2, "want_resource": "iron", "want_amount": 1}}
	Events.apply_event_choice(ship, "yes", _pid)
	check_eq(_host.get_resource("wool"), 2, "an explicit barter still delivers the cargo")
	check_eq(_host.get_resource("iron"), 5, "an explicit barter still takes the goods")
	check_eq(_host.get_resource("silver"), 5, "an explicit barter does not touch silver")
	check_eq(ship.trade_silver, 20, "an explicit barter does not touch the ship purse")


func _clear() -> void:
	_host.resources = {"silver": 0}


func _outside(silver: int) -> ShipUnit:
	var ship := ShipUnit.new(30, "Gjester", 1)
	ship.is_outside = true
	ship.trade_silver = silver
	return ship


func _index_of(player_id: String) -> int:
	for i in GameSession.players.size():
		var person: Player = GameSession.players[i]
		if person and person.id == player_id:
			return i
	return -1
