class_name GameSimulation
extends RefCounted
## Plays an AI-only game without the world scene: world generation, AI turns, economy, families and
## ships run in the engine alone. Used by tests (test_simulation) and console mode to find runtime errors
## and to watch game balance over many turns.
##
##   var sim := GameSimulation.new()
##   sim.start(parent_node, 42)
##   sim.run(200)
##   print(sim.violations, sim.stats.back())
##
## Turn participants (game_ai) must be registered with GameState, as the GameAi autoload does.

const WATER_TERRAIN: Array[String] = ["deep_sea", "coast"]

var world_seed: int = 0
var grid: WorldGrid = null
## One snapshot() per turn, after the turn; stats[0] is the start of the game.
var stats: Array[Dictionary] = []
## Broken rules found by check_invariants(), "tick N: message".
var violations: Array[String] = []
var ships_spawned: int = 0
var ships_wrecked: int = 0
var game_over_reason: String = ""


## New AI-only game on a fresh world. grid_size 0 = WorldGrid.DEFAULT_GRID_SIZE.
func start(parent: Node, p_world_seed: int, grid_size: int = 0) -> void:
	world_seed = p_world_seed
	grid = WorldGrid.new()
	grid.name = "SimulationWorld"
	parent.add_child(grid)
	GameSession.pending_new_game_grid_size = grid_size if grid_size > 0 else WorldGrid.DEFAULT_GRID_SIZE
	ShipNameGenerator.reset()
	GameState.tick_count = 0
	GameState.season = 0
	GameState.ship_spawned.connect(_on_ship_spawned)
	GameState.shipwrecked.connect(_on_shipwrecked)
	GameState.game_over.connect(_on_game_over)
	GameSession.create_ai_only_session(grid, world_seed)
	GameState.spawn_initial_ai_ships()
	stats.append(snapshot())
	check_invariants()


func run(turns: int) -> void:
	for i in turns:
		step()


func step() -> void:
	GameState.advance_turn()
	stats.append(snapshot())
	check_invariants()


func finish() -> void:
	if GameState.ship_spawned.is_connected(_on_ship_spawned):
		GameState.ship_spawned.disconnect(_on_ship_spawned)
		GameState.shipwrecked.disconnect(_on_shipwrecked)
		GameState.game_over.disconnect(_on_game_over)
	GameState.clear_ships()
	GameSession.clear_tile_world()
	grid = null


## State after the current turn: totals and one entry per player.
func snapshot() -> Dictionary:
	var player_rows: Array[Dictionary] = []
	for i in GameSession.players.size():
		var p: Player = GameState.get_player(GameState.get_player_id_at_index(i))
		if p == null:
			continue
		var people := 0
		for f in p.families:
			people += f.members.size()
		player_rows.append({
			"id": p.id,
			"name": p.display_name,
			"population": p.langhus_population,
			"families": p.families.size(),
			"people": people,
			"ships": GameState.get_player_ships(i).size(),
			"resources": p.resources.duplicate(),
			"explored_tiles": p.exploration.discovered_count(),
			"known_settlements": p.exploration.known_settlements().size(),
			"contacts": p.exploration.known_contacts().size(),
			"first_contact_tick": _first_contact_tick(p.exploration),
		})
	var outside := 0
	var cargo := 0
	for unit in GameState.ships:
		if unit.is_outside:
			outside += 1
		cargo += unit.cargo_total()
	return {
		"tick": GameState.tick_count,
		"year": GameState.get_year(),
		"season": GameState.season,
		"ships": GameState.ships.size(),
		"outside_ships": outside,
		"cargo": cargo,
		"ships_spawned": ships_spawned,
		"ships_wrecked": ships_wrecked,
		"players": player_rows,
	}


## Engine rules that must hold after every turn. Appends to violations and returns the new ones.
func check_invariants() -> Array[String]:
	var found: Array[String] = []
	var ids := {}
	for unit in GameState.ships:
		if ids.has(unit.id):
			found.append("ship id %d used twice" % unit.id)
		ids[unit.id] = true
		if not unit.docked and grid.get_terrain_at(unit.tile_pos) not in WATER_TERRAIN:
			found.append("ship '%s' on %s at %s" % [unit.name, grid.get_terrain_at(unit.tile_pos), unit.tile_pos])
		if unit.cargo_total() > unit.cargo_capacity:
			found.append("ship '%s' carries %d > capacity %d" % [unit.name, unit.cargo_total(), unit.cargo_capacity])
		if not unit.is_outside and (unit.home_player_index < 0 or unit.home_player_index >= GameSession.players.size()):
			found.append("ship '%s' has no home (index %d)" % [unit.name, unit.home_player_index])
	for row in stats.back().players:
		for rid in row.resources:
			if int(row.resources[rid]) < 0:
				found.append("%s has %d %s" % [row.id, row.resources[rid], rid])
		if row.population < 0:
			found.append("%s population %d" % [row.id, row.population])
	for pid in GameState.players.ids():
		var player := GameState.get_player(pid)
		for other_id in player.exploration.known_contacts():
			var other := GameState.get_player(other_id)
			if other == null or other_id == pid or not other.exploration.has_contact(pid):
				found.append("invalid reciprocal contact %s -> %s" % [pid, other_id])
		if player.exploration.discovered_count() > grid.grid_size * grid.grid_size:
			found.append("exploration exceeds map bounds for %s" % pid)
	for f in found:
		violations.append("tick %d: %s" % [GameState.tick_count, f])
	return found


## One row per year (the last turn of each year): year, ships, wrecks and per-player population/resources.
func yearly_stats() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for i in stats.size():
		if i == stats.size() - 1 or stats[i + 1].year != stats[i].year:
			out.append(stats[i])
	return out


func _on_ship_spawned(_unit: ShipUnit) -> void:
	ships_spawned += 1


func _on_shipwrecked(_unit: ShipUnit, _snapshot: Dictionary) -> void:
	ships_wrecked += 1


func _on_game_over(reason: String) -> void:
	if game_over_reason.is_empty():
		game_over_reason = "tick %d: %s" % [GameState.tick_count, reason]


static func _first_contact_tick(knowledge: ExplorationKnowledge) -> int:
	var first := -1
	for record in knowledge.known_contacts().values():
		var tick: int = record.first_contact_tick
		if first < 0 or tick < first:
			first = tick
	return first
