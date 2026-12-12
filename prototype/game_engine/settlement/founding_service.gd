class_name FoundingService
extends RefCounted
## First farm: the seeking ship, the coastal site, and drawing that ship up as the farm's boat.
## Signals are emitted on GameState. The fleet service owns the ship.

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


## Gift færing on an edge tile. Start crops ride in the hold, up to capacity; the rest waits on the player.
## Other start goods stay put and are not produced or eaten until the farm exists. No second boat.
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
	var crops: int = int(owner.resources.get(ResourceConstants.Id.CROPS, 0))
	var aboard: int = mini(crops, unit.cargo_capacity)
	if aboard > 0:
		owner.remove_resource(ResourceConstants.Id.CROPS, aboard)
		unit.cargo[ResourceConstants.Id.CROPS] = aboard
	GameState.ship_spawned.emit(unit)
	ObserverLog.log_player(owner.id, "  -> Startskip '%s' ved kanten (%d,%d) med %d avling om bord, høvding '%s'" % [
		unit.name, tile.x, tile.y, aboard, owner.display_name])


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
	grid.place_founded_settlement(player_index, center)
	owner.settlement_founded = true
	owner.founded_tick = _clock.tick_count
	owner.set_slot_active(PlayerConstants.LanghusSlot.FARMER, true)
	GameState.settlement_founded.emit(player_index)
	unit.voyage_honor_paid = true
	GameState.fleet_service.dock_ship(unit)
	ObserverLog.log_player(owner.id, "  [Grunnleggelse] '%s' grunnla gård ved (%d,%d)" % [owner.display_name, center.x, center.y])
	return true
