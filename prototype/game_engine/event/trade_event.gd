extends RefCounted
class_name TradeEvent
## Ship-arrived trade. Silver at the public price when both sides can pay, otherwise goods for goods.

const Resources = preload("res://game_engine/economy/resources.gd")
const PlayerValueModel = preload("res://game_engine/economy/player_value_model.gd")
const ResourceValues = preload("res://game_engine/economy/resource_values.gd")

## Silver a foreign ship brings so it can buy before the farms have any.
const OUTSIDE_SILVER := 20


static func generate(unit: ShipUnit, target_player_id: String) -> Dictionary:
	var silver_offer: Dictionary = _silver_offer(unit, target_player_id)
	if not silver_offer.is_empty():
		return silver_offer
	var cargo: Dictionary = unit.cargo
	var cargo_resource: String = ""
	var cargo_amount: int = 0
	for rid in cargo:
		if cargo[rid] > 0 and ResourceValues.is_tradeable(rid):
			cargo_resource = rid
			cargo_amount = cargo[rid]
			break
	if cargo_resource.is_empty() or cargo_amount <= 0:
		return {}
	var want_resource: String = PlayerValueModel.get_best_to_sell(target_player_id, 2, [cargo_resource])
	if want_resource.is_empty():
		return {}
	var target_has: int = GameState.get_player_resource(target_player_id, want_resource)
	var offered_value: int = Market.public_price(cargo_resource)
	var wanted_value: int = Market.public_price(want_resource)
	if offered_value <= 0 or wanted_value <= 0:
		return {}
	var want_amount: int = mini(maxi(1, target_has / 2), unit.cargo_capacity - unit.cargo_total() + cargo_amount)
	want_amount = mini(want_amount, cargo_amount * offered_value / wanted_value)
	if want_amount <= 0:
		return {}
	cargo_amount = ceili(float(want_amount * wanted_value) / float(offered_value))
	if cargo_amount > int(cargo[cargo_resource]) or unit.cargo_total() - cargo_amount + want_amount > unit.cargo_capacity:
		return {}
	var name_cargo: String = _resource_name(cargo_resource)
	var name_want: String = _resource_name(want_resource)
	var body: String = "Fremmede tilbyr %d %s fra skipet sitt mot %d %s. Vil du bytte?" % [cargo_amount, name_cargo, want_amount, name_want]
	return {
		"type": "Trade",
		"title": "Handel",
		"body": body,
		"data": {
			"cargo_resource": cargo_resource,
			"cargo_amount": cargo_amount,
			"want_resource": want_resource,
			"want_amount": want_amount,
			"resource_from": want_resource,
			"resource_to": cargo_resource,
			"amount": want_amount,
		},
		"target_player_id": target_player_id
	}


static func apply(unit: ShipUnit, ev: Dictionary, choice: String, target_player_id: String) -> void:
	if choice != "yes":
		return
	var data: Dictionary = ev.get("data", {})
	if str(data.get("pay", "")) == "silver":
		_apply_silver(unit, data, target_player_id)
		return
	var cargo_res: String = data.get("cargo_resource", "")
	var cargo_amt: int = int(data.get("cargo_amount", 0))
	var want_res: String = data.get("want_resource", "")
	var want_amt: int = int(data.get("want_amount", 0))
	if not ResourceValues.is_tradeable(cargo_res) or not ResourceValues.is_tradeable(want_res):
		return
	if cargo_res == want_res or cargo_amt <= 0 or want_amt <= 0:
		return
	if GameState.get_player(target_player_id) == null or int(unit.cargo.get(cargo_res, 0)) < cargo_amt:
		return
	if GameState.get_player_resource(target_player_id, want_res) < want_amt:
		return
	if unit.cargo_total() - cargo_amt + want_amt > unit.cargo_capacity:
		return
	GameState.remove_player_resource(target_player_id, want_res, want_amt)
	GameState.add_player_resource(target_player_id, cargo_res, cargo_amt)
	unit.cargo[cargo_res] -= cargo_amt
	if unit.cargo[cargo_res] == 0:
		unit.cargo.erase(cargo_res)
	unit.add_cargo(want_res, want_amt)
	unit.voyage_traded = true
	var trader_id := ""
	if unit.home_player_index >= 0:
		trader_id = GameState.get_player_id_at_index(unit.home_player_index)
	ObserverLog.log_players([target_player_id, trader_id], "    [Handel] skip gir %d %s, tar %d %s" % [cargo_amt, cargo_res, want_amt, want_res])


static func _silver_offer(unit: ShipUnit, target_player_id: String) -> Dictionary:
	var host: Player = GameState.get_player(target_player_id)
	if host == null or _same_owner(unit, target_player_id):
		return {}
	var selling: String = _first_tradeable(unit.cargo)
	if not selling.is_empty():
		var stock: int = int(unit.cargo.get(selling, 0))
		var qty: int = _affordable(selling, stock, host.get_resource(ResourceConstants.Id.SILVER), 1000000)
		if qty > 0:
			return _silver_event(unit, target_player_id, selling, qty, "host")
	var buying: String = str(PlayerValueModel.get_best_to_sell(target_player_id, 1, []))
	if buying.is_empty():
		return {}
	var space: int = unit.cargo_capacity - unit.cargo_total()
	var host_stock: int = host.get_resource(buying)
	var buy_qty: int = _affordable(buying, host_stock, _ship_silver(unit), space)
	if buy_qty <= 0:
		return {}
	return _silver_event(unit, target_player_id, buying, buy_qty, "ship")


