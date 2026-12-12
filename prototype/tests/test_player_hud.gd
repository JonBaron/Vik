extends "res://tests/test_suite.gd"
## #150: the readout follows the knowledge perspective. Honor is status, goods come from the registry.


func _run_tests() -> void:
	_calendar()
	_observer_hides_settlements()
	_registry_goods_include_zeroes()
	await _perspectives()
	await _human_perspective()


func _calendar() -> void:
	check_eq(WorldHudController.calendar_line(0), "Mars (vår) – år 1 | Tur 0", "the game starts in March of year 1")
	check_eq(WorldHudController.calendar_line(12), "Mars (vår) – år 2 | Tur 12", "twelve turns is the next March")
	check(WorldHudController.calendar_line(5).contains("August"), "month and season stay on the engine clock")
	check(WorldHudController.calendar_line(5).contains("Tur 5"), "the turn is the engine tick")


func _observer_hides_settlements() -> void:
	check_eq(WorldHudController.status_text(""), "Observer", "the observer is named")
	check(not WorldHudController.status_text("").contains("Folk"), "the observer shows no population")
	check(not WorldHudController.status_text("").contains("Ære"), "the observer shows no honor")
	check_eq(WorldHudController.status_text("missing-player"), "Observer", "an unknown id does not fall back to another player")


func _registry_goods_include_zeroes() -> void:
	var owner := Player.new("hud_goods", false, "Eirik")
	for resource in Resources.get_all():
		owner.resources[resource.id] = 0
	owner.resources[ResourceConstants.Id.HONOR] = 12
	owner.resources[ResourceConstants.Id.FISH] = 0
	owner.resources[ResourceConstants.Id.LUMBER] = 4
	owner.langhus_population = 1
	var house := Family.new()
	house.family_id = "hud_goods:1"
	owner.families.append(house)
	house.add_person(0, "female", owner.id)
	house.add_person(0, "male", owner.id)
	var dead := house.add_person(0, "male", owner.id)
	dead.death_tick = 1
	GameState.players._players[owner.id] = owner
	GameSession.players = [owner]
	var text := WorldHudController.status_text(owner.id)
	check(text.begins_with("Spiller 1 – Eirik"), "the line names the player")
	check(text.contains("Folk: 2"), "living people are counted")
	check(text.contains("Familier: 1"), "the household is counted")
	check(text.contains("Ære: 12"), "honor is shown as status")
	var goods := text.split("\n", false, 1)[1] if text.contains("\n") else ""
	check(not goods.contains("Ære"), "honor is not listed among the goods")
	for resource in Resources.get_all():
		if resource.category == ResourceConstants.Category.PRESTIGE:
			continue
		check(goods.contains("%s: %d" % [resource.name, owner.get_resource(resource.id)]), "the registry good %s is shown" % resource.name)
	check(text.contains("Fisk: 0"), "a zero holding is shown")
	check(text.contains("Tømmer: 4"), "a stocked good is shown")
	GameState.players._players.erase(owner.id)
	GameSession.players = []


