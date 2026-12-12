extends "res://tests/test_suite.gd"
## Silver and the one public market. Prices ignore stores. A ship trades only at the market.

const RAW: Array[String] = ["lumber", "crops", "fish", "wool", "bog_iron"]
const REFINED: Array[String] = ["planks", "cloth", "iron", "ship_parts"]

var _pid: String = ""
var _ship: ShipUnit
var _player: Player


func _run_tests() -> void:
	_test_prices()
	var grid := _founded_world()
	_test_refusals()
	_test_planks_example()
	_test_split_matches_one_order()
	_test_no_round_trip_profit()
	_test_save_and_legacy()
	_test_local_trade_and_raid()
	_test_price_ignores_stores()
	_cleanup(grid)


func _test_prices() -> void:
	Market.reset()
	for rid in RAW:
		check_eq(Market.base_price(rid), 2, "%s costs 2" % rid)
		check(Market.is_good(rid), "%s is a market good" % rid)
	for rid in REFINED:
		check_eq(Market.base_price(rid), 4, "%s costs 4" % rid)
	check_eq(Market.base_price("sail"), 8, "a sail costs 8")
	check(not Market.is_good("honor"), "honor is not a market good")
	check(not Market.is_good("silver"), "silver is not a market good")
	check(not ResourceValues.is_tradeable("fish"), "food is not local trade")
	check(Market.is_good("fish"), "the market still buys food")
	check(not ResourceValues.is_cargo("silver"), "silver is not cargo")
	check(not ResourceValues.is_cargo("honor"), "honor is not cargo")
	check_eq(Market.public_price("planks"), 4, "planks start at the base price")
	check_eq(Market.quote_sell("planks", 1), 3, "the market pays 3 for one plank")
	check_eq(Market.quote_buy("planks", 1), 5, "one plank costs 5 at the base price")
	check_eq(Market.quote_sell("planks", 5), 15, "five planks pay 3 each before the price falls")
	check_eq(int(Market.pressure.get("planks", 0)), 0, "a quote does not move the price")
	check_eq(Market.quote_sell("planks", 0), 0, "a zero quote is empty")
	check_eq(Market.quote_buy("honor", 1), 0, "honor has no quote")
	Market.pressure["planks"] = -4
	check_eq(Market.public_price("planks"), 4, "pressure -4 still prices planks at 4")
	Market.pressure["planks"] = -5
	check_eq(Market.public_price("planks"), 3, "pressure -5 prices planks at 3")
	Market.pressure["planks"] = 5
	check_eq(Market.public_price("planks"), 5, "pressure 5 prices planks at 5")
	Market.pressure["planks"] = 100
	check_eq(Market.public_price("planks"), 12, "the price stops at three times the base")
	var rt = Resources.get_by_id("silver")
	check(rt != null and rt.name == "Sølv", "silver is shown as Sølv")
	Market.reset()


func _test_refusals() -> void:
	_fresh()
	_ship.market_phase = ""
	_ship.cargo["lumber"] = 3
	var land: int = _player.get_resource("lumber")
	var refused := Market.execute_sell(_pid, _ship.id, "lumber", 3)
	check(not refused.ok, "a ship at home cannot sell")
	check_eq(str(refused.reason), PlayerCommand.UNAVAILABLE, "home trade is unavailable")
	check_eq(int(_ship.cargo.get("lumber", 0)), 3, "a refusal keeps the cargo")
	check_eq(_player.get_resource("lumber"), land, "a refusal keeps the farm lumber")
	check_eq(_player.get_resource("silver"), 0, "a refusal pays nothing")
	check_eq(int(Market.pressure.get("lumber", 0)), 0, "a refusal does not move the price")
	_ship.market_phase = Market.PHASE_AT_MARKET
	_ship.cargo.clear()
	_player.resources["lumber"] = 6
	var from_farm := Market.execute_sell(_pid, _ship.id, "lumber", 2)
	check(not from_farm.ok, "the farm store is not for sale")
	check_eq(_player.get_resource("lumber"), 6, "the farm lumber stays")
	var zero := Market.execute_sell(_pid, _ship.id, "planks", 0)
	check_eq(str(zero.reason), PlayerCommand.NEGATIVE_AMOUNT, "zero is not an order")
	var honor := Market.execute_buy(_pid, _ship.id, "honor", 1)
	check_eq(str(honor.reason), PlayerCommand.UNKNOWN_ID, "honor cannot be bought")
	var silver := Market.execute_sell(_pid, _ship.id, "silver", 1)
	check_eq(str(silver.reason), PlayerCommand.UNKNOWN_ID, "silver cannot be sold")
	var missing := Market.execute_sell(_pid, 99999, "lumber", 1)
	check_eq(str(missing.reason), PlayerCommand.UNKNOWN_ID, "an unknown ship is refused")
	var other := GameState.get_player_id_at_index(1)
	_ship.cargo["lumber"] = 2
	var foreign := Market.execute_sell(other, _ship.id, "lumber", 1)
	check_eq(str(foreign.reason), PlayerCommand.INVALID_OWNER, "another player cannot use the ship")
	check_eq(int(_ship.cargo.get("lumber", 0)), 2, "the foreign order keeps the cargo")
	_ship.cargo.clear()
	_player.resources["silver"] = 4
	var poor := Market.execute_buy(_pid, _ship.id, "planks", 1)
	check(not poor.ok, "four silver cannot buy a plank")
	check_eq(_player.get_resource("silver"), 4, "a short balance is unchanged")
	check_eq(int(Market.pressure.get("planks", 0)), 0, "a short balance does not move the price")
	_player.resources["silver"] = 100
	_ship.add_cargo("fish", 100)
	check_eq(_ship.cargo_total(), _ship.cargo_capacity, "the hold is full")
	var packed := Market.execute_buy(_pid, _ship.id, "planks", 1)
	check(not packed.ok, "a full hold cannot buy")
	check_eq(_player.get_resource("silver"), 100, "a full hold spends nothing")
	check_eq(_ship.add_cargo("silver", 5), 0, "silver cannot be loaded")
	_ship.cargo.clear()


