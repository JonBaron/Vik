extends "res://tests/test_suite.gd"
## #172: each society has its own log, including before a farm exists.
## A new game and a loaded save each get a new folder. Release writes no text file.
## Run: godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_player_log.gd


func _run_tests() -> void:
	_two_societies()
	_test_isolation_and_cap()
	_test_files_and_sessions()
	_test_release_writes_nothing()


func _two_societies() -> void:
	var seeker := Player.new("human", true, "Aslak", 0)
	seeker.settlement_founded = false
	var neighbor := Player.new("ai_0", false, "Ragnhild", 1)
	neighbor.settlement_founded = false
	GameSession.players = [seeker, neighbor]


func _test_isolation_and_cap() -> void:
	ObserverLog.set_file_writing(false)
	ObserverLog.begin_session()
	var heard: Array[String] = []
	var on_player := func(player_id: String, _text: String) -> void:
		heard.append(player_id)
	ObserverLog.player_message_logged.connect(on_player)
	for i in ObserverLog.MAX_LINES + 5:
		ObserverLog.log_player("human", "soker-%d" % i)
	ObserverLog.log_player("ai_0", "bare-nabo")
	ObserverLog.log("global-diagnostikk")
	var human := ObserverLog.recent("human", ObserverLog.MAX_LINES + 10)
	var neighbor := ObserverLog.recent("ai_0", 10)
	check_eq(human.size(), ObserverLog.MAX_LINES, "player buffer stays capped")
	check(not human[0].contains("soker-0"), "the oldest player line is dropped")
	check(human[human.size() - 1].contains("soker-%d" % (ObserverLog.MAX_LINES + 4)), "the newest player line is kept")
	check(human[0].contains("år ") and human[0].contains("tur "), "a player line carries game time")
	check_eq(neighbor.size(), 1, "the other society has its own buffer")
	check(neighbor[0].contains("bare-nabo") and not neighbor[0].contains("soker-"), "player buffers are not mixed")
	check_eq(ObserverLog.recent("human", 3).size(), 3, "recent respects the limit")
	check(not ObserverLog.recent("human", ObserverLog.MAX_LINES).any(func(line: String) -> bool: return line.contains("global-diagnostikk")), "a global line stays out of the player buffer")
	check(ObserverLog.get_all().contains("global-diagnostikk"), "the global buffer still keeps diagnostics")
	check(ObserverLog.get_all().contains("bare-nabo"), "the existing panel still receives player lines")
	check(heard.has("human") and heard.has("ai_0"), "the per-player signal names the society")
	ObserverLog.player_message_logged.disconnect(on_player)


func _test_files_and_sessions() -> void:
	ObserverLog.set_file_writing(true)
	ObserverLog.begin_session()
	var first := ObserverLog.session_directory()
	var first_human := ObserverLog.player_log_path("human")
	var first_neighbor := ObserverLog.player_log_path("ai_0")
	check(first_human.ends_with("player_1.txt"), "the first society is player_1")
	check(first_neighbor.ends_with("player_2.txt"), "the second society is player_2")
	ObserverLog.log_player("human", "fortsatt-pa-sjoen")
	ObserverLog.log_player("ai_0", "nabo-pa-sjoen")
	ObserverLog.log("ikke-i-spillerfil")
	var human_text := FileAccess.get_file_as_string(first_human)
	var neighbor_text := FileAccess.get_file_as_string(first_neighbor)
	check(human_text.contains("player_id: human"), "the file names the player id")
	check(human_text.contains("name: Aslak"), "the file names the society")
	check(human_text.contains("seed:"), "the file records the world seed")
	check(human_text.contains("fortsatt-pa-sjoen"), "a society without a farm still gets a log")
	check(not human_text.contains("nabo-pa-sjoen"), "the neighbor's line is not in this file")
	check(not human_text.contains("ikke-i-spillerfil"), "a global diagnostic is not copied into the player file")
	check(neighbor_text.contains("nabo-pa-sjoen") and not neighbor_text.contains("fortsatt-pa-sjoen"), "the neighbor file is its own log")
	ObserverLog.begin_session()
	var second := ObserverLog.session_directory()
	check(second != first, "a new game uses a new folder")
	ObserverLog.log_player("human", "nytt-spill")
	check(FileAccess.get_file_as_string(first_human).contains("fortsatt-pa-sjoen"), "the previous file is kept")
	check(not FileAccess.get_file_as_string(first_human).contains("nytt-spill"), "the previous file is not overwritten")
	check(FileAccess.get_file_as_string(ObserverLog.player_log_path("human")).contains("nytt-spill"), "the new file receives the new game")
	ObserverLog.expect_loaded_save("user://saves/eksempel.json")
	GameState.reset_for_new_game()
	var loaded := FileAccess.get_file_as_string(ObserverLog.player_log_path("human"))
	check(ObserverLog.session_directory() != second, "loading starts its own session")
	check(loaded.contains("lastet fra: user://saves/eksempel.json"), "the loaded session names the save")
	check(not loaded.contains("nytt-spill"), "loading does not continue the previous log")


func _test_release_writes_nothing() -> void:
	ObserverLog.set_file_writing(false)
	ObserverLog.begin_session()
	var path := ObserverLog.player_log_path("human")
	ObserverLog.log_player("human", "hemmelig")
	ObserverLog.log("ogsaa-hemmelig")
	check(not path.is_empty(), "the session still has a path in memory")
	check(not FileAccess.file_exists(path), "a release run creates no player file")
	check(not FileAccess.file_exists(ObserverLog.session_directory().path_join("debug.txt")), "a release run creates no debug file")
	check(ObserverLog.recent("human", 5)[0].contains("hemmelig"), "the memory log still works without files")
