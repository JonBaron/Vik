extends Node
## Autoload: game state facade.
## Owns the engine services and orchestrates a turn; the public API forwards to the services so callers
## need not know how state is split. New code may use the services directly (players, economy, fleet, trade, clock).
## A new turn rule calls register_turn_step(); advance_turn itself stays the ordered step list.

const GameLog = preload("res://game_engine/event_log/game_log.gd")

signal turn_advanced(tick_count: int, season: int)
signal resources_changed(resource_id: String, amount: int)
signal ship_spawned(unit: ShipUnit)
signal unit_moved(unit: ShipUnit, old_tile_pos: Vector2i, new_tile_pos: Vector2i)
signal ship_removed(unit: ShipUnit)
signal shipwrecked(unit: ShipUnit, snapshot: Dictionary)
signal ship_docked(unit: ShipUnit)
signal settlement_founded(player_index: int)
signal langhus_slots_changed
signal event_no_food(event_dict: Dictionary)
signal game_over(reason: String)

const HUMAN_ID := PlayerRegistry.HUMAN_ID
const TICKS_PER_YEAR := TurnClock.TICKS_PER_YEAR

var clock := TurnClock.new()
var players := PlayerRegistry.new()
var economy := SettlementEconomy.new(players)
var fleet := ShipFleet.new()
var trade := TradeService.new(players, fleet)
var fleet_service: FleetService
var founding: FoundingService
var exploration: ExplorationService
var game_log: GameLog = null
var world_grid = null

var tick_count: int:
	get: return clock.tick_count
	set(value): clock.set_tick(value)
var season: int:
	get: return clock.season
var ships: Array[ShipUnit]:
	get: return fleet.ships

var _turn_participants: Array[TurnParticipant] = []
var _turn_steps: Array[Callable] = []


func _ready() -> void:
	players.resources_changed.connect(resources_changed.emit)
	economy.slots_changed.connect(langhus_slots_changed.emit)
	economy.no_food.connect(event_no_food.emit)
	economy.all_starved.connect(game_over.emit)
	fleet.ship_removed.connect(ship_removed.emit)
	players.init_default()
	fleet_service = FleetService.new(players, fleet, trade, clock)
	founding = FoundingService.new(players, clock)
	exploration = ExplorationService.new(players, fleet, clock)
	unit_moved.connect(exploration.observe_ship_route)
	game_log = GameLog.new()
	game_log.open_session()
	_bind_turn_steps()


func register_turn_participant(participant: TurnParticipant) -> void:
	if participant not in _turn_participants:
		_turn_participants.append(participant)


## Append a step to the turn. Built-in steps are already registered when this autoload is ready,
## so a step registered afterwards runs after them, in registration order.
func register_turn_step(step: Callable) -> void:
	_turn_steps.append(step)


func reset_for_new_game() -> void:
	players.rebuild_from_session()
	founding.mark_settlement_progress()
	fleet.clear()
	economy.setup_new_game_slots()
	exploration.refresh_visibility()
	FamilyTurn.advance(players, fleet.ships, clock.tick_count, game_log, false)
	for tp in _turn_participants:
		tp.on_new_game()
	if game_log:
		game_log.open_session()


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
	fleet_service.restore_fleet(gs.get("fleet", {}))
	exploration.restore_exploration(gs.get("exploration", {}))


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
	for step in _turn_steps:
		step.call()


func _bind_turn_steps() -> void:
	register_turn_step(func() -> void: clock.advance())
	register_turn_step(exploration.refresh_visibility)
	register_turn_step(fleet_service.process_rescued_crew)
	register_turn_step(_turn_log_round)
	register_turn_step(_turn_participants_start)
	register_turn_step(fleet_service.process_shipwrecks)
	register_turn_step(_turn_move_ships)
	register_turn_step(exploration.refresh_visibility)
	register_turn_step(_turn_trade)
	register_turn_step(_turn_participants_events)
	register_turn_step(func() -> void: economy.process_turn(clock.tick_count))
	register_turn_step(_turn_families)
	register_turn_step(func() -> void: turn_advanced.emit(clock.tick_count, clock.season))


func _turn_log_round() -> void:
	ObserverLog.log("─── Runde %d · %s, år %d ───" % [clock.tick_count, clock.get_season_display_name(), clock.get_year()])


func _turn_participants_start() -> void:
	for tp in _turn_participants:
		tp.on_turn_start()


func _turn_move_ships() -> void:
	var occupied := fleet.occupied_tiles()
	var ships_moved := 0
	for tp in _turn_participants:
		ships_moved += tp.move_units(occupied)
	if ships.size() > 0:
		ObserverLog.log("  Skip: %d/%d bevegde seg" % [ships_moved, ships.size()])
	else:
		ObserverLog.log("  Skip: ingen i spill")


func _turn_trade() -> void:
	trade.generate_arrival_events(world_grid)
	trade.log_ship_states()


func _turn_participants_events() -> void:
	for tp in _turn_participants:
		tp.on_events_generated()


