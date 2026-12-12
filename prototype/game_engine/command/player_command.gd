class_name PlayerCommand
extends RefCounted
## Shared command boundary for human and AI. A rejected command leaves the world unchanged.
## Domain work (barter, raids, production) stays in its own services. Scrapping a ship is #118.

const OK := "ok"
const INVALID_OWNER := "invalid_owner"
const UNKNOWN_ID := "unknown_id"
const UNAVAILABLE := "unavailable"
const NEGATIVE_AMOUNT := "negative_amount"
const DUPLICATE := "duplicate"
const INSUFFICIENT_RESOURCES := "insufficient_resources"
const INSUFFICIENT_CREW := "insufficient_crew"
const INSUFFICIENT_HONOR := "insufficient_honor"

## Paid ships are the naust range. A færing is spawned by the engine, not bought.
const MAX_SHIP_ROM := BuildingConstants.MAX_SHIP_ROM


static func apply(player_id: String, action: String, data: Dictionary = {}) -> Dictionary:
	match action:
		"langhus_slot_toggle":
			return _slot_toggle(player_id, str(data.get("slot_id", "")), bool(data.get("active", true)))
		"langhus_slot_click":
			return _slot_click(player_id, str(data.get("slot_id", "")))
		"spend_resources":
			return _spend(player_id, data.get("cost", {}))
		"build_ship":
			return _build_ship(player_id, int(data.get("rom", 0)), bool(data.get("with_sail", true)), data.get("overrides", {}))
		"cancel_ship_project":
			return _cancel_ship_project(player_id)
		"scrap_ship":
			return _scrap_ship(player_id, int(data.get("ship_id", -1)))
		"launch_ship":
			return _launch_ship(player_id, int(data.get("ship_id", -1)), data.get("tile", null), str(data.get("task", ShipUnit.TASK_TRADE)))
		"found_settlement":
			return _found_settlement(player_id, int(data.get("ship_id", -1)), data.get("center", null))
		"upgrade_longhouse":
			return _upgrade_longhouse(player_id)
		"build_workplace":
			return _build_workplace(player_id, str(data.get("slot_id", "")))
		"market_voyage":
			return _market_voyage(player_id, data)
		"resolve_event":
			return _resolve_event(player_id, data)
		"advance_turn":
			if GameState.get_player(player_id) == null:
				return _no(INVALID_OWNER)
			GameState.advance_turn()
			return _yes()
		_:
			return _no(UNKNOWN_ID)


## Why a resource dictionary cannot be spent. `ok` when every amount is present.
static func check_spend(resources: Dictionary, cost: Dictionary) -> String:
	if cost is not Dictionary:
		return UNKNOWN_ID
	var short := false
	for rid in cost:
		var amount := int(cost[rid])
		if amount < 0:
			return NEGATIVE_AMOUNT
		if amount == 0:
			continue
		if not resources.has(rid):
			return UNKNOWN_ID
		if int(resources[rid]) < amount:
			short = true
	return INSUFFICIENT_RESOURCES if short else OK


static func _slot_toggle(player_id: String, slot_id: String, active: bool) -> Dictionary:
	var gate := _known_slot(player_id, slot_id)
	if gate != OK:
		return _no(gate)
	var player := GameState.get_player(player_id)
	if not player.settlement_founded:
		return _no(UNAVAILABLE)
	if active == player.is_slot_active(slot_id):
		return _no(DUPLICATE)
	if active and not _farm_is_open(player, slot_id):
		return _no(UNAVAILABLE)
	if active and player.active_langhus_slots.size() >= player.langhus_population:
		return _no(UNAVAILABLE)
	if not GameState.economy.set_slot_active(player_id, slot_id, active):
		return _no(UNAVAILABLE)
	return _yes()


static func _slot_click(player_id: String, slot_id: String) -> Dictionary:
	var gate := _known_slot(player_id, slot_id)
	if gate != OK:
		return _no(gate)
	var player := GameState.get_player(player_id)
	if not player.settlement_founded:
		return _no(UNAVAILABLE)
	if not player.is_slot_active(slot_id) and not _farm_is_open(player, slot_id):
		return _no(UNAVAILABLE)
	if not GameState.economy.click_slot(player_id, slot_id):
		return _no(UNAVAILABLE)
	return _yes()