static func _silver_event(unit: ShipUnit, target_player_id: String, resource_id: String, amount: int, buyer: String) -> Dictionary:
	var price: int = Market.public_price(resource_id)
	var cost: int = price * amount
	var name: String = _resource_name(resource_id)
	var body: String = "Fremmede selger %d %s for %d sølv." % [amount, name, cost]
	if buyer == "ship":
		body = "Fremmede kjøper %d %s for %d sølv." % [amount, name, cost]
	return {
		"type": "Trade",
		"title": "Handel",
		"body": body,
		"data": {
			"pay": "silver",
			"buyer": buyer,
			"resource": resource_id,
			"amount": amount,
			"price": price,
			"ship_id": unit.id,
			"host_id": target_player_id,
		},
		"target_player_id": target_player_id,
	}


static func _apply_silver(unit: ShipUnit, data: Dictionary, target_player_id: String) -> void:
	var host: Player = GameState.get_player(target_player_id)
	var resource_id: String = str(data.get("resource", ""))
	var amount: int = int(data.get("amount", 0))
	var buyer: String = str(data.get("buyer", ""))
	if host == null or amount <= 0 or not ResourceValues.is_tradeable(resource_id):
		return
	if _same_owner(unit, target_player_id):
		return
	if int(data.get("ship_id", -1)) != unit.id:
		return
	if str(data.get("host_id", "")) != target_player_id:
		return
	var price: int = int(data.get("price", 0))
	if price <= 0 or price != Market.public_price(resource_id):
		return
	var cost: int = price * amount
	if buyer == "host":
		if int(unit.cargo.get(resource_id, 0)) < amount:
			return
		if host.get_resource(ResourceConstants.Id.SILVER) < cost:
			return
		if not host.remove_resource(ResourceConstants.Id.SILVER, cost):
			return
		if not _add_ship_silver(unit, cost):
			host.add_resource(ResourceConstants.Id.SILVER, cost)
			return
		var left: int = int(unit.cargo.get(resource_id, 0)) - amount
		if left <= 0:
			unit.cargo.erase(resource_id)
		else:
			unit.cargo[resource_id] = left
		host.add_resource(resource_id, amount)
	elif buyer == "ship":
		if host.get_resource(resource_id) < amount:
			return
		if unit.cargo_capacity - unit.cargo_total() < amount:
			return
		if _ship_silver(unit) < cost:
			return
		if not _take_ship_silver(unit, cost):
			return
		if not host.remove_resource(resource_id, amount):
			_add_ship_silver(unit, cost)
			return
		var added: int = unit.add_cargo(resource_id, amount)
		if added < amount:
			var aboard: int = int(unit.cargo.get(resource_id, 0)) - added
			if aboard <= 0:
				unit.cargo.erase(resource_id)
			else:
				unit.cargo[resource_id] = aboard
			host.add_resource(resource_id, amount)
			_add_ship_silver(unit, cost)
			return
		host.add_resource(ResourceConstants.Id.SILVER, cost)
	else:
		return
	unit.voyage_traded = true
	var trader_id := ""
	if not unit.is_outside and unit.home_player_index >= 0:
		trader_id = GameState.get_player_id_at_index(unit.home_player_index)
	ObserverLog.log_players([target_player_id, trader_id], "    [Handel] %d %s for %d sølv" % [amount, resource_id, cost])


static func _affordable(resource_id: String, stock: int, silver: int, space: int) -> int:
	var price: int = Market.public_price(resource_id)
	if price <= 0 or stock <= 0 or silver < price or space <= 0:
		return 0
	return mini(stock, mini(space, silver / price))


static func _first_tradeable(cargo: Dictionary) -> String:
	for rid in cargo:
		if int(cargo[rid]) > 0 and ResourceValues.is_tradeable(str(rid)):
			return str(rid)
	return ""


static func _same_owner(unit: ShipUnit, target_player_id: String) -> bool:
	if unit.is_outside or unit.home_player_index < 0:
		return false
	return GameState.get_player_id_at_index(unit.home_player_index) == target_player_id


static func _ship_silver(unit: ShipUnit) -> int:
	if unit.is_outside or unit.home_player_index < 0:
		return maxi(0, unit.trade_silver)
	var owner: Player = GameState.get_player(GameState.get_player_id_at_index(unit.home_player_index))
	if owner == null:
		return 0
	return owner.get_resource(ResourceConstants.Id.SILVER)


static func _add_ship_silver(unit: ShipUnit, amount: int) -> bool:
	if amount < 0:
		return false
	if unit.is_outside or unit.home_player_index < 0:
		unit.trade_silver += amount
		return true
	var owner: Player = GameState.get_player(GameState.get_player_id_at_index(unit.home_player_index))
	if owner == null:
		return false
	owner.add_resource(ResourceConstants.Id.SILVER, amount)
	return true


static func _take_ship_silver(unit: ShipUnit, amount: int) -> bool:
	if amount < 0 or _ship_silver(unit) < amount:
		return false
	if unit.is_outside or unit.home_player_index < 0:
		unit.trade_silver -= amount
		return true
	var owner: Player = GameState.get_player(GameState.get_player_id_at_index(unit.home_player_index))
	if owner == null:
		return false
	return owner.remove_resource(ResourceConstants.Id.SILVER, amount)


static func _resource_name(resource_id: String) -> String:
	var rt = Resources.get_by_id(resource_id)
	if rt:
		return rt.name
	return resource_id
