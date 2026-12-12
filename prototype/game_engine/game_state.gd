extends Node
## Autoload: game state facade.
## Owns the engine services and orchestrates a turn; the public API forwards to the services so callers
## need not know how state is split. New code may use the services directly (players, economy, fleet, trade, clock).

const GameLog = preload("res://game_engine/event_log/game_log.gd")

signal turn_advanced(tick_count: int, season: int)
signal resources_changed(resource_id: String, amount: int)
## A new ship (a player's or an outside visitor's) was registered on the water; rendering builds its node.
signal ship_spawned(unit: ShipUnit)
signal unit_moved(unit: ShipUnit, old_tile_pos: Vector2i, new_tile_pos: Vector2i)
## Emitted after a ship docked at home / left the map and was removed from ships.
signal ship_removed(unit: ShipUnit)
## Snapshot emitted once after ship_removed; rendering is optional.
signal shipwrecked(unit: ShipUnit, snapshot: Dictionary)
## A player's ship came home and now lies on land by its longhouse.
signal ship_docked(unit: ShipUnit)
## The player at this index founded their first farm. Rendering builds the farm; the index does not move.
signal settlement_founded(player_index: int)
signal langhus_slots_changed
## Emitted when crops were insufficient; event dict has type "GameOverNoFood", title, body. Show event modal.
signal event_no_food(event_dict: Dictionary)
## Emitted when langhus_population reaches 0 (e.g. all died of hunger). reason: e.g. "Alle er døde av sult"
signal game_over(reason: String)

const HUMAN_ID := PlayerRegistry.HUMAN_ID
const TICKS_PER_YEAR := TurnClock.TICKS_PER_YEAR

var clock := TurnClock.new()
var players := PlayerRegistry.new()
var economy := SettlementEconomy.new(players)
var fleet := ShipFleet.new()
var trade := TradeService.new(players, fleet)
var game_log: GameLog = null

# World reference (set by WorldGrid)
var world_grid = null

var tick_count: int:
	get: return clock.tick_count
	set(value): clock.set_tick(value)
## Follows tick_count (TurnClock.season_at).
var season: int:
	get: return clock.season
var ships: Array[ShipUnit]:
	get: return fleet.ships

# Act for non-human players each turn (registered from outside the engine, e.g. game_ai)
var _turn_participants: Array[TurnParticipant] = []


func _ready() -> void:
	players.resources_changed.connect(resources_changed.emit)
	economy.slots_changed.connect(langhus_slots_changed.emit)
	economy.no_food.connect(event_no_food.emit)
	economy.all_starved.connect(game_over.emit)
	fleet.ship_removed.connect(ship_removed.emit)
	players.init_default()
	unit_moved.connect(_observe_ship_route)
	# Game log for all player actions (JSON, like chess notation)
	game_log = GameLog.new()
	game_log.open_session()


func register_turn_participant(participant: TurnParticipant) -> void:
	if participant not in _turn_participants:
		_turn_participants.append(participant)


func reset_for_new_game() -> void:
	players.rebuild_from_session()
	_mark_settlement_progress()
	fleet.clear()
	economy.setup_new_game_slots()
	_refresh_exploration_visibility()
	_advance_families(false)
	for tp in _turn_participants:
		tp.on_new_game()
	if game_log:
		game_log.open_session()