static func _spend(player_id: String, cost: Variant) -> Dictionary:
	var player := GameState.get_player(player_id)
	if player == null:
		return _no(INVALID_OWNER)
	if cost is not Dictionary:
		return _no(UNKNOWN_ID)
	var reason := check_spend(player.resources, cost)
	if reason != OK:
		return _no(reason)
	for rid in cost:
		var amount := int(cost[rid])
		if amount > 0:
			GameState.remove_player_resource(player_id, rid, amount)
	return _yes()


static func _found_settlement(player_id: String, ship_id: int, center_value: Variant) -> Dictionary:
	var player := GameState.get_player(player_id)
	if player == null:
		return _no(INVALID_OWNER)
	if player.settlement_founded:
		return _no(DUPLICATE)
	var center := _center_of(center_value)
	if center.x < 0 and not (center_value is Vector2i):
		return _no(UNKNOWN_ID)
	var unit := GameState.get_ship(ship_id)
	if unit == null:
		return _no(UNKNOWN_ID)
	if GameState.get_player_id_at_index(unit.home_player_index) != player_id:
		return _no(INVALID_OWNER)
	if unit.docked:
		return _no(UNAVAILABLE)
	if unit.crew_ids.is_empty():
		return _no(INSUFFICIENT_CREW)
	var grid := GameState.world_grid as WorldGrid
	if grid == null:
		return _no(UNAVAILABLE)
	if not SettlementSite.fully_known(player.exploration, center):
		return _no(SettlementSite.UNKNOWN)
	var others: Array[Vector2i] = []
	for tile in grid.settlement_tiles:
		others.append(tile)
	var reason := str(SettlementSite.assess(grid, center, others).reason)
	if reason != SettlementSite.OK:
		if reason in SettlementSite.PERMANENT:
			player.note_site_rejection(center, reason)
		return _no(reason)
	if not SettlementSite.ship_is_present(grid, unit, center):
		return _no(SettlementSite.SHIP_ABSENT)
	if int(unit.cargo.get(ResourceConstants.Id.LUMBER, 0)) < FoundingService.HOUSE_LUMBER:
		return _no(INSUFFICIENT_RESOURCES)
	if not GameState.commit_founding(_index_of(player_id), unit, center):
		return _no(UNAVAILABLE)
	return _yes()


static func _upgrade_longhouse(player_id: String) -> Dictionary:
	var player := GameState.get_player(player_id)
	if player == null:
		return _no(INVALID_OWNER)
	if not player.settlement_founded:
		return _no(UNAVAILABLE)
	if player.get_resource(ResourceConstants.Id.LUMBER) < Longhouse.lumber_cost():
		return _no(INSUFFICIENT_RESOURCES)
	if not Longhouse.upgrade(player):
		return _no(UNAVAILABLE)
	ObserverLog.log_player(player_id, "  [Langhus] '%s' utvider til nivå %d" % [player.display_name, player.longhouse_level])
	GameState.settlement_facilities_changed.emit()
	return _yes()


static func _build_workplace(player_id: String, slot_id: String) -> Dictionary:
	var player := GameState.get_player(player_id)
	if player == null:
		return _no(INVALID_OWNER)
	if not player.settlement_founded:
		return _no(UNAVAILABLE)
	if not Workplace.is_known(slot_id):
		return _no(UNKNOWN_ID)
	if slot_id in ResourceConstants.FARMER_SLOTS and slot_id not in SettlementEconomy.farmer_slots(player.langhus_population):
		return _no(UNAVAILABLE)
	var reason := Workplace.try_build(player, slot_id)
	if reason != OK:
		return _no(reason)
	ObserverLog.log_player(player_id, "  [Arbeidsplass] '%s' bygde %s" % [player.display_name, slot_id])
	GameState.settlement_facilities_changed.emit()
	return _yes()


static func _center_of(value: Variant) -> Vector2i:
	if value is Vector2i:
		return value
	if value is Array and value.size() >= 2:
		return Vector2i(int(value[0]), int(value[1]))
	return Vector2i(-1, -1)


