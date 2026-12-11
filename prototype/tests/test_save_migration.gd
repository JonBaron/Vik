extends "res://tests/test_suite.gd"


func _run_tests() -> void:
	var v1 := {"version": 1, "game_state": {
		"tick_count": 16, "season": 0,
		"fleet": [{"built_tick": 8, "launched_tick": -1, "port_turns": 2, "rom": 4, "event": {"tick": 4}}],
		"family_states": {"ai_0": {"families": [{"members": [{"birth_tick": 0, "death_tick": -1, "return_home_tick": 18}]}]}},
		"exploration": {"ai_0": {"settlements": {"ai_1": {"x": 3, "y": 5, "first_seen_tick": 6}}}},
	}}
	var out := SaveSystem.migrate(v1)
	var gs: Dictionary = out.game_state
	check_eq(int(out.version), SaveSystem.SAVE_VERSION, "migrated save gets the current version")
	check_eq(int(gs.tick_count), 24, "two years of 8 turns are two years of 12")
	var ship: Dictionary = gs.fleet[0]
	check_eq(int(ship.built_tick), 12, "ship keeps its age in years")
	check_eq(int(ship.launched_tick), -1, "unset ticks stay unset")
	check_eq(int(ship.port_turns), 3, "turn counts are scaled")
	check_eq(int(ship.rom), 4, "other numbers are untouched")
	check_eq(int(ship.event.tick), 6, "nested event tick is scaled")
	var person: Dictionary = gs.family_states.ai_0.families[0].members[0]
	check_eq(int(person.return_home_tick), 27, "person timers are scaled")
	check_eq(int(person.death_tick), -1, "alive stays alive")
	check_eq(int(gs.exploration.ai_0.settlements.ai_1.first_seen_tick), 9, "exploration ticks are scaled")
	check_eq(int(gs.exploration.ai_0.settlements.ai_1.x), 3, "positions are untouched")
	check_eq(int(v1.game_state.tick_count), 16, "input is not modified")
	var v2 := {"version": SaveSystem.SAVE_VERSION, "game_state": {"tick_count": 16}}
	check_eq(int(SaveSystem.migrate(v2).game_state.tick_count), 16, "current saves load unchanged")