## Apply loaded save data into human player state. Called by SaveSystem.
func apply_loaded_state(gs: Dictionary) -> void:
	clock.set_tick(int(gs.get("tick_count", 0)))
	players.apply_loaded_human_state(gs)
	var family_states: Dictionary = gs.get("family_states", {})
	for pid in players.ids():
		var owner: Player = players.get_player(pid)
		if family_states.has(pid):
			var saved: Dictionary = family_states[pid]
			owner.langhus_population = int(saved.get("population", owner.langhus_population))
			owner.active_langhus_slots = saved.get("slots", {}).duplicate()
			owner.families_from_array(saved.get("families", []), int(saved.get("serial", 0)))
			owner.departed_people_from_array(saved.get("departed", []))
			if saved.has("founded"):
				owner.settlement_founded = bool(saved.founded)
				owner.founded_tick = int(saved.get("founded_tick", 0 if owner.settlement_founded else -1))
			owner.rejected_sites.clear()
			for row in saved.get("rejected_sites", []):
				if row is Array and row.size() >= 2:
					owner.rejected_sites.append(Vector2i(int(row[0]), int(row[1])))
			owner.founding_rejections = saved.get("founding_rejections", {}).duplicate()
		owner.migrate_legacy_slots()
		var saved_honor: Dictionary = gs.get("settlement_honor", {})
		owner.resources["honor"] = maxi(0, int(saved_honor.get(pid, 0)))
		for family in owner.get_families():
			family.ensure_people(owner.id, clock.tick_count)
			family.refresh_members(clock.tick_count)
	restore_fleet(gs.get("fleet", {}))
	_restore_exploration(gs.get("exploration", {}))


## Single entry point for all player actions. Both game_rendering and game_ai call this.
## Returns true only when PlayerCommand applied the action. A rejection changes nothing.
func perform_action(player_id: String, action: String, data: Dictionary = {}) -> bool:
	var result := PlayerCommand.apply(player_id, action, data)
	var ok := bool(result.get("ok", false))
	if ok and game_log:
		game_log.log_move(player_id, action, _action_log(action, data))
	return ok


func _action_log(action: String, data: Dictionary) -> Dictionary:
	match action:
		"langhus_slot_toggle":
			return {"slot_id": str(data.get("slot_id", "")), "active": bool(data.get("active", true))}
		"langhus_slot_click":
			return {"slot_id": str(data.get("slot_id", ""))}
		"resolve_event":
			var unit: ShipUnit = data.get("unit")
			var label := unit.name if unit != null else str(int(data.get("ship_id", 0)))
			return {"event_type": str(unit.event.get("type", "unknown")) if unit != null else "", "choice": str(data.get("choice", "")), "unit_id": label}
		"build_ship":
			return {"rom": int(data.get("rom", 0))}
		"launch_ship":
			return {"ship_id": int(data.get("ship_id", 0)), "task": str(data.get("task", ""))}
		"spend_resources":
			return {"cost": data.get("cost", {})}
		_:
			return {}


func advance_turn() -> void:
	clock.advance()
	_refresh_exploration_visibility()
	_process_rescued_crew()
	ObserverLog.log("─── Runde %d · %s, år %d ───" % [clock.tick_count, clock.get_season_display_name(), clock.get_year()])

	for tp in _turn_participants:
		tp.on_turn_start()

	_process_shipwrecks()
	var occupied := fleet.occupied_tiles()
	var ships_moved := 0
	for tp in _turn_participants:
		ships_moved += tp.move_units(occupied)
	if ships.size() > 0:
		ObserverLog.log("  Skip: %d/%d bevegde seg" % [ships_moved, ships.size()])
	else:
		ObserverLog.log("  Skip: ingen i spill")

	_refresh_exploration_visibility()
	trade.generate_arrival_events(world_grid)
	trade.log_ship_states()

	for tp in _turn_participants:
		tp.on_events_generated()

	economy.process_turn(clock.tick_count)
	_advance_families()
	economy.log_snapshot()

	turn_advanced.emit(clock.tick_count, clock.season)


# --- Time ---


func get_year() -> int:
	return clock.get_year()


func get_season_display_name() -> String:
	return clock.get_season_display_name()


func get_phase() -> int:
	return clock.get_phase()


# --- Players ---


func get_player(player_id: String) -> Player:
	return players.get_player(player_id)


func get_local_player() -> Player:
	return players.get_local_player()


func get_current_human_player_id() -> String:
	return players.get_human_id()


func get_turn_trigger_player_id() -> String:
	return players.get_turn_trigger_id()


func get_player_id_at_index(player_index: int) -> String:
	return players.id_at_index(player_index)


func get_player_display_name(player_id: String) -> String:
	return players.display_name(player_id)


func get_ai_player_name(home_player_index: int) -> String:
	return players.name_at_index(home_player_index)


func get_resource(resource_id: String) -> int:
	var p := players.get_local_player()
	return p.get_resource(resource_id) if p else 0


