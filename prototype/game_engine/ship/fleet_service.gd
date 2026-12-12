class_name FleetService
extends RefCounted
## Spawning, docking, launch, wrecks and the saved fleet. ShipFleet stays the ship list;
## this service is the behavior. Signals are emitted on GameState.

var _players: PlayerRegistry
var _fleet: ShipFleet
var _trade: TradeService
var _clock: TurnClock


func _init(players: PlayerRegistry, fleet: ShipFleet, trade: TradeService, clock: TurnClock) -> void:
	_players = players
	_fleet = fleet
	_trade = trade
	_clock = clock


func _player_at(player_index: int) -> Player:
	return _players.get_player(_players.id_at_index(player_index))


## Build a ship for the player at home_idx on a free water tile by its longhouse. color_overrides come
## from the naust (colors, "ship_name"). Returns null when it cannot be crewed or there is no water.
func spawn_ship(home_idx: int, rom: int, color_overrides: Dictionary = {}) -> ShipUnit:
	if GameState.world_grid == null or not can_crew_ship(home_idx, rom):
		return null
	var water_tiles: Array = GameState.world_grid.get_water_tiles_near_settlement(home_idx, 1.0, 4.0, _fleet.occupied_tiles())
	if water_tiles.is_empty():
		ObserverLog.log_player(_players.id_at_index(home_idx), "  -> Ingen skip (ingen ledig vannflise ved boplass %d)" % home_idx)
		return null
	var tile_pos: Vector2i = water_tiles[randi() % water_tiles.size()]
	var custom_name: String = str(color_overrides.get("ship_name", "")).strip_edges()
	var ship_name: String
	if not custom_name.is_empty():
		ship_name = custom_name
		ShipNameGenerator.use_name(custom_name)
	else:
		ship_name = ShipNameGenerator.get_unique_name()
	var target: Dictionary = _trade.pick_ai_ship_trade_target(home_idx)
	var target_idx: int = int(target.get("target_idx", home_idx))
	var look := make_ship_look(home_idx, color_overrides)
	var unit := register_ship(ship_name, rom, tile_pos, 0.0, home_idx, target_idx, look)
	if unit == null:
		return null
	var cargo_rid: String = target.get("cargo_rid", "")
	var cargo_str: String = ""
	if not cargo_rid.is_empty():
		var rt = Resources.get_by_id(cargo_rid)
		cargo_str = " med %s" % [rt.name if rt else cargo_rid]
	ObserverLog.log_player(_players.id_at_index(home_idx), "  -> Skip '%s' (seil, %s) spawnet ved (%d,%d) · høvding '%s' → mål '%s'%s" % [ship_name,
		ShipLook.wood_type_name(look.wood_type).to_lower(), tile_pos.x, tile_pos.y, _players.name_at_index(home_idx),
		_players.name_at_index(target_idx), cargo_str])
	GameState.ship_spawned.emit(unit)
	return unit


## Outside (homeless) ship at a free map-edge tile, heading for the player at target_idx.
func spawn_outside_ship(target_idx: int, rom: int) -> ShipUnit:
	if GameState.world_grid == null:
		return null
	var target := _player_at(target_idx)
	if target == null or not target.settlement_founded:
		return null
	var spawn_tile: Vector2i = GameState.world_grid.get_random_edge_deep_sea_tile(_fleet.occupied_tiles())
	if spawn_tile.x < 0:
		ObserverLog.log_player(_players.id_at_index(target_idx), "  [Fremmed] Ingen ledig kant-flise — fremmed skip avlyst")
		return null
	var unit := register_outside_ship(ShipNameGenerator.get_unique_name(), rom, spawn_tile, 0.0, target_idx,
		make_ship_look(-1, {}))
	ObserverLog.log_player(_players.id_at_index(target_idx), "  -> Fremmed skip '%s' spawnet ved kanten (%d,%d) → mål '%s'" % [unit.name, spawn_tile.x,
		spawn_tile.y, _players.name_at_index(target_idx)])
	GameState.ship_spawned.emit(unit)
	return unit