func _perspectives() -> void:
	GameSession.pending_action = "ai_only_game"
	var world: Node = load("res://game_rendering/world/world.tscn").instantiate()
	add_child(world)
	for _i in 60:
		await get_tree().process_frame
	var hud = world.get("_hud")
	if hud and not hud.is_paused():
		hud.toggle_pause()
	var view: ExplorationPerspective = world.get("_exploration_view")
	check(GameSession.players.size() >= 3, "the world has at least three players")
	for n in range(3):
		GameState.get_player(GameSession.players[n].id).resources[ResourceConstants.Id.HONOR] = 100 + n * 17
	world.call("_on_perspective_selected", 1)
	var first := str(world.get_node("UI/ResourcesInfo").text)
	check(first.contains(GameSession.players[0].display_name), "the picker shows the first player")
	check(first.contains("Ære: 100"), "the first player's honor is shown")
	check(str(world.get_node("UI/TurnInfo").text).begins_with("Mars (vår)"), "the calendar is at the top")
	world.call("_on_perspective_selected", 2)
	check(hud.is_paused(), "perspective changes while paused")
	var second := str(world.get_node("UI/ResourcesInfo").text)
	check(second.contains("Ære: 117"), "the second player replaces the first")
	check(not second.contains("Ære: 100"), "the first player's honor is gone")
	world.call("_on_perspective_selected", 3)
	check(str(world.get_node("UI/ResourcesInfo").text).contains("Ære: 134"), "the third player is shown")
	var ship_index := _ship_index(world, 0)
	if ship_index >= 0:
		world.call("_on_ship_hotkey", ship_index)
		check_eq(view.player_id, GameSession.players[0].id, "the ship key selects that ship's owner")
		check(str(world.get_node("UI/ResourcesInfo").text).contains("Ære: 100"), "the ship key updates the readout")
	world.call("_on_perspective_selected", 0)
	check_eq(view.player_id, "", "observer is selected")
	var observer := str(world.get_node("UI/ResourcesInfo").text)
	check_eq(observer, "Observer", "observer shows no settlement")
	check(not observer.contains("100"), "observer does not leak a player's honor")
	var before := str(world.get_node("UI/TurnInfo").text)
	GameState.advance_turn()
	var after := str(world.get_node("UI/TurnInfo").text)
	check(after.contains("Tur 1"), "a turn advances the calendar")
	check(after != before, "the calendar changes on a turn")
	world.call("_on_perspective_selected", 2)
	var marked := str(world.get_node("UI/ResourcesInfo").text)
	var grid = world.get("world_grid")
	check(SaveSystem.save_game(grid, "hud_test", 0.0, []), "the world saves")
	GameState.get_player(GameSession.players[1].id).resources[ResourceConstants.Id.HONOR] = 1
	SaveSystem.apply_game_state(SaveSystem.load_game("user://saves/hud_test.json"))
	hud.update_resources_info()
	check_eq(str(world.get_node("UI/ResourcesInfo").text), marked, "loading restores the readout")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://saves/hud_test.json"))
	_layout(world)
	world.get_viewport().size = Vector2i(640, 480)
	await get_tree().process_frame
	hud.layout_readouts()
	_layout(world)
	var stats: Label = world.get_node("UI/ResourcesInfo")
	check(stats.get_line_count() >= 2, "a narrow window wraps the stats")
	world.queue_free()
	await get_tree().process_frame


func _human_perspective() -> void:
	GameSession.pending_action = "new_game"
	var world: Node = load("res://game_rendering/world/world.tscn").instantiate()
	add_child(world)
	for _i in 60:
		await get_tree().process_frame
	check(GameSession.has_human_player(), "the human game has a human")
	var human_id := GameState.get_current_human_player_id()
	var text := str(world.get_node("UI/ResourcesInfo").text)
	check(text.contains(GameState.get_player_display_name(human_id)), "the human readout names that player")
	check(not text.begins_with("Observer"), "the human is not shown as the observer")
	var other := ""
	for i in GameSession.players.size():
		var player = GameSession.players[i]
		if player and player.id != human_id:
			other = player.display_name
			GameState.get_player(player.id).resources[ResourceConstants.Id.HONOR] = 909
			break
	world.get("_hud").update_resources_info()
	var again := str(world.get_node("UI/ResourcesInfo").text)
	check(not again.contains("909"), "another settlement's honor stays hidden")
	check(other.is_empty() or not again.contains(other), "another settlement's name stays hidden")
	world.queue_free()
	await get_tree().process_frame


func _layout(world: Node) -> void:
	var stats: Control = world.get_node("UI/ResourcesInfo")
	var turn: Control = world.get_node("UI/TurnInfo")
	var hint: Control = world.get_node("UI/ControlsHint")
	var minimap: Control = world.get_node("UI/Minimap")
	var help: Control = world.get_node("UI/HelpBtn")
	check(not _overlaps(stats, minimap), "stats stay clear of the minimap")
	check(not _overlaps(stats, help), "stats stay clear of the help button")
	check(not _overlaps(turn, minimap), "the calendar stays clear of the minimap")
	check(not _overlaps(hint, minimap), "the help text stays clear of the minimap")
	check(not _overlaps(turn, help), "the calendar stays clear of the help button")
	check(not _overlaps(hint, help), "the help text stays clear of the help button")
	check(stats.mouse_filter == Control.MOUSE_FILTER_IGNORE, "the stats do not take mouse clicks")
	check(turn.anchor_top == 0.0, "the calendar is anchored to the top")
	check(stats.anchor_top == 1.0, "the stats are anchored to the bottom")


func _ship_index(world: Node, owner_index: int) -> int:
	var ships := world.get_tree().get_nodes_in_group("world_ships")
	for i in ships.size():
		var unit := WorldShipPresenter.get_unit_for_node(ships[i])
		if unit != null and unit.home_player_index == owner_index:
			return i
	return -1


func _overlaps(a: Control, b: Control) -> bool:
	return a.get_global_rect().grow(-1.0).intersects(b.get_global_rect())