func get_player_resource(player_id: String, resource_id: String) -> int:
	return players.get_resource(player_id, resource_id)


func has_player_resources(player_id: String, cost: Dictionary) -> bool:
	return players.has_resources(player_id, cost)


func add_player_resource(player_id: String, resource_id: String, amount: int) -> void:
	players.add_resource(player_id, resource_id, amount)


func remove_player_resource(player_id: String, resource_id: String, amount: int) -> bool:
	return players.remove_resource(player_id, resource_id, amount)


# --- Langhus ---


func get_player_langhus_population(player_id: String) -> int:
	return economy.get_population(player_id)


func set_player_langhus_population(player_id: String, value: int) -> void:
	economy.set_population(player_id, value)


func set_player_langhus_slot_active(player_id: String, slot_id: String, active: bool) -> bool:
	return economy.set_slot_active(player_id, slot_id, active)


func is_langhus_slot_active(slot_id: String) -> bool:
	return economy.is_local_slot_active(slot_id)


func has_slot_inputs(player_id: String, slot_id: String) -> bool:
	return economy.has_slot_inputs(player_id, slot_id)


func get_langhus_slot_production_per_turn(slot_id: String) -> int:
	return economy.local_slot_production(slot_id)


func get_resource_production_per_turn(resource_id: String) -> int:
	return economy.local_resource_production(resource_id)


func get_langhus_idle_count() -> int:
	return economy.local_idle_count()


# --- Ships ---


## Build a ship for the player at home_idx on a free water tile by its longhouse. color_overrides come
## from the naust (colors, "ship_name"). Returns null when it cannot be crewed or there is no water.
func spawn_ship(home_idx: int, rom: int, color_overrides: Dictionary = {}) -> ShipUnit:
	if world_grid == null or not can_crew_ship(home_idx, rom):
		return null
	var water_tiles: Array = world_grid.get_water_tiles_near_settlement(home_idx, 1.0, 4.0, fleet.occupied_tiles())
	if water_tiles.is_empty():
		ObserverLog.log("  -> Ingen skip (ingen ledig vannflise ved boplass %d)" % home_idx)
		return null
	var tile_pos: Vector2i = water_tiles[randi() % water_tiles.size()]
	var custom_name: String = str(color_overrides.get("ship_name", "")).strip_edges()
	var ship_name: String
	if not custom_name.is_empty():
		ship_name = custom_name
		ShipNameGenerator.use_name(custom_name)
	else:
		ship_name = ShipNameGenerator.get_unique_name()
	var target: Dictionary = trade.pick_ai_ship_trade_target(home_idx)
	var target_idx: int = int(target.get("target_idx", home_idx))
	var look := _new_ship_look(home_idx, color_overrides)
	var unit := register_ship(ship_name, rom, tile_pos, 0.0, home_idx, target_idx, look)
	if unit == null:
		return null
	var cargo_rid: String = target.get("cargo_rid", "")
	var cargo_str: String = ""
	if not cargo_rid.is_empty():
		var rt = Resources.get_by_id(cargo_rid)
		cargo_str = " med %s" % [rt.name if rt else cargo_rid]
	ObserverLog.log("  -> Skip '%s' (seil, %s) spawnet ved (%d,%d) · høvding '%s' → mål '%s'%s" % [ship_name,
		ShipLook.wood_type_name(look.wood_type).to_lower(), tile_pos.x, tile_pos.y, get_ai_player_name(home_idx),
		get_ai_player_name(target_idx), cargo_str])
	ship_spawned.emit(unit)
	return unit


