class_name ExplorationService
extends RefCounted
## What each player can see right now, and which settlements that reveals.
## Historical knowledge stays on the player. Signals and the log go through GameState.

var _players: PlayerRegistry
var _fleet: ShipFleet
var _clock: TurnClock


func _init(players: PlayerRegistry, fleet: ShipFleet, clock: TurnClock) -> void:
	_players = players
	_fleet = fleet
	_clock = clock


func _player_at(player_index: int) -> Player:
	return _players.get_player(_players.id_at_index(player_index))


## Rebuild current visibility from actual positions, preserving historical knowledge.
func refresh_visibility() -> void:
	if not is_instance_valid(GameState.world_grid):
		return
	for pid in _players.ids():
		var p := _players.get_player(pid)
		p.exploration.begin_visibility()
	for i in GameSession.players.size():
		var p := _player_at(i)
		if p:
			p.exploration.reveal(GameState.world_grid, GameState.world_grid.get_settlement_tile(i), ExplorationKnowledge.HOME_RADIUS)
	for unit in _fleet.ships:
		if unit.docked or unit.is_outside or unit.tile_pos.x < 0:
			continue
		var p := _player_at(unit.home_player_index)
		if p:
			p.exploration.reveal(GameState.world_grid, unit.tile_pos, ExplorationKnowledge.SHIP_RADIUS)
	for pid in _players.ids():
		discover_visible_settlements(_players.get_player(pid))


func observe_ship_route(unit: ShipUnit, start: Vector2i, finish: Vector2i) -> void:
	if not is_instance_valid(GameState.world_grid) or unit.is_outside or unit.docked:
		return
	var p := _player_at(unit.home_player_index)
	if p == null:
		return
	var known_before := p.exploration.discovered_count()
	var corners: Array[Vector2i] = [start, finish]
	if unit.last_route.size() >= 2 and unit.last_route[0] == start and unit.last_route[-1] == finish:
		corners = unit.last_route
	for i in range(1, corners.size()):
		for pos in ExplorationKnowledge.route_tiles(corners[i - 1], corners[i]):
			p.exploration.reveal(GameState.world_grid, pos, ExplorationKnowledge.SHIP_RADIUS)
	if start != finish and unit.task != ShipUnit.TASK_MARKET and p.exploration.discovered_count() > known_before:
		unit.voyage_discovered = true
	discover_visible_settlements(p)


func discover_visible_settlements(p: Player) -> void:
	for i in GameSession.players.size():
		var other_id := _players.id_at_index(i)
		if other_id == p.id:
			continue
		var pos: Vector2i = GameState.world_grid.get_settlement_tile(i)
		if p.exploration.discover_settlement(other_id, pos, _clock.tick_count):
			ObserverLog.log_players([p.id, other_id], "  [Oppdagelse] '%s' oppdaget '%s'" % [p.display_name, _players.display_name(other_id)])
			if GameState.game_log:
				GameState.game_log.log_move(p.id, "settlement_discovered", {"settlement_id": other_id, "tile": [pos.x, pos.y], "tick": _clock.tick_count})


func serialize_exploration() -> Dictionary:
	var data := {}
	for pid in _players.ids():
		data[pid] = _players.get_player(pid).exploration.to_dict()
	return data


func restore_exploration(data: Dictionary) -> void:
	if not is_instance_valid(GameState.world_grid):
		return
	for pid in _players.ids():
		_players.get_player(pid).exploration.restore(data.get(pid, {}), int(GameState.world_grid.grid_size))
	refresh_visibility()
