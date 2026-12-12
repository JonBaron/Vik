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
## Ship-months at sea, per player: fish, trade, explore, return. Measurement only.
var _months: Dictionary = {}
## Crew deaths from the log line that immediately precedes the wreck signal.
var _pending_crew: Dictionary = {}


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
	GameState.spawn_starter_boats()
	_record_departures()
	_record_voyage_months()
	stats.append(snapshot())
	check_invariants()


func run(turns: int) -> void:
	for i in turns:
		step()


func step() -> void:
	GameState.advance_turn()
	_record_departures()
	_record_voyage_months()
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
		var owned := GameState.get_player_ships(i)
		var aboard := 0
		var seats := 0
		var at_sea := 0
		var roms: Array[int] = []
		for unit in owned:
			roms.append(unit.rom)
			if not unit.docked:
				at_sea += 1
				aboard += unit.crew_ids.size()
				seats += FamilyCrew.required_count(unit.rom)
		roms.sort()
		player_rows.append({
			"id": p.id,
			"name": p.display_name,
			"population": p.langhus_population,
			"families": p.families.size(),
			"slots": p.active_langhus_slots.size(),
			"people": people,
			"ships": owned.size(),
			"ships_at_sea": at_sea,
			"ship_roms": roms,
			"crew_aboard": aboard,
			"crew_seats": seats,
			"rowers": FamilyCrew.crew_households(p, GameState.tick_count),
			"resources": p.resources.duplicate(),
			"explored_tiles": p.exploration.discovered_count(),
			"known_settlements": p.exploration.known_settlements().size(),
			"contacts": p.exploration.known_contacts().size(),
			"first_contact_tick": _first_contact_tick(p.exploration),
			"founded": p.settlement_founded,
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
		var first_ship_tick := -1
		var first_ship_rom := 0
		var max_rom := 0
		var voyages := {"fish": 0, "trade": 0, "explore": 0}
		var honor := {"fish": 0, "discovery": 0, "trade": 0, "contact": 0, "other": 0}
		var family := {"marriage": 0, "birth": 0, "death": 0}
		var starvation := 0
		var wreck_deaths := 0
		var refusals := {"resources": 0, "crew": 0, "berth": 0}
		for e in events:
			if e.get("player", "") != pid:
				continue
			match str(e.type):
				"population":
					if e.change < 0:
						counts.families_lost -= e.change
					else:
						counts.families_gained += e.change
				"ship_built":
					counts.ship_built += 1
					max_rom = maxi(max_rom, int(e.rom))
					if int(e.tick) > 0 and (first_ship_tick < 0 or int(e.tick) < first_ship_tick):
						first_ship_tick = int(e.tick)
						first_ship_rom = int(e.rom)
				"shipwrecked":
					counts.shipwrecked += 1
					wreck_deaths += int(e.get("died", 0))
				"voyage":
					var kind := str(e.get("kind", ""))
					if voyages.has(kind):
						voyages[kind] += 1
				"honor":
					var hk := str(e.get("kind", "other"))
					if not honor.has(hk):
						hk = "other"
					honor[hk] += int(e.amount)
				"family":
					var fk := str(e.get("kind", ""))
					if not family.has(fk):
						family[fk] = 0
					family[fk] += 1
				"starvation":
					starvation += 1
				"build_refused":
					var rk := str(e.get("reason", ""))
					if refusals.has(rk):
						refusals[rk] += 1
		var food_min := SettlementEconomy.food_in(row.resources)
		var min_resources := {}
		var use_sum := 0.0
		var use_n := 0
		for s in stats:
			var sample: Dictionary = s.players[i]
			food_min = mini(food_min, SettlementEconomy.food_in(sample.resources))
			for rid in sample.resources:
				var amount := int(sample.resources[rid])
				min_resources[rid] = amount if not min_resources.has(rid) else mini(int(min_resources[rid]), amount)
			var rowers := int(sample.rowers)
			if rowers > 0:
				use_sum += float(sample.crew_aboard) / float(rowers)
				use_n += 1
		var stored: Dictionary = _months.get(pid, {"fish": 0, "trade": 0, "explore": 0, "return": 0})
		var months := stored.duplicate()
		var founder := GameState.get_player(pid)
		var founded_tick := -1
		var rejections := {}
		if founder:
			founded_tick = founder.founded_tick
			rejections = founder.founding_rejections.duplicate()
		out.append({
			"player": pid,
			"name": row.name,
			"people_start": first.players[i].people,
			"people_end": row.people,
			"people_min": min_people,
			"families_end": row.population,
			"families_lost": counts.families_lost,
			"families_gained": counts.families_gained,
			"marriages": int(family.marriage),
			"births": int(family.birth),
			"deaths": int(family.death),
			"starvation": starvation,
			"wreck_deaths": wreck_deaths,
			"ships_built": counts.ship_built,
			"ships_wrecked": counts.shipwrecked,
			"ships_end": row.ships,
			"ships_at_sea": row.ships_at_sea,
			"first_ship_tick": first_ship_tick,
			"first_ship_rom": first_ship_rom,
			"max_rom": max_rom,
			"fleet_roms": row.ship_roms,
			"voyages": voyages,
			"voyage_months": months,
			"crew_aboard_end": row.crew_aboard,
			"crew_seats_end": row.crew_seats,
			"rowers_end": row.rowers,
			"crew_use_end": float(row.crew_aboard) / float(row.rowers) if int(row.rowers) > 0 else 0.0,
			"crew_use_mean": use_sum / float(use_n) if use_n > 0 else 0.0,
			"build_refusals": refusals,
			"honor": honor,
			"explored_tiles": row.explored_tiles,
			"contacts": row.contacts,
			"first_contact_tick": row.first_contact_tick,
			"food_min": food_min,
			"food_end": SettlementEconomy.food_in(row.resources),
			"resources_end": row.resources,
			"resources_min": min_resources,
			"resources_max": max_resources,
			"founded_tick": founded_tick,
			"founding_rejections": rejections,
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
	var data := {"player": _owner_id(unit), "ship": unit.name, "rom": unit.rom}
	if not _pending_crew.is_empty():
		data["died"] = int(_pending_crew.get("died", 0))
		data["survived"] = int(_pending_crew.get("survived", 0))
		_pending_crew = {}
	_event("shipwrecked", data)


func _on_game_over(reason: String) -> void:
	if game_over_reason.is_empty():
		game_over_reason = "tick %d: %s" % [GameState.tick_count, reason]
	_event("game_over", {"reason": reason})


func _on_log(text: String) -> void:
	var line := text.strip_edges()
	_event("log", {"text": line})
	_classify_log(line)


## A ship that set out this tick. Kind is the departure, not a later change of course.
func _record_departures() -> void:
	var tick := GameState.tick_count
	for unit in GameState.ships:
		if unit.is_outside or unit.docked or unit.launched_tick != tick:
			continue
		_event("voyage", {
			"player": _owner_id(unit),
			"ship": unit.name,
			"rom": unit.rom,
			"task": unit.task,
			"kind": _departure_kind(unit),
			"fresh": unit.built_tick == tick,
		})


## One ship-month per ship that is away from home. Explore is a trade ship with a frontier target.
func _record_voyage_months() -> void:
	for unit in GameState.ships:
		if unit.is_outside or unit.docked:
			continue
		_add_month(_owner_id(unit), _activity_kind(unit))


func _departure_kind(unit: ShipUnit) -> String:
	if unit.task == ShipUnit.TASK_FISH:
		return "fish"
	if unit.target_player_index >= 0 and unit.target_player_index != unit.home_player_index:
		return "trade"
	return "explore"


func _activity_kind(unit: ShipUnit) -> String:
	if unit.returning:
		return "return"
	if unit.task == ShipUnit.TASK_FISH:
		return "fish"
	if unit.explore_target != Vector2i(-1, -1):
		return "explore"
	if unit.target_player_index >= 0 and unit.target_player_index != unit.home_player_index:
		return "trade"
	return "explore"


func _add_month(pid: String, kind: String) -> void:
	if not _months.has(pid):
		_months[pid] = {"fish": 0, "trade": 0, "explore": 0, "return": 0}
	var row: Dictionary = _months[pid]
	row[kind] = int(row.get(kind, 0)) + 1


## Structured measurements taken from log lines the engine already writes. The lines themselves stay.
func _classify_log(line: String) -> void:
	if "[Ære]" in line:
		_classify_honor(line)
	elif "[Familie]" in line:
		_classify_family(line)
	elif "[Sult]" in line:
		_event("starvation", {"player": _id_for_name(_quoted(line))})
	elif "[VenterPåRessurser]" in line:
		_event("build_refused", {"player": _id_for_name(_quoted(line)), "reason": "resources"})
	elif "[VenterPåMannskap]" in line:
		_event("build_refused", {"player": _id_for_name(_quoted(line)), "reason": "crew"})
	elif "Ingen ledig vannflise" in line:
		var marker := "boplass "
		var at := line.find(marker)
		var idx := _leading_int(line.substr(at + marker.length())) if at >= 0 else -1
		_event("build_refused", {"player": GameState.get_player_id_at_index(idx), "reason": "berth"})
	elif "[Forlis]" in line and "omkom" in line:
		var body := line.substr(line.find("[Forlis]") + 8).strip_edges()
		var comma := body.find(",")
		var survived := _leading_int(body.substr(comma + 1)) if comma >= 0 else 0
		_pending_crew = {"died": _leading_int(body), "survived": survived}


func _classify_honor(line: String) -> void:
	var rest := line.substr(line.find("[Ære]") + 5).strip_edges()
	var plus := rest.find("+")
	if plus < 0:
		return
	var pid := rest.substr(0, plus).strip_edges()
	var amount := _leading_int(rest.substr(plus + 1))
	var open := rest.find("(")
	var comma := rest.find(",")
	var source := ""
	if open >= 0 and comma > open:
		source = rest.substr(open + 1, comma - open - 1)
	var kind := "other"
	if source == "første kontakt":
		kind = "contact"
	elif amount == 1:
		kind = "fish"
	elif amount == 2:
		kind = "discovery"
	elif amount == 3:
		kind = "trade"
	_event("honor", {"player": pid, "amount": amount, "source": source, "kind": kind})


func _classify_family(line: String) -> void:
	var payload := line.substr(line.find("[Familie]") + 9).strip_edges()
	var parsed = JSON.parse_string(payload)
	if parsed is not Dictionary:
		return
	_event("family", {
		"player": str(parsed.get("home_id", "")),
		"kind": str(parsed.get("type", "")),
		"person_id": str(parsed.get("person_id", "")),
	})


## First integer in the text. Godot's int() joins every digit in the string, so "3 ... 4" would become 34.
static func _leading_int(text: String) -> int:
	var digits := ""
	var started := false
	for i in text.length():
		var ch := text.substr(i, 1)
		if ch >= "0" and ch <= "9":
			digits += ch
			started = true
		elif started:
			break
		elif ch != "+" and ch != " ":
			break
	return digits.to_int() if started else 0


func _quoted(text: String) -> String:
	var a := text.find("'")
	if a < 0:
		return ""
	var b := text.find("'", a + 1)
	if b < 0:
		return ""
	return text.substr(a + 1, b - a - 1)


func _id_for_name(display_name: String) -> String:
	if display_name.is_empty():
		return ""
	for i in GameSession.players.size():
		var pid := GameState.get_player_id_at_index(i)
		var player := GameState.get_player(pid)
		if player and player.display_name == display_name:
			return pid
	return ""


static func _first_contact_tick(knowledge: ExplorationKnowledge) -> int:
	var first := -1
	for record in knowledge.known_contacts().values():
		var tick: int = record.first_contact_tick
		if first < 0 or tick < first:
			first = tick
	return first