func _test_planks_example() -> void:
	_fresh()
	_ship.cargo["planks"] = 1
	var one := Market.execute_sell(_pid, _ship.id, "planks", 1)
	check(one.ok, "one plank is sold")
	check_eq(int(one.silver), 3, "one plank pays 3")
	check_eq(_player.get_resource("silver"), 3, "the balance is 3")
	check_eq(int(Market.pressure.get("planks", 0)), -1, "one sale presses the price down")
	check_eq(Market.public_price("planks"), 4, "one sale leaves the posted price")
	_fresh()
	check_eq(Market.quote_buy("planks", 1), 5, "one plank still costs 5 before any sale")
	_ship.cargo["planks"] = 5
	var five := Market.execute_sell(_pid, _ship.id, "planks", 5)
	check(one.ok and five.ok, "five planks are sold")
	check_eq(_player.get_resource("silver"), 15, "five planks pay 15")
	check_eq(int(Market.pressure.get("planks", 0)), -5, "five sales leave pressure -5")
	check_eq(Market.public_price("planks"), 3, "the posted price is 3")
	var blocked := Market.execute_buy(_pid, _ship.id, "planks", 20)
	check(not blocked.ok, "the balance cannot cover twenty planks")
	check_eq(int(Market.pressure.get("planks", 0)), -5, "the refused purchase leaves the pressure")
	check_eq(_player.get_resource("silver"), 15, "the refused purchase leaves the balance")
	Market.relax_month(1)
	check_eq(int(Market.pressure.get("planks", 0)), -4, "a quiet month moves pressure to -4")
	check_eq(Market.public_price("planks"), 4, "the posted price returns to 4")
	var fish := Market.execute_buy(_pid, _ship.id, "fish", 1)
	check(fish.ok, "the market sells food")
	check_eq(int(_ship.cargo.get("fish", 0)), 1, "the fish is aboard")
	check(_player.get_resource("silver") < 15, "the fish was paid for")


func _test_split_matches_one_order() -> void:
	_fresh()
	_ship.cargo["planks"] = 6
	var quoted: int = Market.quote_sell("planks", 6)
	check(Market.execute_sell(_pid, _ship.id, "planks", 6).ok, "six planks sell as one order")
	var silver_one: int = _player.get_resource("silver")
	var pressure_one: int = int(Market.pressure.get("planks", 0))
	check_eq(silver_one, quoted, "the quote is the amount paid")
	_fresh()
	_ship.cargo["planks"] = 6
	check(Market.execute_sell(_pid, _ship.id, "planks", 2).ok, "the first part sells")
	check(Market.execute_sell(_pid, _ship.id, "planks", 4).ok, "the second part sells")
	check_eq(_player.get_resource("silver"), silver_one, "splitting the sale pays the same")
	check_eq(int(Market.pressure.get("planks", 0)), pressure_one, "splitting the sale ends at the same price")


func _test_no_round_trip_profit() -> void:
	_fresh()
	_player.resources["silver"] = 40
	check(Market.execute_buy(_pid, _ship.id, "planks", 4).ok, "four planks are bought")
	check(Market.execute_sell(_pid, _ship.id, "planks", 4).ok, "the same planks are sold back")
	check(_player.get_resource("silver") < 40, "buying and selling the planks loses silver")
	_fresh()
	_player.resources["silver"] = 40
	_ship.cargo["iron"] = 4
	check(Market.execute_sell(_pid, _ship.id, "iron", 4).ok, "four iron are sold")
	check(Market.execute_buy(_pid, _ship.id, "iron", 4).ok, "the same iron are bought back")
	check(_player.get_resource("silver") < 40, "buying them back costs more than the sale")