static func _build_ship(player_id: String, rom: int, with_sail: bool, overrides: Variant) -> Dictionary:
	var player := GameState.get_player(player_id)
	if player == null:
		return _no(INVALID_OWNER)
	if not player.settlement_founded:
		return _no(UNAVAILABLE)
	if not Workplace.is_built(player, PlayerConstants.LanghusSlot.SHIPBUILDER):
		return _no(UNAVAILABLE)
	if not player.ship_project.is_empty():
		return _no(UNAVAILABLE)
	if rom < BuildingConstants.MIN_SHIP_ROM or rom > MAX_SHIP_ROM:
		return _no(UNKNOWN_ID)
	var honor := int(player.resources.get(ResourceConstants.Id.HONOR, 0))
	if honor < BuildingConstants.ship_honor_threshold(rom):
		return _no(INSUFFICIENT_HONOR)
	var cost := BuildingConstants.get_ship_cost(rom, with_sail)
	var afford := check_spend(player.resources, cost)
	if afford != OK:
		return _no(afford)
	var home_idx := _index_of(player_id)
	if home_idx < 0:
		return _no(INVALID_OWNER)
	if not GameState.can_crew_ship(home_idx, rom):
		return _no(INSUFFICIENT_CREW)
	if not _has_berth(home_idx):
		return _no(UNAVAILABLE)
	var look: Dictionary = overrides if overrides is Dictionary else {}
	var reserved := {}
	for rid in cost:
		var amount := int(cost[rid])
		if amount <= 0:
			continue
		if not GameState.remove_player_resource(player_id, str(rid), amount):
			_refund(player_id, reserved)
			return _no(INSUFFICIENT_RESOURCES)
		reserved[str(rid)] = amount
	player.ship_project = ShipProject.begin(rom, with_sail, reserved, look)
	return _yes()


## Launch a hull whose month count has reached 0. Materials stay reserved when the launch cannot happen yet.
static func complete_ship_project(player_id: String) -> bool:
	var player := GameState.get_player(player_id)
	if player == null or not ShipProject.is_ready(player.ship_project):
		return false
	var rom := int(player.ship_project.get("rom", 0))
	var with_sail := bool(player.ship_project.get("with_sail", true))
	if not player.settlement_founded or not Workplace.is_built(player, PlayerConstants.LanghusSlot.SHIPBUILDER):
		return false
	var honor := int(player.resources.get(ResourceConstants.Id.HONOR, 0))
	if honor < BuildingConstants.ship_honor_threshold(rom):
		return false
	var home_idx := _index_of(player_id)
	if home_idx < 0 or not GameState.can_crew_ship(home_idx, rom) or not _has_berth(home_idx):
		return false
	var look: Dictionary = player.ship_project.get("overrides", {})
	var before := player.resources.duplicate()
	var unit := GameState.spawn_ship(home_idx, rom, look)
	if unit == null:
		player.resources = before.duplicate()
		return false
	unit.record_hull_investment(BuildingConstants.get_ship_cost(rom, false))
	if BuildingConstants.ship_wants_rig(rom, with_sail):
		unit.mount_full_rig()
	else:
		unit.has_rig = false
		unit.mounted_sails = 0
	player.ship_project = {}
	ObserverLog.log_player(player_id, "  [Bygg] '%s' sjøsatte %s (rom %d)" % [
		player.display_name, unit.name, rom])
	return true


static func _cancel_ship_project(player_id: String) -> Dictionary:
	var player := GameState.get_player(player_id)
	if player == null:
		return _no(INVALID_OWNER)
	if player.ship_project.is_empty():
		return _no(UNAVAILABLE)
	var reserved: Dictionary = player.ship_project.get("reserved", {})
	player.ship_project = {}
	_refund(player_id, reserved)
	return _yes()


static func _refund(player_id: String, reserved: Dictionary) -> void:
	for rid in reserved:
		var amount := int(reserved[rid])
		if amount > 0:
			GameState.add_player_resource(player_id, str(rid), amount)


## Break up a docked own ship at home: unload cargo, free crew, refund scrap materials, remove (#118).
static func _scrap_ship(player_id: String, ship_id: int) -> Dictionary:
	var player := GameState.get_player(player_id)
	if player == null:
		return _no(INVALID_OWNER)
	if not player.settlement_founded:
		return _no(UNAVAILABLE)
	var unit := GameState.get_ship(ship_id)
	if unit == null or GameState.get_ship(unit.id) != unit:
		return _no(UNKNOWN_ID)
	if GameState.get_player_id_at_index(unit.home_player_index) != player_id:
		return _no(INVALID_OWNER)
	if unit.is_outside or not unit.docked:
		return _no(UNAVAILABLE)
	if unit.has_pending_event():
		return _no(UNAVAILABLE)
	var before := player.resources.duplicate()
	var cargo_before := unit.cargo.duplicate()
	var crew_before: Array[String] = unit.crew_ids.duplicate()
	var refund := unit.scrap_refund()
	# Unload hold into the settlement (same as docking home).
	for rid in unit.cargo.keys():
		var qty := int(unit.cargo[rid])
		if qty > 0 and ResourceValues.is_cargo(str(rid)):
			GameState.add_player_resource(player_id, rid, qty)
	unit.cargo.clear()
	FamilyCrew.release(unit)
	for rid in refund:
		var amount := int(refund[rid])
		if amount > 0:
			GameState.add_player_resource(player_id, rid, amount)
	# Confirm the unit is still the fleet's ship before removing (no double scrap).
	if GameState.get_ship(unit.id) != unit:
		player.resources = before.duplicate()
		unit.cargo = cargo_before
		unit.crew_ids = crew_before
		return _no(DUPLICATE)
	player.ships.erase(unit.id)
	GameState.fleet.remove(unit)
	return _yes()