## One gifted færing per player. A farm that already exists gets it beside the longhouse.
## A player still seeking gets it on the map edge, with the start crops and house lumber in the hold.
func spawn_starter_boats() -> void:
	var grid := GameState.world_grid as WorldGrid
	var starts: Array[Vector2i] = []
	if grid:
		starts = SettlementSite.edge_starts(grid, GameSession.players.size(), grid.world_seed)
	for i in GameSession.players.size():
		var owner := _player_at(i)
		if owner and owner.settlement_founded:
			var gift := spawn_ship(i, FamilyCrew.STARTER_BOAT_ROM)
			if gift:
				gift.is_gift = true
				gift.hull_invested.clear()
		else:
			var tile := starts[i] if i < starts.size() else Vector2i(-1, -1)
			GameState.founding.spawn_seeking_ship(i, tile)


## home_player_index: index into GameSession.players for the AI settlement this ship belongs to (-1 = unknown).
## heading_y: initial heading (Node3D.rotation.y convention). Cargo max: 10 × rom per ship.
func register_ship(ship_name: String, rom: int, tile_pos: Vector2i, heading_y: float, home_player_index: int = -1,
		target_player_index: int = -1, look: ShipLook = null, load_cargo: bool = true) -> ShipUnit:
	var unit := _fleet.create(ship_name, rom, tile_pos, heading_y, target_player_index)
	unit.built_tick = _clock.tick_count
	unit.launched_tick = _clock.tick_count
	unit.home_player_index = home_player_index
	var owner := _player_at(home_player_index)
	if owner and not FamilyCrew.assign(unit, owner, _fleet.ships, _clock.tick_count):
		return null
	if look:
		unit.look = look
	if load_cargo:
		_trade.load_ship_cargo(unit)
	_fleet.add(unit)
	if owner:
		owner.ships.append(unit.id)
		GameState.exploration.observe_ship_route(unit, tile_pos, tile_pos)
	return unit


## Outside (homeless) ship that spawned at the map edge.
func register_outside_ship(ship_name: String, rom: int, tile_pos: Vector2i, heading_y: float, target_player_index: int,
		look: ShipLook = null) -> ShipUnit:
	var unit := _fleet.create(ship_name, rom, tile_pos, heading_y, target_player_index)
	unit.built_tick = _clock.tick_count
	unit.is_outside = true
	unit.trade_silver = TradeEvent.OUTSIDE_SILVER
	if look:
		unit.look = look
	_trade.load_outside_ship_cargo(unit)
	return _fleet.add(unit)


func get_ship(ship_id: int) -> ShipUnit:
	return _fleet.get_ship(ship_id)


## Ship came home or reached the map edge. A player's ship unloads its cargo and is drawn up on land
## (it stays in the fleet); an outside visitor leaves the map.
func dock_ship(unit: ShipUnit) -> void:
	if unit.is_outside or unit.home_player_index < 0:
		_fleet.remove(unit)
		return
	_trade.unload_cargo(unit)
	FamilyCrew.release(unit)
	if unit.task == ShipUnit.TASK_MARKET:
		unit.task = ShipUnit.TASK_TRADE
		unit.market_phase = ""
	unit.docked = true
	unit.returning = false
	unit.event = {}
	unit.event_resolved = false
	unit.stuck_turns = 0
	unit.explore_target = Vector2i(-1, -1)
	unit.last_route.clear()
	unit.port_turns = FishingRules.REST_TURNS if unit.task == ShipUnit.TASK_FISH else ShipUnit.HOME_REST_TURNS
	GameState.ship_docked.emit(unit)