func _test_save_and_legacy() -> void:
	_fresh()
	_ship.cargo["wool"] = 3
	check(Market.execute_sell(_pid, _ship.id, "wool", 3).ok, "wool is sold before the save")
	var silver: int = _player.get_resource("silver")
	var pressed: int = int(Market.pressure.get("wool", 0))
	var ship_id: int = _ship.id
	var saved: Dictionary = SaveSystem._serialize_game_state()
	_player.resources["silver"] = 0
	Market.reset()
	GameState.apply_loaded_state(saved)
	_rebind(ship_id)
	check_eq(_player.get_resource("silver"), silver, "silver reloads")
	check_eq(int(Market.pressure.get("wool", 0)), pressed, "pressure reloads")
	check_eq(_ship.market_phase, Market.PHASE_AT_MARKET, "the market phase reloads")
	var legacy: Dictionary = saved.duplicate(true)
	legacy.resources.erase("silver")
	for pid in legacy.family_states:
		(legacy.family_states[pid] as Dictionary).erase("silver")
	(legacy.fleet as Dictionary).erase("market")
	GameState.apply_loaded_state(legacy)
	_rebind(ship_id)
	check_eq(_player.get_resource("silver"), 0, "a save without silver loads as 0")
	check_eq(int(Market.pressure.get("wool", 0)), 0, "a save without a market has no pressure")


func _test_local_trade_and_raid() -> void:
	_fresh()
	_player.resources["planks"] = 10
	_player.resources["silver"] = 6
	_ship.cargo["iron"] = 4
	var before: int = int(Market.pressure.get("iron", 0))
	var offer: Dictionary = TradeEvent.generate(_ship, _pid)
	check(not offer.is_empty(), "the visitor still offers a local barter")
	TradeEvent.apply(_ship, offer, "yes", _pid)
	check_eq(int(Market.pressure.get("iron", 0)), before, "local barter does not move the market")
	check_eq(_player.get_resource("silver"), 6, "local barter does not mint silver")
	_ship.cargo.clear()
	_player.resources["lumber"] = 2
	_player.resources["silver"] = 9
	RaidEvent.apply(_ship, _pid)
	check_eq(_player.get_resource("silver"), 9, "a raid cannot take silver")
	check(int(_ship.cargo.get("silver", 0)) == 0, "silver never becomes loot")
	check(_player.get_resource("lumber") < 2, "a raid still takes lumber")


func _test_price_ignores_stores() -> void:
	_fresh()
	var posted: int = Market.public_price("lumber")
	_player.resources["lumber"] = 0
	var other_id: String = GameState.get_player_id_at_index(1)
	var other: Player = GameState.get_player(other_id)
	other.resources["lumber"] = 40
	check_eq(Market.public_price("lumber"), posted, "another farm's lumber does not change the price")
	_player.resources["lumber"] = 80
	check_eq(Market.public_price("lumber"), posted, "our own lumber does not change the price")
	var scarce: float = PlayerValueModel.get_subjective_value(other_id, "lumber")
	var crowded: float = PlayerValueModel.get_subjective_value(_pid, "lumber")
	check(scarce > crowded, "a short store values lumber more than a full one")
	check(PlayerValueModel.get_subjective_value(_pid, "honor") == 0.0, "honor has no market value")


func _fresh() -> void:
	Market.reset()
	Market.last_tick = 0
	_ship.market_phase = Market.PHASE_AT_MARKET
	_ship.cargo.clear()
	_player.resources["silver"] = 0


func _rebind(ship_id: int) -> void:
	_player = GameState.get_player(_pid)
	_ship = GameState.get_ship(ship_id)


func _founded_world() -> WorldGrid:
	var grid := WorldGrid.new()
	add_child(grid)
	GameSession.create_ai_only_session(grid, 4)
	GameState.spawn_starter_boats()
	var sites := SettlementSite.packed_centers(grid)
	var landings := SettlementSite.open_landings(grid, sites[0])
	var ship: ShipUnit = GameState.get_player_ships(0)[0]
	var owner := GameState.get_player(GameState.get_player_id_at_index(0))
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			owner.exploration.reveal(grid, sites[0] + Vector2i(dx, dy), 0)
	owner.exploration.reveal(grid, landings[0], 1)
	ship.tile_pos = landings[0]
	_pid = owner.id
	check(PlayerCommand.apply(_pid, "found_settlement", {"ship_id": ship.id, "center": sites[0]}).ok, "the farm exists")
	_player = GameState.get_player(_pid)
	_ship = GameState.get_ship(ship.id)
	check_eq(_player.get_resource("silver"), 0, "a new farm has no silver")
	return grid


func _cleanup(grid: WorldGrid) -> void:
	GameState.clear_ships()
	GameSession.clear_tile_world()
	grid.free()
