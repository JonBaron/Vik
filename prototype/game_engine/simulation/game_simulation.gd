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
##   sim.write_jsonl("user://sim.jsonl")   # events + summary for analysis, see Spec/Implementasjon/Simulering.md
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
## What happened, in order: {"type", "tick", "year", "season", ...}. Types: ship_built, shipwrecked,
## population (change in families), contact (first contact), game_over, log (observer log line).
var events: Array[Dictionary] = []
var _contacts: Dictionary = {}


## New AI-only game on a fresh world. grid_size 0 = WorldGrid.DEFAULT_GRID_SIZE;
## player_count 0 = from the grid size (fewer if the map has no room for more settlements).
func start(parent: Node, p_world_seed: int, grid_size: int = 0, player_count: int = 0) -> void:
	world_seed = p_world_seed
	grid = WorldGrid.new()
	grid.name = "SimulationWorld"
	parent.add_child(grid)
	GameSession.pending_new_game_grid_size = grid_size if grid_size > 0 else WorldGrid.DEFAULT_GRID_SIZE
	GameSession.pending_player_count = player_count
	ShipNameGenerator.reset()
	GameState.tick_count = 0
	GameState.ship_spawned.connect(_on_ship_spawned)
	GameState.shipwrecked.connect(_on_shipwrecked)
	GameState.game_over.connect(_on_game_over)
	ObserverLog.message_logged.connect(_on_log)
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
	_record_changes(stats[stats.size() - 2], stats.back())
	check_invariants()


func finish() -> void:
	if GameState.ship_spawned.is_connected(_on_ship_spawned):
		GameState.ship_spawned.disconnect(_on_ship_spawned)
		GameState.shipwrecked.disconnect(_on_shipwrecked)
		GameState.game_over.disconnect(_on_game_over)
		ObserverLog.message_logged.disconnect(_on_log)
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
			"slots": p.active_langhus_slots.size(),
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
	if stats.size() > 1:
		var previous: Dictionary = stats[stats.size() - 2]
		for i in stats.back().players.size():
			var row: Dictionary = stats.back().players[i]
			var before: Dictionary = previous.players[i]
			if row.explored_tiles < before.explored_tiles or row.contacts < before.contacts or row.known_settlements < before.known_settlements:
				found.append("exploration memory regressed for %s" % row.id)
			if before.first_contact_tick >= 0 and row.first_contact_tick != before.first_contact_tick:
				found.append("first contact changed for %s" % row.id)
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


## Per player over the whole game: people, families, ships, contacts, exploration and resources.
func summary() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var first: Dictionary = stats[0]
	var last: Dictionary = stats.back()
	for i in last.players.size():
		var row: Dictionary = last.players[i]
		var pid: String = row.id
		var min_people: int = row.people
		var max_resources := {}
		for s in stats:
			min_people = mini(min_people, s.players[i].people)
			for rid in s.players[i].resources:
				max_resources[rid] = maxi(int(max_resources.get(rid, 0)), int(s.players[i].resources[rid]))
		var counts := {"ship_built": 0, "shipwrecked": 0, "families_lost": 0, "families_gained": 0}
		for e in events:
			if e.get("player", "") != pid:
				continue
			match e.type:
				"population":
					if e.change < 0:
						counts.families_lost -= e.change
					else:
						counts.families_gained += e.change
				_:
					if counts.has(e.type):
						counts[e.type] += 1
		out.append({
			"player": pid,
			"name": row.name,
			"people_start": first.players[i].people,
			"people_end": row.people,
			"people_min": min_people,
			"families_end": row.population,
			"families_lost": counts.families_lost,
			"families_gained": counts.families_gained,
			"ships_built": counts.ship_built,
			"ships_wrecked": counts.shipwrecked,
			"ships_end": row.ships,
			"explored_tiles": row.explored_tiles,
			"contacts": row.contacts,
			"first_contact_tick": row.first_contact_tick,
			"resources_end": row.resources,
			"resources_max": max_resources,
		})
	return out


## Players whose whole state (people, ships, resources, exploration) has not changed in the last `turns` turns.
func stalled_players(turns: int) -> Array[String]:
	var out: Array[String] = []
	if stats.size() <= turns:
		return out
	var last: Dictionary = stats.back()
	for i in last.players.size():
		var stalled := true
		for t in range(stats.size() - 1 - turns, stats.size() - 1):
			if _player_state(stats[t].players[i]) != _player_state(last.players[i]):
				stalled = false
				break
		if stalled:
			out.append(last.players[i].id)
	return out


## Events and summary as JSON lines: {"type":"game",...}, every event, then one {"type":"summary"} per player.
func write_jsonl(path: String) -> Error:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	var last: Dictionary = stats.back()
	f.store_line(JSON.stringify({"type": "game", "seed": world_seed, "grid": grid.grid_size if grid else 0,
		"players": last.players.size(), "turns": stats.size() - 1, "year": last.year,
		"ships_spawned": ships_spawned, "ships_wrecked": ships_wrecked, "violations": violations,
		"game_over": game_over_reason}))
	for e in events:
		f.store_line(JSON.stringify(e))
	for row in summary():
		var line := row.duplicate()
		line["type"] = "summary"
		f.store_line(JSON.stringify(line))
	return OK


static func _player_state(row: Dictionary) -> Array:
	return [row.population, row.people, row.ships, row.resources, row.explored_tiles, row.contacts]


func _event(type: String, data: Dictionary = {}) -> void:
	var e := {"type": type, "tick": GameState.tick_count, "year": GameState.get_year(), "season": GameState.season}
	e.merge(data)
	events.append(e)


func _owner_id(unit: ShipUnit) -> String:
	if unit.is_outside or unit.home_player_index < 0:
		return "outside"
	return GameState.get_player_id_at_index(unit.home_player_index)


## Events read from two snapshots: families gained or lost, first contact between players.
func _record_changes(before: Dictionary, after: Dictionary) -> void:
	for i in after.players.size():
		var row: Dictionary = after.players[i]
		var change: int = int(row.population) - int(before.players[i].population)
		if change != 0:
			_event("population", {"player": row.id, "change": change, "families": row.population,
				"crops": int(row.resources.get("crops", 0)), "fish": int(row.resources.get("fish", 0))})
	for pid in GameState.players.ids():
		var player := GameState.get_player(pid)
		for other_id in player.exploration.known_contacts():
			var key := "%s>%s" % [pid, other_id]
			if not _contacts.has(key):
				_contacts[key] = true
				_event("contact", {"player": pid, "other": other_id})


func _on_ship_spawned(unit: ShipUnit) -> void:
	ships_spawned += 1
	_event("ship_built", {"player": _owner_id(unit), "ship": unit.name, "rom": unit.rom})


func _on_shipwrecked(unit: ShipUnit, _snapshot: Dictionary) -> void:
	ships_wrecked += 1
	_event("shipwrecked", {"player": _owner_id(unit), "ship": unit.name, "rom": unit.rom})


func _on_game_over(reason: String) -> void:
	if game_over_reason.is_empty():
		game_over_reason = "tick %d: %s" % [GameState.tick_count, reason]
	_event("game_over", {"reason": reason})


func _on_log(text: String) -> void:
	_event("log", {"text": text.strip_edges()})


static func _first_contact_tick(knowledge: ExplorationKnowledge) -> int:
	var first := -1
	for record in knowledge.known_contacts().values():
		var tick: int = record.first_contact_tick
		if first < 0 or tick < first:
			first = tick
	return first