## Outside (homeless) ship at a free map-edge tile, heading for the player at target_idx.
func spawn_outside_ship(target_idx: int, rom: int) -> ShipUnit:
	if world_grid == null:
		return null
	var target := _player_at_index(target_idx)
	if target == null or not target.settlement_founded:
		return null
	var spawn_tile: Vector2i = world_grid.get_random_edge_deep_sea_tile(fleet.occupied_tiles())
	if spawn_tile.x < 0:
		ObserverLog.log("  [Fremmed] Ingen ledig kant-flise — fremmed skip avlyst")
		return null
	var unit := register_outside_ship(ShipNameGenerator.get_unique_name(), rom, spawn_tile, 0.0, target_idx,
		_new_ship_look(-1, {}))
	ObserverLog.log("  -> Fremmed skip '%s' spawnet ved kanten (%d,%d) → mål '%s'" % [unit.name, spawn_tile.x,
		spawn_tile.y, get_ai_player_name(target_idx)])
	ship_spawned.emit(unit)
	return unit


## One gifted færing per player. A farm that already exists gets it beside the longhouse.
## A player still seeking gets it on the map edge, with the start crops in the hold.
func spawn_starter_boats() -> void:
	var grid := world_grid as WorldGrid
	var starts: Array[Vector2i] = []
	if grid:
		starts = SettlementSite.edge_starts(grid, GameSession.players.size(), grid.world_seed)
	for i in GameSession.players.size():
		var owner := _player_at_index(i)
		if owner and owner.settlement_founded:
			spawn_ship(i, FamilyCrew.STARTER_BOAT_ROM)
		else:
			var tile := starts[i] if i < starts.size() else Vector2i(-1, -1)
			_spawn_seeking_ship(i, tile)


## Players whose slot is still empty are seeking. A placed tile (heightmap tool, old save) is already founded.
func _mark_settlement_progress() -> void:
	var grid := world_grid as WorldGrid
	if grid == null:
		return
	for i in GameSession.players.size():
		var owner := _player_at_index(i)
		if owner == null:
			continue
		var tile := grid.get_settlement_tile(i)
		var placed := tile.x >= 0 and tile.y >= 0
		owner.settlement_founded = placed
		owner.founded_tick = 0 if placed else -1


## Gift færing on an edge tile. Start crops ride in the hold, up to capacity; the rest waits on the player.
## Other start goods stay put and are not produced or eaten until the farm exists. No second boat.
func _spawn_seeking_ship(home_idx: int, tile: Vector2i) -> void:
	var owner := _player_at_index(home_idx)
	if owner == null or world_grid == null or tile.x < 0:
		ObserverLog.log("  -> Ingen startskip (ingen kantflise for spiller %d)" % home_idx)
		return
	var grid := world_grid as WorldGrid
	var dx := float(grid.grid_size) * 0.5 - float(tile.x)
	var dy := float(grid.grid_size) * 0.5 - float(tile.y)
	var unit := register_ship(ShipNameGenerator.get_unique_name(), FamilyCrew.STARTER_BOAT_ROM, tile,
		atan2(-dy, dx), home_idx, -1, _new_ship_look(home_idx, {}), false)
	if unit == null:
		return
	unit.task = ShipUnit.TASK_SEEK
	unit.docked = false
	var crops: int = int(owner.resources.get(ResourceConstants.Id.CROPS, 0))
	var aboard: int = mini(crops, unit.cargo_capacity)
	if aboard > 0:
		owner.remove_resource(ResourceConstants.Id.CROPS, aboard)
		unit.cargo[ResourceConstants.Id.CROPS] = aboard
	ship_spawned.emit(unit)
	ObserverLog.log("  -> Startskip '%s' ved kanten (%d,%d) med %d avling om bord, høvding '%s'" % [
		unit.name, tile.x, tile.y, aboard, owner.display_name])


## The shared founding. Caller has already checked the site. Still re-checks, and changes nothing if it fails.
## The start ship is drawn up as the farm's first boat. Provisions unload once. No extra færing, no extra honor.
func commit_founding(player_index: int, unit: ShipUnit, center: Vector2i) -> bool:
	var grid := world_grid as WorldGrid
	var owner := _player_at_index(player_index)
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
	owner.founded_tick = clock.tick_count
	owner.set_slot_active(PlayerConstants.LanghusSlot.FARMER, true)
	settlement_founded.emit(player_index)
	unit.voyage_honor_paid = true
	dock_ship(unit)
	ObserverLog.log("  [Grunnleggelse] '%s' grunnla gård ved (%d,%d)" % [owner.display_name, center.x, center.y])
	return true


