class_name FoundingService
extends RefCounted
## First farm: the seeking ship, the coastal site, and drawing that ship up as the farm's boat.
## Signals are emitted on GameState. The fleet service owns the ship.
## The start hold and the lumber spent on the first house live here (#183).

## Crops in the færing at sea. Unloaded to the farm once, when the house is paid for.
const START_CROPS := 5
## Lumber in the færing, and the whole cost of the first house. It is not stored on land.
const HOUSE_LUMBER := 5

var _players: PlayerRegistry
var _clock: TurnClock


func _init(players: PlayerRegistry, clock: TurnClock) -> void:
	_players = players
	_clock = clock


func _player_at(player_index: int) -> Player:
	return _players.get_player(_players.id_at_index(player_index))


## Players whose slot is still empty are seeking. A placed tile (heightmap tool, old save) is already founded.
func mark_settlement_progress() -> void:
	var grid := GameState.world_grid as WorldGrid
	if grid == null:
		return
	for i in GameSession.players.size():
		var owner := _player_at(i)
		if owner == null:
			continue
		var tile := grid.get_settlement_tile(i)
		var placed := tile.x >= 0 and tile.y >= 0
		owner.settlement_founded = placed
		owner.founded_tick = 0 if placed else -1
		if placed:
			owner.longhouse_level = maxi(owner.longhouse_level, 1)
		else:
			owner.longhouse_level = 0


## Gift færing on an edge tile. The hold is exactly the start crops and the house lumber.
## Land storage stays empty. Nothing is produced or eaten until the farm exists. No second boat.
func spawn_seeking_ship(home_idx: int, tile: Vector2i) -> void:
	var owner := _player_at(home_idx)
	if owner == null or GameState.world_grid == null or tile.x < 0:
		ObserverLog.log_player(owner.id if owner else "", "  -> Ingen startskip (ingen kantflise for spiller %d)" % home_idx)
		return
	var grid := GameState.world_grid as WorldGrid
	var dx := float(grid.grid_size) * 0.5 - float(tile.x)
	var dy := float(grid.grid_size) * 0.5 - float(tile.y)
	var unit := GameState.fleet_service.register_ship(ShipNameGenerator.get_unique_name(), FamilyCrew.STARTER_BOAT_ROM, tile,
		atan2(-dy, dx), home_idx, -1, GameState.fleet_service.make_ship_look(home_idx, {}), false)
	if unit == null:
		return
	unit.is_gift = true
	unit.hull_invested.clear()
	unit.task = ShipUnit.TASK_SEEK
	unit.docked = false
	_load_start_hold(unit)
	GameState.ship_spawned.emit(unit)
	ObserverLog.log_player(owner.id, "  -> Startskip '%s' ved kanten (%d,%d) med %d avling og %d tømmer, høvding '%s'" % [
		unit.name, tile.x, tile.y, START_CROPS, HOUSE_LUMBER, owner.display_name])


## The shared founding. Caller has already checked the site. Still re-checks, and changes nothing if it fails.
## The start ship is drawn up as the farm's first boat. Provisions unload once. No extra færing, no extra honor.
func commit_founding(player_index: int, unit: ShipUnit, center: Vector2i) -> bool:
	var grid := GameState.world_grid as WorldGrid
	var owner := _player_at(player_index)
	if grid == null or owner == null or unit == null or owner.settlement_founded:
		return false
	var others: Array[Vector2i] = []
	for tile in grid.settlement_tiles:
		others.append(tile)
	if str(SettlementSite.assess(grid, center, others).reason) != SettlementSite.OK:
		return false
	if not SettlementSite.ship_is_present(grid, unit, center):
		return false
	if int(unit.cargo.get(ResourceConstants.Id.LUMBER, 0)) < HOUSE_LUMBER:
		return false
	_spend_house_lumber(unit)
	grid.place_founded_settlement(player_index, center)
	owner.settlement_founded = true
	owner.founded_tick = _clock.tick_count
	owner.longhouse_level = 1
	owner.set_slot_active(PlayerConstants.LanghusSlot.FARMER, true)
	GameState.settlement_founded.emit(player_index)
	unit.voyage_honor_paid = true
	GameState.fleet_service.dock_ship(unit)
	ObserverLog.log_player(owner.id, "  [Grunnleggelse] '%s' grunnla gård ved (%d,%d)" % [owner.display_name, center.x, center.y])
	return true


## Old seeking saves predate the start hold. A hold that already has the house lumber is left alone,
## so a save written by this contract reloads exactly.
func migrate_old_seeking_holds() -> void:
	for i in GameSession.players.size():
		var owner := _player_at(i)
		if owner == null or owner.settlement_founded:
			continue
		var ship := _seeking_ship(i)
		if ship == null:
			continue
		if int(ship.cargo.get(ResourceConstants.Id.LUMBER, 0)) >= HOUSE_LUMBER:
			continue
		for rid in owner.resources.keys():
			if rid != ResourceConstants.Id.HONOR:
				owner.resources[rid] = 0
		_load_start_hold(ship)


func _load_start_hold(unit: ShipUnit) -> void:
	unit.cargo.clear()
	unit.cargo[ResourceConstants.Id.CROPS] = START_CROPS
	unit.cargo[ResourceConstants.Id.LUMBER] = HOUSE_LUMBER


func _spend_house_lumber(unit: ShipUnit) -> void:
	var left := int(unit.cargo.get(ResourceConstants.Id.LUMBER, 0)) - HOUSE_LUMBER
	if left > 0:
		unit.cargo[ResourceConstants.Id.LUMBER] = left
	else:
		unit.cargo.erase(ResourceConstants.Id.LUMBER)


func _seeking_ship(player_index: int) -> ShipUnit:
	for unit in GameState.ships:
		if unit.home_player_index == player_index and not unit.is_outside:
			return unit
	return null