func _turn_families() -> void:
	FamilyTurn.advance(players, fleet.ships, clock.tick_count, game_log)
	economy.log_snapshot()


func get_year() -> int: return clock.get_year()
func get_season_display_name() -> String: return clock.get_season_display_name()
func get_phase() -> int: return clock.get_phase()
func get_player(player_id: String) -> Player: return players.get_player(player_id)
func get_local_player() -> Player: return players.get_local_player()
func get_current_human_player_id() -> String: return players.get_human_id()
func get_turn_trigger_player_id() -> String: return players.get_turn_trigger_id()
func get_player_id_at_index(player_index: int) -> String: return players.id_at_index(player_index)
func get_player_display_name(player_id: String) -> String: return players.display_name(player_id)
func get_ai_player_name(home_player_index: int) -> String: return players.name_at_index(home_player_index)
func get_resource(resource_id: String) -> int:
	var p := players.get_local_player()
	return p.get_resource(resource_id) if p else 0
func get_player_resource(player_id: String, resource_id: String) -> int: return players.get_resource(player_id, resource_id)
func has_player_resources(player_id: String, cost: Dictionary) -> bool: return players.has_resources(player_id, cost)
func add_player_resource(player_id: String, resource_id: String, amount: int) -> void: players.add_resource(player_id, resource_id, amount)
func remove_player_resource(player_id: String, resource_id: String, amount: int) -> bool: return players.remove_resource(player_id, resource_id, amount)
func get_player_langhus_population(player_id: String) -> int: return economy.get_population(player_id)
func set_player_langhus_population(player_id: String, value: int) -> void: economy.set_population(player_id, value)
func set_player_langhus_slot_active(player_id: String, slot_id: String, active: bool) -> bool: return economy.set_slot_active(player_id, slot_id, active)
func is_langhus_slot_active(slot_id: String) -> bool: return economy.is_local_slot_active(slot_id)
func has_slot_inputs(player_id: String, slot_id: String) -> bool: return economy.has_slot_inputs(player_id, slot_id)
func get_langhus_slot_production_per_turn(slot_id: String) -> int: return economy.local_slot_production(slot_id)
func get_resource_production_per_turn(resource_id: String) -> int: return economy.local_resource_production(resource_id)
func get_langhus_idle_count() -> int: return economy.local_idle_count()
func spawn_ship(home_idx: int, rom: int, color_overrides: Dictionary = {}) -> ShipUnit: return fleet_service.spawn_ship(home_idx, rom, color_overrides)
func spawn_outside_ship(target_idx: int, rom: int) -> ShipUnit: return fleet_service.spawn_outside_ship(target_idx, rom)
func spawn_starter_boats() -> void: fleet_service.spawn_starter_boats()
func _new_ship_look(home_idx: int, overrides: Dictionary) -> ShipLook: return fleet_service.make_ship_look(home_idx, overrides)
func commit_founding(player_index: int, unit: ShipUnit, center: Vector2i) -> bool: return founding.commit_founding(player_index, unit, center)
func register_ship(ship_name: String, rom: int, tile_pos: Vector2i, heading_y: float, home_player_index: int = -1, target_player_index: int = -1, look: ShipLook = null, load_cargo: bool = true) -> ShipUnit:
	return fleet_service.register_ship(ship_name, rom, tile_pos, heading_y, home_player_index, target_player_index, look, load_cargo)
func register_outside_ship(ship_name: String, rom: int, tile_pos: Vector2i, heading_y: float, target_player_index: int, look: ShipLook = null) -> ShipUnit:
	return fleet_service.register_outside_ship(ship_name, rom, tile_pos, heading_y, target_player_index, look)
func get_ship(ship_id: int) -> ShipUnit: return fleet_service.get_ship(ship_id)
func dock_ship(unit: ShipUnit) -> void: fleet_service.dock_ship(unit)
func launch_ship(unit: ShipUnit, tile_pos: Vector2i, task: String = ShipUnit.TASK_TRADE) -> bool: return fleet_service.launch_ship(unit, tile_pos, task)
func clear_ships() -> void: fleet_service.clear_ships()
func get_player_ships(player_index: int) -> Array[ShipUnit]: return fleet_service.get_player_ships(player_index)
func serialize_fleet() -> Dictionary: return fleet_service.serialize_fleet()
func restore_fleet(data: Dictionary) -> void: fleet_service.restore_fleet(data)
func get_occupied_tile_positions() -> Array: return fleet.occupied_tiles()
func get_global_max_ai_ship_rom() -> int: return fleet.max_ai_rom()
func pick_ai_ship_trade_target(home_idx: int, _capacity: int = 0) -> Dictionary: return trade.pick_ai_ship_trade_target(home_idx)
func wreck_ship(unit: ShipUnit) -> bool: return fleet_service.wreck_ship(unit)
func can_crew_ship(player_index: int, rom: int) -> bool: return fleet_service.can_crew_ship(player_index, rom)
func serialize_exploration() -> Dictionary: return exploration.serialize_exploration()
