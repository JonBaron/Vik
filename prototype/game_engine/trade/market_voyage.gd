extends RefCounted
class_name MarketVoyage
## A rigged ship sails to a known edge, spends seven months off the map, and comes home the same way.
## The market month sells and buys once through Market. Spec: Spec/Implementasjon/Markedsreise.md

const PHASE_TO_EDGE := "to_edge"
const PHASE_OUTBOUND := "outbound"
const PHASE_INBOUND := "inbound"
const PHASE_REENTRY := "reentry"
const OUTBOUND_MONTHS := 3
const INBOUND_MONTHS := 3
const SUPPLY_FOOD := 2


static func depart(player_id: String, ship_id: int, export_resource: String, export_amount: int, import_resource: String, import_max: int) -> String:
	var owner := GameState.get_player(player_id)
	if owner == null:
		return PlayerCommand.INVALID_OWNER
	var unit := GameState.get_ship(ship_id)
	if unit == null:
		return PlayerCommand.UNKNOWN_ID
	if GameState.get_player_id_at_index(unit.home_player_index) != player_id:
		return PlayerCommand.INVALID_OWNER
	if not unit.docked:
		return PlayerCommand.DUPLICATE
	if unit.rom < 3 or not unit.has_rig:
		return PlayerCommand.UNAVAILABLE
	if not VoyageRules.can_set_out(GameState.season):
		return PlayerCommand.UNAVAILABLE
	if export_amount < 0 or import_max < 0:
		return PlayerCommand.NEGATIVE_AMOUNT
	if export_amount == 0 and import_max == 0:
		return PlayerCommand.UNAVAILABLE
	if export_amount > 0 and not Market.is_good(export_resource):
		return PlayerCommand.UNKNOWN_ID
	if import_max > 0 and not Market.is_good(import_resource):
		return PlayerCommand.UNKNOWN_ID
	if export_amount > unit.cargo_capacity - unit.cargo_total():
		return PlayerCommand.INSUFFICIENT_RESOURCES
	if export_amount > 0 and owner.get_resource(export_resource) < export_amount:
		return PlayerCommand.INSUFFICIENT_RESOURCES
	var food := _food_take(owner, export_resource, export_amount)
	if food.is_empty():
		return PlayerCommand.INSUFFICIENT_RESOURCES
	if not GameState.can_crew_ship(unit.home_player_index, unit.rom):
		return PlayerCommand.INSUFFICIENT_CREW
	var launch := _launch_tile(unit)
	if launch.x < 0:
		return PlayerCommand.UNAVAILABLE
	var edge := _known_edge(owner, launch)
	if edge.x < 0:
		return PlayerCommand.UNAVAILABLE
	_spend(owner, export_resource, export_amount, food)
	if not FamilyCrew.assign(unit, owner, GameState.fleet.ships, GameState.tick_count):
		_refund(owner, export_resource, export_amount, food)
		return PlayerCommand.INSUFFICIENT_CREW
	if export_amount > 0 and unit.add_cargo(export_resource, export_amount) < export_amount:
		FamilyCrew.release(unit)
		_refund(owner, export_resource, export_amount, food)
		unit.cargo.erase(export_resource)
		return PlayerCommand.INSUFFICIENT_RESOURCES
	unit.launched_tick = GameState.tick_count
	unit.docked = false
	unit.port_turns = 0
	unit.returning = false
	unit.tile_pos = launch
	unit.task = ShipUnit.TASK_MARKET
	unit.market_phase = PHASE_TO_EDGE
	unit.market_months = 0
	unit.market_done = false
	unit.market_edge = edge
	unit.market_plan = {
		"export": export_resource,
		"export_amount": export_amount,
		"import": import_resource,
		"import_max": import_max,
	}
	unit.voyage_traded = false
	unit.voyage_discovered = false
	unit.voyage_honor_paid = false
	unit.fished_turns = 0
	_log(unit, "avreise")
	return PlayerCommand.OK


static func advance_all() -> void:
	for unit in GameState.fleet.ships:
		if unit.task == ShipUnit.TASK_MARKET:
			advance(unit)


static func advance(unit: ShipUnit) -> void:
	match unit.market_phase:
		PHASE_OUTBOUND:
			unit.market_months += 1
			if unit.market_months >= OUTBOUND_MONTHS:
				unit.market_phase = Market.PHASE_AT_MARKET
				unit.market_months = 0
				_log(unit, "marked")
			else:
				_log(unit, "ute")
		Market.PHASE_AT_MARKET:
			if not unit.market_done:
				unit.market_done = true
				_trade(unit)
				_log(unit, "handlet")
			else:
				unit.market_phase = PHASE_INBOUND
				unit.market_months = 1
				_log(unit, "hjem")
		PHASE_INBOUND:
			unit.market_months += 1
			if unit.market_months >= INBOUND_MONTHS:
				unit.market_phase = PHASE_REENTRY
				unit.market_months = 0
				_log(unit, "kant")
				try_reenter(unit)
			else:
				_log(unit, "hjem")
		PHASE_REENTRY:
			try_reenter(unit)


static func leave_map(unit: ShipUnit) -> void:
	if unit.market_phase != PHASE_TO_EDGE:
		return
	unit.market_phase = PHASE_OUTBOUND
	unit.market_months = 0
	unit.tile_pos = Vector2i(-1, -1)
	_log(unit, "ute")