## Put a docked ship back to sea at water tile `tile_pos` on a new voyage: trade (with cargo and a
## known target) or fishing (empty hold, ShipUnit.TASK_FISH).
func launch_ship(unit: ShipUnit, tile_pos: Vector2i, task: String = ShipUnit.TASK_TRADE) -> bool:
	var owner := _player_at(unit.home_player_index)
	if not unit.docked or owner == null or not VoyageRules.can_set_out(_clock.season):
		return false
	if not FamilyCrew.assign(unit, owner, _fleet.ships, _clock.tick_count):
		return false
	unit.launched_tick = _clock.tick_count
	var trade_target: Dictionary = _trade.pick_ai_ship_trade_target(unit.home_player_index)
	unit.docked = false
	unit.port_turns = 0
	unit.tile_pos = tile_pos
	unit.last_route.clear()
	unit.task = task
	unit.fished_turns = 0
	unit.voyage_traded = false
	unit.voyage_discovered = false
	unit.voyage_honor_paid = false
	if task == ShipUnit.TASK_FISH:
		unit.target_player_index = -1
	else:
		unit.target_player_index = int(trade_target.get("target_idx", unit.home_player_index))
		_trade.load_ship_cargo(unit)
	GameState.exploration.observe_ship_route(unit, tile_pos, tile_pos)
	return true


func clear_ships() -> void:
	_fleet.clear()
	for pid in _players.ids():
		_players.get_player(pid).ships.clear()


## The ships owned by the player at GameSession.players index.
func get_player_ships(player_index: int) -> Array[ShipUnit]:
	var out: Array[ShipUnit] = []
	var owner := _player_at(player_index)
	if owner:
		for ship_id in owner.ships:
			var unit := _fleet.get_ship(ship_id)
			if unit:
				out.append(unit)
	return out


## Fleet for the save game: every ship (players' and outside visitors) with its appearance.
func serialize_fleet() -> Dictionary:
	var out: Array = []
	for unit in _fleet.ships:
		out.append(unit.to_dict())
	return {"next_id": _fleet.next_id(), "ships": out, "market": Market.to_dict()}


## Replace the fleet with saved ships and give each player back its own. Call after players are set up.
func restore_fleet(data: Dictionary) -> void:
	clear_ships()
	var units: Array[ShipUnit] = []
	for d in data.get("ships", []):
		if d is Dictionary:
			var unit := ShipUnit.from_dict(d)
			if unit.built_tick < 0:
				unit.built_tick = _clock.tick_count # legacy save: age unknown, start at zero
			units.append(unit)
	_fleet.restore(units, int(data.get("next_id", 1)))
	var saved_market: Dictionary = data.get("market", {})
	Market.restore(saved_market)
	for unit in units:
		var owner := _player_at(unit.home_player_index)
		if owner and not unit.is_outside:
			owner.ships.append(unit.id)
			if not unit.docked and unit.crew_ids.is_empty():
				unit.crew_ids = FamilyCrew.select(owner, _fleet.ships, _clock.tick_count, FamilyCrew.required_count(unit.rom))


## Check once per turn before movement, never during rendering.
func process_shipwrecks() -> void:
	if GameState.world_grid == null:
		return
	var seed_value: int = int(GameState.world_grid.world_seed)
	for unit in _fleet.ships.duplicate():
		if ShipwreckRisk.should_wreck(unit, seed_value, _clock.tick_count):
			wreck_ship(unit)


## Explicit domain operation also used by forced test scenarios. Idempotent.
func wreck_ship(unit: ShipUnit) -> bool:
	if unit == null or _fleet.get_ship(unit.id) != unit or not ShipwreckRisk.is_exposed(unit):
		return false
	var snapshot := ShipwreckRisk.snapshot(unit, _clock.tick_count)
	var owner := _player_at(unit.home_player_index)
	if owner:
		owner.ships.erase(unit.id)
		var seed_value: int = int(GameState.world_grid.world_seed) if GameState.world_grid != null else 0
		snapshot["crew_outcome"] = ShipwreckCrewOutcomes.resolve(unit, owner, _clock.tick_count, seed_value)
		var outcome: Dictionary = snapshot.crew_outcome
		ObserverLog.log_player(owner.id, "  [Forlis] %d omkom, %d overlevde" % [outcome.died.size(), outcome.survived.size()])
	var pid := owner.id if owner else "outside"
	if GameState.game_log:
		GameState.game_log.log_move(pid, "shipwreck", snapshot)
	var wreck_line := "  [Forlis] '%s' · %.1f år · last tapt: %s" % [unit.name, unit.age_years(_clock.tick_count), str(unit.cargo)]
	if owner:
		ObserverLog.log_player(owner.id, wreck_line)
	else:
		ObserverLog.log(wreck_line)
	# Removal is authoritative before notification; ship_removed carries the same unit.
	unit.cargo.clear()
	unit.event.clear()
	unit.event_resolved = true
	# Flag on the transient domain object, not on the save game.
	unit.set_meta("shipwreck_snapshot", snapshot)
	_fleet.remove(unit)
	GameState.shipwrecked.emit(unit, snapshot)
	return true


