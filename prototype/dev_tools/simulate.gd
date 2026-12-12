extends Node
## Console mode: plays AI-only games without graphics (GameSimulation) and prints a table per year.
## Usage (tools/simulate.sh wraps this):
##   godot --headless --path prototype res://dev_tools/simulate.tscn -- --seed 42 --turns 200
## Options:
##   --seed N[,N...]  world seed(s); several seeds print a summary per seed (default: random)
##   --turns N        turns per game (default 240, one turn per month = 12 per year)
##   --grid N         grid size (default WorldGrid.DEFAULT_GRID_SIZE)
##   --players N      AI settlements (default grid / 10 - 1; fewer if the map has no room)
##   --csv PATH       write one row per player and turn to PATH (seed is added to the name for several seeds)
##   --events PATH    write events and a summary per settlement as JSON lines (GameSimulation.write_jsonl)
##   --log            echo the observer log (every AI action) to the console
## Exit code 1 when an engine rule was broken (GameSimulation.violations) in any game.

const STALL_TURNS := 5 * TurnClock.TICKS_PER_YEAR
const RESOURCE_COLUMNS: Array[String] = ["crops", "lumber", "planks", "iron", "cloth", "ship_parts", "honor"]

var _seeds: Array[int] = []
var _turns: int = 240
var _grid: int = 0
var _players: int = 0
var _csv_path: String = ""
var _events_path: String = ""


func _ready() -> void:
	if not _parse_args(OS.get_cmdline_user_args()):
		get_tree().quit(2)
		return
	if "--log" in OS.get_cmdline_user_args():
		ObserverLog.message_logged.connect(func(text: String): print(text))
	var failed := false
	var totals: Array[Dictionary] = []
	for world_seed in _seeds:
		var sim := GameSimulation.new()
		var t0 := Time.get_ticks_msec()
		sim.start(self, world_seed, _grid, _players)
		_print_header(sim)
		var year: int = sim.stats[0].year
		for t in _turns:
			sim.step()
			var s: Dictionary = sim.stats.back()
			if s.year != year:
				_print_row(sim.stats[sim.stats.size() - 2])
				year = s.year
		_print_row(sim.stats.back())
		var ms := Time.get_ticks_msec() - t0
		_print_footer(sim, ms)
		_print_settlements(sim)
		if not _csv_path.is_empty():
			_write_csv(sim, _per_seed(_csv_path, world_seed))
		if not _events_path.is_empty():
			var events_file := _per_seed(_events_path, world_seed)
			if sim.write_jsonl(events_file) == OK:
				print("   Events: %s (%d)" % [events_file, sim.events.size()])
			else:
				printerr("Could not write %s" % events_file)
		totals.append(_summary(sim, ms))
		failed = failed or not sim.violations.is_empty()
		sim.finish()
		await get_tree().process_frame
	if _seeds.size() > 1:
		_print_summary(totals)
	get_tree().quit(1 if failed else 0)


func _parse_args(args: PackedStringArray) -> bool:
	var i := 0
	while i < args.size():
		var a: String = args[i]
		var v: String = args[i + 1] if i + 1 < args.size() else ""
		match a:
			"--seed":
				for part in v.split(",", false):
					_seeds.append(int(part))
				i += 1
			"--turns":
				_turns = maxi(1, int(v))
				i += 1
			"--grid":
				_grid = int(v)
				i += 1
			"--players":
				_players = maxi(1, int(v))
				i += 1
			"--events":
				_events_path = v
				i += 1
			"--csv":
				_csv_path = v
				i += 1
			"--log":
				pass
			_:
				printerr("Unknown option %s (see res://dev_tools/simulate.gd)" % a)
				return false
		i += 1
	if _seeds.is_empty():
		randomize()
		_seeds.append(randi_range(1, 999999))
	return true


func _print_header(sim: GameSimulation) -> void:
	print("")
	print("== Seed %d · %dx%d · %d players · %d turns" % [sim.world_seed, sim.grid.grid_size, sim.grid.grid_size,
		GameSession.players.size(), _turns])
	var names: Array[String] = []
	for row in sim.stats[0].players:
		names.append("%s=%s" % [row.id, row.name])
	print("   " + ", ".join(names))
	var cols := "%4s %5s %5s %5s %5s %6s" % ["year", "ships", "frem", "built", "wreck", "cargo"]
	for row in sim.stats[0].players:
		cols += " | %-6s %3s %3s" % [row.id, "pop", "shp"]
		for rid in RESOURCE_COLUMNS:
			cols += " %5s" % rid.substr(0, 5)
	print(cols)


func _print_row(s: Dictionary) -> void:
	var line := "%4d %5d %5d %5d %5d %6d" % [s.year, s.ships, s.outside_ships, s.ships_spawned, s.ships_wrecked, s.cargo]
	for row in s.players:
		line += " | %-6s %3d %3d" % ["", row.people, row.ships]
		for rid in RESOURCE_COLUMNS:
			line += " %5d" % int(row.resources.get(rid, 0))
	print(line)


func _print_footer(sim: GameSimulation, ms: int) -> void:
	print("   %d turns in %.1f s (%.0f ms/turn)" % [_turns, ms / 1000.0, float(ms) / _turns])
	if not sim.game_over_reason.is_empty():
		print("   GAME OVER %s" % sim.game_over_reason)
	if sim.violations.is_empty():
		print("   Engine rules: ok")
	else:
		print("   Engine rules broken %d times, first:" % sim.violations.size())
		for v in sim.violations.slice(0, 10):
			print("     " + v)