static func try_reenter(unit: ShipUnit) -> void:
	if unit.market_phase != PHASE_REENTRY:
		return
	var grid = GameState.world_grid
	if grid == null or unit.market_edge.x < 0:
		_log(unit, "venter")
		return
	var terrain := str(grid.get_terrain_at(unit.market_edge))
	if terrain != Tiles.DeepSea.Id and terrain != Tiles.Coast.Id:
		_log(unit, "venter")
		return
	if unit.market_edge in GameState.fleet.occupied_tiles():
		_log(unit, "venter")
		return
	unit.tile_pos = unit.market_edge
	unit.market_phase = ""
	unit.returning = true
	_log(unit, "inn")


static func is_off_map(unit: ShipUnit) -> bool:
	return unit.task == ShipUnit.TASK_MARKET and unit.tile_pos.x < 0


static func _trade(unit: ShipUnit) -> void:
	var plan: Dictionary = unit.market_plan
	var player_id := GameState.get_player_id_at_index(unit.home_player_index)
	var owner := GameState.get_player(player_id)
	if owner == null:
		return
	var export_resource := str(plan.get("export", ""))
	var export_amount := int(plan.get("export_amount", 0))
	if export_amount > 0:
		var sold: Dictionary = Market.execute_sell(player_id, unit.id, export_resource, export_amount)
		if bool(sold.get("ok", false)):
			unit.voyage_traded = true
	var import_resource := str(plan.get("import", ""))
	var import_max := int(plan.get("import_max", 0))
	var room := unit.cargo_capacity - unit.cargo_total()
	var qty := _affordable(import_resource, mini(import_max, room), owner.get_resource(ResourceConstants.Id.SILVER))
	if qty <= 0:
		return
	var bought: Dictionary = Market.execute_buy(player_id, unit.id, import_resource, qty)
	if bool(bought.get("ok", false)):
		unit.voyage_traded = true


static func _affordable(resource_id: String, limit: int, silver: int) -> int:
	var qty := 0
	for n in range(1, limit + 1):
		if Market.quote_buy(resource_id, n) > silver:
			break
		qty = n
	return qty


static func _food_take(owner: Player, export_resource: String, export_amount: int) -> Dictionary:
	var fish := owner.get_resource(ResourceConstants.Id.FISH)
	var crops := owner.get_resource(ResourceConstants.Id.CROPS)
	if export_resource == ResourceConstants.Id.FISH:
		fish -= export_amount
	elif export_resource == ResourceConstants.Id.CROPS:
		crops -= export_amount
	if fish < 0 or crops < 0:
		return {}
	var need := SUPPLY_FOOD
	var from_fish := mini(fish, need)
	need -= from_fish
	var from_crops := mini(crops, need)
	need -= from_crops
	if need > 0:
		return {}
	return {"fish": from_fish, "crops": from_crops}


static func _spend(owner: Player, export_resource: String, export_amount: int, food: Dictionary) -> void:
	var fish := int(food.get("fish", 0))
	var crops := int(food.get("crops", 0))
	if export_resource == ResourceConstants.Id.FISH:
		fish += export_amount
	elif export_resource == ResourceConstants.Id.CROPS:
		crops += export_amount
	elif export_amount > 0:
		owner.remove_resource(export_resource, export_amount)
	if fish > 0:
		owner.remove_resource(ResourceConstants.Id.FISH, fish)
	if crops > 0:
		owner.remove_resource(ResourceConstants.Id.CROPS, crops)


static func _refund(owner: Player, export_resource: String, export_amount: int, food: Dictionary) -> void:
	var fish := int(food.get("fish", 0))
	var crops := int(food.get("crops", 0))
	if export_resource == ResourceConstants.Id.FISH:
		fish += export_amount
	elif export_resource == ResourceConstants.Id.CROPS:
		crops += export_amount
	elif export_amount > 0:
		owner.add_resource(export_resource, export_amount)
	if fish > 0:
		owner.add_resource(ResourceConstants.Id.FISH, fish)
	if crops > 0:
		owner.add_resource(ResourceConstants.Id.CROPS, crops)


static func _launch_tile(unit: ShipUnit) -> Vector2i:
	var grid = GameState.world_grid
	if grid == null or not grid.has_method("get_water_tiles_near_settlement"):
		return Vector2i(-1, -1)
	var tiles: Array = grid.get_water_tiles_near_settlement(unit.home_player_index, 1.0, 4.0, GameState.fleet.occupied_tiles())
	if tiles.is_empty():
		return Vector2i(-1, -1)
	return tiles[0]


static func _known_edge(owner: Player, from_pos: Vector2i) -> Vector2i:
	var grid = GameState.world_grid
	if grid == null:
		return Vector2i(-1, -1)
	var best := Vector2i(-1, -1)
	var best_dist := 0x3fffffff
	var size: int = grid.grid_size
	for x in range(size):
		for y in range(size):
			var on_edge := x == 0 or y == 0 or x == size - 1 or y == size - 1
			if not on_edge:
				continue
			var pos := Vector2i(x, y)
			if not owner.exploration.is_discovered(pos):
				continue
			var terrain := str(grid.get_terrain_at(pos))
			if terrain != Tiles.DeepSea.Id and terrain != Tiles.Coast.Id:
				continue
			var dist := absi(pos.x - from_pos.x) + absi(pos.y - from_pos.y)
			if dist < best_dist:
				best_dist = dist
				best = pos
	return best


static func _log(unit: ShipUnit, phase: String) -> void:
	var player_id := GameState.get_player_id_at_index(unit.home_player_index)
	ObserverLog.log_player(player_id, "  [Marked] '%s' %s" % [unit.name, phase])
	if GameState.game_log:
		GameState.game_log.log_move(player_id, "market_voyage", {
			"ship_id": unit.id,
			"phase": phase,
			"plan": unit.market_plan.duplicate(),
			"tick": GameState.tick_count,
		})
