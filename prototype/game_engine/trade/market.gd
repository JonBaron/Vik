extends RefCounted
class_name Market
## One public market beyond the sea. One price per good, and it does not read anyone's stores.
## A ship may trade only while market_phase is PHASE_AT_MARKET. The voyage (#13) is what sets that.

const PHASE_AT_MARKET := "at_market"

static var pressure: Dictionary = {}
static var last_tick: int = -1


static func reset() -> void:
	pressure = {}
	last_tick = -1


static func base_price(resource_id: String) -> int:
	return ResourceValues.get_base_silver_value(resource_id)


static func is_good(resource_id: String) -> bool:
	return base_price(resource_id) > 0


static func public_price(resource_id: String) -> int:
	var b: int = base_price(resource_id)
	if b <= 0:
		return 0
	return _price_from(b, int(pressure.get(resource_id, 0)))


static func quote_buy(resource_id: String, amount: int) -> int:
	return _quote(resource_id, amount, true)


static func quote_sell(resource_id: String, amount: int) -> int:
	return _quote(resource_id, amount, false)


static func execute_buy(player_id: String, ship_id: int, resource_id: String, amount: int) -> Dictionary:
	return _execute(player_id, ship_id, resource_id, amount, true)


static func execute_sell(player_id: String, ship_id: int, resource_id: String, amount: int) -> Dictionary:
	return _execute(player_id, ship_id, resource_id, amount, false)


## One step toward 0 per elapsed month. The first call in a new game only records the tick.
static func relax_month(tick: int) -> void:
	if tick < 0 or tick <= last_tick:
		return
	if last_tick < 0:
		last_tick = tick
		return
	var steps: int = tick - last_tick
	for _step in steps:
		var keys: Array = pressure.keys()
		for resource_id in keys:
			var pressed: int = int(pressure[resource_id])
			if pressed > 0:
				pressed -= 1
			elif pressed < 0:
				pressed += 1
			if pressed == 0:
				pressure.erase(resource_id)
			else:
				pressure[resource_id] = pressed
	last_tick = tick


static func to_dict() -> Dictionary:
	return {"pressure": pressure.duplicate(), "last_tick": last_tick}


static func restore(data: Dictionary) -> void:
	pressure = {}
	var saved: Dictionary = data.get("pressure", {})
	for resource_id in saved:
		var pressed: int = int(saved[resource_id])
		if pressed != 0:
			pressure[str(resource_id)] = pressed
	if data.has("last_tick"):
		last_tick = int(data.get("last_tick", -1))
	else:
		last_tick = GameState.tick_count


static func _quote(resource_id: String, amount: int, buying: bool) -> int:
	if amount <= 0 or not is_good(resource_id):
		return 0
	var book: Dictionary = _copy_pressure()
	return _walk(book, resource_id, amount, buying)


static func _execute(player_id: String, ship_id: int, resource_id: String, amount: int, buying: bool) -> Dictionary:
	if amount <= 0:
		return _no(PlayerCommand.NEGATIVE_AMOUNT)
	if not is_good(resource_id):
		return _no(PlayerCommand.UNKNOWN_ID)
	var owner: Player = GameState.get_player(player_id)
	if owner == null:
		return _no(PlayerCommand.INVALID_OWNER)
	var unit: ShipUnit = GameState.get_ship(ship_id)
	if unit == null:
		return _no(PlayerCommand.UNKNOWN_ID)
	if GameState.get_player_id_at_index(unit.home_player_index) != player_id:
		return _no(PlayerCommand.INVALID_OWNER)
	if unit.market_phase != PHASE_AT_MARKET:
		return _no(PlayerCommand.UNAVAILABLE)
	var book: Dictionary = _copy_pressure()
	var total: int = _walk(book, resource_id, amount, buying)
	if buying:
		if owner.get_resource(ResourceConstants.Id.SILVER) < total:
			return _no(PlayerCommand.INSUFFICIENT_RESOURCES)
		if unit.cargo_capacity - unit.cargo_total() < amount:
			return _no(PlayerCommand.INSUFFICIENT_RESOURCES)
	elif int(unit.cargo.get(resource_id, 0)) < amount:
		return _no(PlayerCommand.INSUFFICIENT_RESOURCES)
	_store(book)
	if buying:
		owner.remove_resource(ResourceConstants.Id.SILVER, total)
		unit.add_cargo(resource_id, amount)
		ObserverLog.log_player(player_id, "  [Marked] kjøpte %d %s for %d sølv" % [amount, resource_id, total])
	else:
		var left: int = int(unit.cargo.get(resource_id, 0)) - amount
		if left <= 0:
			unit.cargo.erase(resource_id)
		else:
			unit.cargo[resource_id] = left
		owner.add_resource(ResourceConstants.Id.SILVER, total)
		ObserverLog.log_player(player_id, "  [Marked] solgte %d %s for %d sølv" % [amount, resource_id, total])
	return {"ok": true, "reason": PlayerCommand.OK, "silver": total}


static func _price_from(b: int, pressed: int) -> int:
	var stepped: int = b + _trunc_div(pressed, 5)
	return clampi(stepped, 1, 3 * b)


static func _trunc_div(n: int, d: int) -> int:
	return int(float(n) / float(d))


static func _pressure_min(b: int) -> int:
	return 5 * (1 - b)


static func _pressure_max(b: int) -> int:
	return 5 * (3 * b - b)


static func _copy_pressure() -> Dictionary:
	var book: Dictionary = {}
	for resource_id in pressure:
		book[resource_id] = int(pressure[resource_id])
	return book


static func _walk(book: Dictionary, resource_id: String, amount: int, buying: bool) -> int:
	var b: int = base_price(resource_id)
	var pressed: int = int(book.get(resource_id, 0))
	var total: int = 0
	var lo: int = _pressure_min(b)
	var hi: int = _pressure_max(b)
	for _unit_index in amount:
		var price: int = _price_from(b, pressed)
		if buying:
			total += price + 1
			pressed += 1
		else:
			total += maxi(1, price - 1)
			pressed -= 1
		pressed = clampi(pressed, lo, hi)
	if pressed == 0:
		book.erase(resource_id)
	else:
		book[resource_id] = pressed
	return total


static func _store(book: Dictionary) -> void:
	pressure = {}
	for resource_id in book:
		var pressed: int = int(book[resource_id])
		if pressed != 0:
			pressure[str(resource_id)] = pressed


static func _no(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}