func _summary(sim: GameSimulation, ms: int) -> Dictionary:
	var last: Dictionary = sim.stats.back()
	var people := 0
	for row in last.players:
		people += row.people
	return {"seed": sim.world_seed, "year": last.year, "people": people, "ships": last.ships,
		"built": sim.ships_spawned, "wrecked": sim.ships_wrecked, "violations": sim.violations.size(),
		"game_over": not sim.game_over_reason.is_empty(), "ms": ms}


func _print_summary(totals: Array[Dictionary]) -> void:
	print("")
	print("== Summary")
	print("%8s %4s %6s %5s %5s %5s %5s %4s %7s" % ["seed", "year", "people", "ships", "built", "wreck", "rules", "over", "time"])
	for t in totals:
		print("%8d %4d %6d %5d %5d %5d %5d %4s %6.1fs" % [t.seed, t.year, t.people, t.ships, t.built, t.wrecked,
			t.violations, "yes" if t.game_over else "-", t.ms / 1000.0])


## One line per settlement over the whole game; STILLE = nothing changed in the last STALL_TURNS turns.
func _print_settlements(sim: GameSimulation) -> void:
	var stalled := sim.stalled_players(STALL_TURNS)
	var fmt := "   %-6s %-10s %-16s %-12s %-12s %6s %6s %8s %7s %s"
	print(fmt % ["", "", "folk (min)", "familier", "skip bygd/nå", "forlis", "kart", "kontakt", "første", ""])
	for row in sim.summary():
		print(fmt % [row.player, row.name.substr(0, 10),
			"%d→%d (%d)" % [row.people_start, row.people_end, row.people_min],
			"%d (-%d +%d)" % [row.families_end, row.families_lost, row.families_gained],
			"%d/%d" % [row.ships_built, row.ships_end], row.ships_wrecked, row.explored_tiles, row.contacts,
			"-" if row.first_contact_tick < 0 else "t%d" % row.first_contact_tick,
			"STILLE" if row.player in stalled else ""])
		var voyages: Dictionary = row.voyages
		var months: Dictionary = row.voyage_months
		var honor: Dictionary = row.honor
		var refused: Dictionary = row.build_refusals
		var roms: Array = row.fleet_roms
		var rom_parts: PackedStringArray = PackedStringArray()
		for rom in roms:
			rom_parts.append(str(rom))
		var rom_text := ",".join(rom_parts)
		print("      første %s rom %d  maks %d  flåte %s  sjø %d  roere %d/%d (snitt %.0f%%)" % [
			"-" if int(row.first_ship_tick) < 0 else "t%d" % int(row.first_ship_tick),
			int(row.first_ship_rom), int(row.max_rom), rom_text if not rom_text.is_empty() else "-",
			int(row.ships_at_sea), int(row.crew_aboard_end), int(row.rowers_end),
			float(row.crew_use_mean) * 100.0])
		print("      ferder f%d/h%d/u%d  måneder f%d/h%d/u%d/hjem%d  ære f%d/o%d/h%d/k%d  ekt %d fød %d død %d  sult %d  forlisdød %d  avslag %d/%d/%d  mat %d→%d" % [
			int(voyages.fish), int(voyages.trade), int(voyages.explore),
			int(months.fish), int(months.trade), int(months.explore), int(months.get("return", 0)),
			int(honor.fish), int(honor.discovery), int(honor.trade), int(honor.contact),
			int(row.marriages), int(row.births), int(row.deaths), int(row.starvation), int(row.wreck_deaths),
			int(refused.resources), int(refused.crew), int(refused.berth),
			int(row.food_min), int(row.food_end)])
		var refused_sites: Dictionary = row.founding_rejections
		var refusal_parts: PackedStringArray = PackedStringArray()
		for reason in refused_sites:
			refusal_parts.append("%s:%d" % [reason, int(refused_sites[reason])])
		print("      grunnlagt %s  avvist %s" % [
			"sjø" if int(row.founded_tick) < 0 else "t%d" % int(row.founded_tick),
			"-" if refusal_parts.is_empty() else ", ".join(refusal_parts)])


func _per_seed(path: String, world_seed: int) -> String:
	if _seeds.size() == 1:
		return path
	return "%s_%d.%s" % [path.get_basename(), world_seed, path.get_extension()]


func _write_csv(sim: GameSimulation, path: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		printerr("Could not write %s" % path)
		return
	var rids: Array[String] = []
	for r in Resources.get_all():
		rids.append(r.id)
	var header: Array[String] = ["seed", "tick", "year", "season", "ships", "outside_ships", "cargo", "ships_spawned",
		"ships_wrecked", "player", "population", "families", "people", "player_ships", "ships_at_sea",
		"crew_aboard", "crew_seats", "rowers", "explored_tiles", "known_settlements", "contacts", "first_contact_tick"]
	for rid in rids:
		header.append(rid)
	f.store_line(",".join(header))
	for s in sim.stats:
		for row in s.players:
			var cells: Array[String] = [str(sim.world_seed), str(s.tick), str(s.year), str(s.season), str(s.ships),
				str(s.outside_ships), str(s.cargo), str(s.ships_spawned), str(s.ships_wrecked), row.id,
				str(row.population), str(row.families), str(row.people), str(row.ships), str(row.ships_at_sea),
				str(row.crew_aboard), str(row.crew_seats), str(row.rowers),
				str(row.explored_tiles), str(row.known_settlements), str(row.contacts), str(row.first_contact_tick)]
			for rid in rids:
				cells.append(str(int(row.resources.get(rid, 0))))
			f.store_line(",".join(cells))
	print("   CSV: %s" % path)