## Shared preflight for AI and current renderer-owned spawn flow.
func can_crew_ship(player_index: int, rom: int) -> bool:
	var owner := _player_at(player_index)
	var required := FamilyCrew.required_count(rom)
	return FamilyCrew.select(owner, _fleet.ships, _clock.tick_count, required).size() == required


func process_rescued_crew() -> void:
	for pid in _players.ids():
		var owner := _players.get_player(pid)
		for person_id in ShipwreckCrewOutcomes.process_returns(owner, _clock.tick_count):
			ObserverLog.log_player(pid, "  [Forlis] %s kom hjem" % person_id)
			if GameState.game_log:
				GameState.game_log.log_move(pid, "shipwreck_survivor_return", {"person_id": person_id, "tick": _clock.tick_count})


## Look for a new ship: light new wood (ShipLook.create_new); colors from the naust overrides or else
## the owner's A/B paint identity (home_idx -1 = outside visitor, random colors).
func make_ship_look(home_idx: int, overrides: Dictionary) -> ShipLook:
	var look := ShipLook.create_new()
	# AI-only games: every ship gets its own bow/stern ornament; -1 = standard shape by ship size.
	look.stem_ornament_seed = -1 if GameSession.has_human_player() else randi() & 0x7fffffff
	var n: int = ShipLook.PAINT_COLOR_COUNT
	if overrides.has("top_strake") or overrides.has("stem_ornament") or overrides.has("flag"):
		look.top_strake_color = int(overrides.get("top_strake", -1))
		look.stem_ornament_color = int(overrides.get("stem_ornament", -1))
		look.flag_color = int(overrides.get("flag", overrides.get("stem_ornament", randi() % n)))
		look.sail_color_1 = int(overrides.get("sail_1", -1))
		look.sail_color_2 = int(overrides.get("sail_2", -1))
		if look.top_strake_color >= 0:
			look.top_strake_stripes = ShipLook.random_stripes(look.top_strake_color)
		return look
	var session_pl: Player = GameSession.players[home_idx] if home_idx >= 0 and home_idx < GameSession.players.size() else null
	if session_pl == null:
		var color: int = randi() % n
		look.top_strake_color = color
		look.stem_ornament_color = posmod(color + 1 + randi() % (n - 1), n)
		look.flag_color = look.stem_ornament_color
		look.top_strake_stripes = ShipLook.random_stripes(color)
		return look
	PlayerPaintIdentity.ensure(session_pl)
	var paint_a: int = session_pl.paint_color_a
	var paint_b: int = session_pl.paint_color_b
	look.top_strake_color = paint_a
	look.stem_ornament_color = paint_b
	look.flag_color = paint_b
	look.sail_color_1 = session_pl.sail_color_1 if session_pl.sail_color_1 >= 0 else paint_a
	look.sail_color_2 = session_pl.sail_color_2 if session_pl.sail_color_2 >= 0 else paint_b
	look.top_strake_stripes = ShipLook.random_stripes(paint_a)
	# Prefer B as the first stripe accent when stripes are present.
	if look.top_strake_stripes.size() >= 2:
		for band in look.top_strake_stripes:
			if int(band[0]) != paint_a:
				band[0] = paint_b
				break
	return look