## Look for a new ship: light new wood (ShipLook.create_new); colors from the naust overrides or else
## the owner's color (home_idx -1 = outside visitor, random colors), with random stripes on the top strake.
func _new_ship_look(home_idx: int, overrides: Dictionary) -> ShipLook:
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
	var color: int = session_pl.color_index % n if session_pl else randi() % n
	look.top_strake_color = color
	look.stem_ornament_color = color
	look.flag_color = color if session_pl else randi() % n
	look.top_strake_stripes = ShipLook.random_stripes(color)
	return look


## home_player_index: index into GameSession.players for the AI settlement this ship belongs to (-1 = unknown).
## heading_y: initial heading (Node3D.rotation.y convention). Cargo max: 10 × rom per ship.
func register_ship(ship_name: String, rom: int, tile_pos: Vector2i, heading_y: float, home_player_index: int = -1,
		target_player_index: int = -1, look: ShipLook = null, load_cargo: bool = true) -> ShipUnit:
	var unit := fleet.create(ship_name, rom, tile_pos, heading_y, target_player_index)
	unit.built_tick = clock.tick_count
	unit.launched_tick = clock.tick_count
	unit.home_player_index = home_player_index
	var owner := _player_at_index(home_player_index)
	if owner and not FamilyCrew.assign(unit, owner, fleet.ships, clock.tick_count):
		return null
	if look:
		unit.look = look
	if load_cargo:
		trade.load_ship_cargo(unit)
	fleet.add(unit)
	if owner:
		owner.ships.append(unit.id)
		_observe_ship_route(unit, tile_pos, tile_pos)
	return unit


## Outside (homeless) ship that spawned at the map edge.
func register_outside_ship(ship_name: String, rom: int, tile_pos: Vector2i, heading_y: float, target_player_index: int,
		look: ShipLook = null) -> ShipUnit:
	var unit := fleet.create(ship_name, rom, tile_pos, heading_y, target_player_index)
	unit.built_tick = clock.tick_count
	unit.is_outside = true
	if look:
		unit.look = look
	trade.load_outside_ship_cargo(unit)
	return fleet.add(unit)


func get_ship(ship_id: int) -> ShipUnit:
	return fleet.get_ship(ship_id)


## Ship came home or reached the map edge. A player's ship unloads its cargo and is drawn up on land
## (it stays in the fleet); an outside visitor leaves the map.
func dock_ship(unit: ShipUnit) -> void:
	if unit.is_outside or unit.home_player_index < 0:
		fleet.remove(unit)
		return
	trade.unload_cargo(unit)
	FamilyCrew.release(unit)
	unit.docked = true
	unit.returning = false
	unit.event = {}
	unit.event_resolved = false
	unit.stuck_turns = 0
	unit.explore_target = Vector2i(-1, -1)
	unit.last_route.clear()
	unit.port_turns = FishingRules.REST_TURNS if unit.task == ShipUnit.TASK_FISH else ShipUnit.HOME_REST_TURNS
	ship_docked.emit(unit)


## Put a docked ship back to sea at water tile `tile_pos` on a new voyage: trade (with cargo and a
## known target) or fishing (empty hold, ShipUnit.TASK_FISH).
func launch_ship(unit: ShipUnit, tile_pos: Vector2i, task: String = ShipUnit.TASK_TRADE) -> bool:
	var owner := _player_at_index(unit.home_player_index)
	if not unit.docked or owner == null or not VoyageRules.can_set_out(clock.season):
		return false
	if not FamilyCrew.assign(unit, owner, fleet.ships, clock.tick_count):
		return false
	unit.launched_tick = clock.tick_count
	var trade_target: Dictionary = trade.pick_ai_ship_trade_target(unit.home_player_index)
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
		trade.load_ship_cargo(unit)
	_observe_ship_route(unit, tile_pos, tile_pos)
	return true


func clear_ships() -> void:
	fleet.clear()
	for pid in players.ids():
		players.get_player(pid).ships.clear()