static func _market_voyage(player_id: String, data: Dictionary) -> Dictionary:
	var reason := MarketVoyage.depart(player_id, int(data.get("ship_id", -1)), str(data.get("export_resource", "")), int(data.get("export_amount", 0)), str(data.get("import_resource", "")), int(data.get("import_max_amount", 0)))
	return _yes() if reason == OK else _no(reason)


static func _launch_ship(player_id: String, ship_id: int, tile: Variant, task: String) -> Dictionary:
	if GameState.get_player(player_id) == null:
		return _no(INVALID_OWNER)
	var unit := GameState.get_ship(ship_id)
	if unit == null:
		return _no(UNKNOWN_ID)
	if GameState.get_player_id_at_index(unit.home_player_index) != player_id:
		return _no(INVALID_OWNER)
	if not unit.docked:
		return _no(DUPLICATE)
	if tile is not Vector2i:
		return _no(UNKNOWN_ID)
	if not VoyageRules.can_set_out(GameState.season):
		return _no(UNAVAILABLE)
	if not GameState.can_crew_ship(unit.home_player_index, unit.rom):
		return _no(INSUFFICIENT_CREW)
	if not GameState.launch_ship(unit, tile, task):
		return _no(UNAVAILABLE)
	return _yes()


static func _resolve_event(player_id: String, data: Dictionary) -> Dictionary:
	if GameState.get_player(player_id) == null:
		return _no(INVALID_OWNER)
	var unit: ShipUnit = data.get("unit")
	if unit == null and data.has("ship_id"):
		unit = GameState.get_ship(int(data.get("ship_id", -1)))
	if unit == null or GameState.get_ship(unit.id) != unit:
		return _no(UNKNOWN_ID)
	var choice := str(data.get("choice", ""))
	if choice != "yes" and choice != "no":
		return _no(UNKNOWN_ID)
	if unit.event_resolved:
		return _no(DUPLICATE)
	if not unit.has_pending_event():
		return _no(UNKNOWN_ID)
	if str(unit.event.get("target_player_id", "")) != player_id:
		return _no(INVALID_OWNER)
	if not GameState.trade.resolve_event(player_id, unit, choice, GameState.world_grid):
		return _no(UNAVAILABLE)
	return _yes()


static func _known_slot(player_id: String, slot_id: String) -> String:
	if GameState.get_player(player_id) == null:
		return INVALID_OWNER
	if slot_id.is_empty() or slot_id not in ResourceConstants.SLOT_TO_RESOURCE_ID:
		return UNKNOWN_ID
	return OK


static func _farm_is_open(player: Player, slot_id: String) -> bool:
	if slot_id not in ResourceConstants.FARMER_SLOTS:
		return true
	return slot_id in SettlementEconomy.farmer_slots(player.langhus_population)


static func _has_berth(home_idx: int) -> bool:
	var grid = GameState.world_grid
	if grid == null or not grid.has_method("get_water_tiles_near_settlement"):
		return false
	var tiles: Array = grid.get_water_tiles_near_settlement(home_idx, 1.0, 4.0, GameState.get_occupied_tile_positions())
	return not tiles.is_empty()


static func _index_of(player_id: String) -> int:
	for i in GameSession.players.size():
		var pl: Player = GameSession.players[i]
		if pl and pl.id == player_id:
			return i
	return -1


static func _discard_ship(unit: ShipUnit) -> void:
	var owner := GameState.get_player(GameState.get_player_id_at_index(unit.home_player_index))
	if owner:
		owner.ships.erase(unit.id)
	unit.cargo.clear()
	GameState.fleet.remove(unit)


static func _yes() -> Dictionary:
	return {"ok": true, "reason": OK}


static func _no(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason}