## The ships owned by the player at GameSession.players index.
func get_player_ships(player_index: int) -> Array[ShipUnit]:
	var out: Array[ShipUnit] = []
	var owner := _player_at_index(player_index)
	if owner:
		for ship_id in owner.ships:
			var unit := fleet.get_ship(ship_id)
			if unit:
				out.append(unit)
	return out


func _player_at_index(player_index: int) -> Player:
	return players.get_player(players.id_at_index(player_index))


## Fleet for the save game: every ship (players' and outside visitors) with its appearance.
func serialize_fleet() -> Dictionary:
	var out: Array = []
	for unit in fleet.ships:
		out.append(unit.to_dict())
	return {"next_id": fleet.next_id(), "ships": out}


## Replace the fleet with saved ships and give each player back its own. Call after players are set up.
func restore_fleet(data: Dictionary) -> void:
	clear_ships()
	var units: Array[ShipUnit] = []
	for d in data.get("ships", []):
		if d is Dictionary:
			var unit := ShipUnit.from_dict(d)
			if unit.built_tick < 0:
				unit.built_tick = clock.tick_count # legacy save: age unknown, start at zero
			units.append(unit)
	fleet.restore(units, int(data.get("next_id", 1)))
	for unit in units:
		var owner := _player_at_index(unit.home_player_index)
		if owner and not unit.is_outside:
			owner.ships.append(unit.id)
			if not unit.docked and unit.crew_ids.is_empty():
				unit.crew_ids = FamilyCrew.select(owner, fleet.ships, clock.tick_count, FamilyCrew.required_count(unit.rom))


func get_occupied_tile_positions() -> Array:
	return fleet.occupied_tiles()


func get_global_max_ai_ship_rom() -> int:
	return fleet.max_ai_rom()


## { "cargo_rid": String, "target_idx": int } for a new AI ship from home_idx.
func pick_ai_ship_trade_target(home_idx: int, _capacity: int = 0) -> Dictionary:
	return trade.pick_ai_ship_trade_target(home_idx)


## Demography runs for every player, without the renderer.
func _advance_families(run_year: bool = true) -> void:
	var all_players: Array = []
	for pid in players.ids():
		all_players.append(players.get_player(pid))
	if not run_year:
		for player in all_players:
			for family in player.get_families():
				family.ensure_people(player.id, clock.tick_count)
		return
	# A family still at sea is kept as it boarded: no births, marriages or hunger on a farm that does not exist.
	var settled: Array = []
	for player in all_players:
		if player.settlement_founded:
			settled.append(player)
	# Discovery/contact integration is deliberately deferred: no hidden map access.
	for event in FamilyDemographics.advance(settled, clock.tick_count, {},
			FamilyCrew.away_all_year_ids(fleet.ships, clock.tick_count)):
		ObserverLog.log("  [Familie] %s" % JSON.stringify(event))
		if game_log:
			game_log.log_move(str(event.home_id), "family_" + str(event.type), event)


## Check once per turn before movement, never during rendering.
func _process_shipwrecks() -> void:
	if world_grid == null:
		return
	var seed_value: int = int(world_grid.world_seed)
	for unit in fleet.ships.duplicate():
		if ShipwreckRisk.should_wreck(unit, seed_value, clock.tick_count):
			wreck_ship(unit)

## Explicit domain operation also used by forced test scenarios. Idempotent.
func wreck_ship(unit: ShipUnit) -> bool:
	if unit == null or fleet.get_ship(unit.id) != unit or not ShipwreckRisk.is_exposed(unit):
		return false
	var snapshot := ShipwreckRisk.snapshot(unit, clock.tick_count)
	var owner := _player_at_index(unit.home_player_index)
	if owner:
		owner.ships.erase(unit.id)
		var seed_value: int = int(world_grid.world_seed) if world_grid != null else 0
		snapshot["crew_outcome"] = ShipwreckCrewOutcomes.resolve(unit, owner, clock.tick_count, seed_value)
		var outcome: Dictionary = snapshot.crew_outcome
		ObserverLog.log("  [Forlis] %d omkom, %d overlevde" % [outcome.died.size(), outcome.survived.size()])
	var pid := owner.id if owner else "outside"
	if game_log:
		game_log.log_move(pid, "shipwreck", snapshot)
	ObserverLog.log("  [Forlis] '%s' · %.1f år · last tapt: %s" % [unit.name, unit.age_years(clock.tick_count), str(unit.cargo)])
	# Removal is authoritative before notification; ship_removed carries the same unit.
	unit.cargo.clear()
	unit.event.clear()
	unit.event_resolved = true
	# Flag on the transient domain object, not on the save game.
	unit.set_meta("shipwreck_snapshot", snapshot)
	fleet.remove(unit)
	shipwrecked.emit(unit, snapshot)
	return true


## Shared preflight for AI and current renderer-owned spawn flow.
func can_crew_ship(player_index: int, rom: int) -> bool:
	var owner := _player_at_index(player_index)
	var required := FamilyCrew.required_count(rom)
	return FamilyCrew.select(owner, fleet.ships, clock.tick_count, required).size() == required


func _process_rescued_crew() -> void:
	for pid in players.ids():
		var owner := players.get_player(pid)
		for person_id in ShipwreckCrewOutcomes.process_returns(owner, clock.tick_count):
			ObserverLog.log("  [Forlis] %s kom hjem" % person_id)
			if game_log:
				game_log.log_move(pid, "shipwreck_survivor_return", {"person_id": person_id, "tick": clock.tick_count})


## Rebuild current visibility from actual positions, preserving historical knowledge.
func _refresh_exploration_visibility() -> void:
	if not is_instance_valid(world_grid):
		return
	for pid in players.ids():
		var p := players.get_player(pid)
		p.exploration.begin_visibility()
	for i in GameSession.players.size():
		var p := _player_at_index(i)
		if p:
			p.exploration.reveal(world_grid, world_grid.get_settlement_tile(i), ExplorationKnowledge.HOME_RADIUS)
	for unit in fleet.ships:
		if unit.docked or unit.is_outside:
			continue
		var p := _player_at_index(unit.home_player_index)
		if p:
			p.exploration.reveal(world_grid, unit.tile_pos, ExplorationKnowledge.SHIP_RADIUS)
	for pid in players.ids():
		_discover_visible_settlements(players.get_player(pid))

func _observe_ship_route(unit: ShipUnit, start: Vector2i, finish: Vector2i) -> void:
	if not is_instance_valid(world_grid) or unit.is_outside or unit.docked:
		return
	var p := _player_at_index(unit.home_player_index)
	if p == null:
		return
	var known_before := p.exploration.discovered_count()
	var corners: Array[Vector2i] = [start, finish]
	if unit.last_route.size() >= 2 and unit.last_route[0] == start and unit.last_route[-1] == finish:
		corners = unit.last_route
	for i in range(1, corners.size()):
		for pos in ExplorationKnowledge.route_tiles(corners[i - 1], corners[i]):
			p.exploration.reveal(world_grid, pos, ExplorationKnowledge.SHIP_RADIUS)
	if start != finish and p.exploration.discovered_count() > known_before:
		unit.voyage_discovered = true
	_discover_visible_settlements(p)

func _discover_visible_settlements(p: Player) -> void:
	for i in GameSession.players.size():
		var other_id := players.id_at_index(i)
		if other_id == p.id:
			continue
		var pos: Vector2i = world_grid.get_settlement_tile(i)
		if p.exploration.discover_settlement(other_id, pos, clock.tick_count):
			ObserverLog.log("  [Oppdagelse] '%s' oppdaget '%s'" % [p.display_name, players.display_name(other_id)])
			if game_log:
				game_log.log_move(p.id, "settlement_discovered", {"settlement_id": other_id, "tile": [pos.x, pos.y], "tick": clock.tick_count})

func serialize_exploration() -> Dictionary:
	var data := {}
	for pid in players.ids():
		data[pid] = players.get_player(pid).exploration.to_dict()
	return data

func _restore_exploration(data: Dictionary) -> void:
	if not is_instance_valid(world_grid):
		return
	for pid in players.ids():
		players.get_player(pid).exploration.restore(data.get(pid, {}), int(world_grid.grid_size))
	_refresh_exploration_visibility()
