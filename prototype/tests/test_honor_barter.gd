extends "res://tests/test_suite.gd"

func _run_tests() -> void:
	for start_id in GameState.players.ids():
		check_eq(GameState.get_player(start_id).get_resource("honor"), 0, "a new settlement starts without honor")
	var unit := ShipUnit.new(1, "Fisk", 1)
	unit.task = ShipUnit.TASK_FISH
	check_eq(unit.complete_voyage_honor(), 0, "empty voyage earns nothing")
	unit.voyage_honor_paid = false
	unit.fished_turns = 1
	unit.add_cargo("fish", 2)
	check_eq(unit.complete_voyage_honor(), 1, "landed fish earns one honor")
	check_eq(unit.complete_voyage_honor(), 0, "no double reward")
	var restored := ShipUnit.from_dict(unit.to_dict())
	check_eq(restored.complete_voyage_honor(), 0, "paid marker survives save")
	unit.voyage_honor_paid = false
	unit.voyage_discovered = true
	check_eq(unit.complete_voyage_honor(), 2, "discovery outranks fishing")
	unit.voyage_honor_paid = false
	unit.voyage_traded = true
	check_eq(unit.complete_voyage_honor(), 3, "trade outranks discovery")
	check_eq(unit.add_cargo("honor", 5), 0, "prestige cannot be loaded")
	check(not ResourceValues.is_tradeable("honor"), "honor is not goods")
	check(not ResourceValues.is_tradeable("fish"), "food not traded")
	check(ResourceValues.is_tradeable("iron"), "iron is goods")
	var values := {"honor": 100.0}
	check(AiSlotPlanner.pick_slot_for_idle({}, ["SlotFarmer"], {}, values) != "SlotJarl", "AI cannot produce honor")
	var pid: String = GameState.players.ids()[0]
	var p: Player = GameState.get_player(pid)
	var saved: Dictionary = p.resources.duplicate()
	p.resources = {"iron": 8, "honor": 7}
	var visitor := ShipUnit.new(2, "Handel", 1)
	visitor.add_cargo("wool", 6)
	visitor.event = {"type": "Trade", "target_player_id": pid, "data": {"cargo_resource": "wool", "cargo_amount": 4, "want_resource": "iron", "want_amount": 2}}
	Events.apply_event_choice(visitor, "yes", pid)
	check_eq(p.get_resource("wool"), 4, "receives actual cargo")
	check_eq(p.get_resource("iron"), 6, "gives actual goods")
	check_eq(int(visitor.cargo.get("wool", 0)), 2, "remaining cargo preserved")
	check_eq(int(visitor.cargo.get("iron", 0)), 2, "ship receives goods")
	check(visitor.voyage_traded, "trade recorded")
	Events.apply_event_choice(visitor, "yes", pid)
	check_eq(p.get_resource("wool"), 4, "duplicate event does not transfer")
	visitor.event_resolved = false
	visitor.event.data.cargo_amount = 99
	Events.apply_event_choice(visitor, "yes", pid)
	check_eq(p.get_resource("wool"), 4, "invalid offer creates no goods")
	check_eq(p.get_resource("honor"), 7, "barter does not spend honor")
	p.resources = saved
	var outsider := ShipUnit.new(3, "Fremmed", 2)
	outsider.is_outside = true
	outsider.voyage_traded = true
	check_eq(outsider.complete_voyage_honor(), 0, "a foreign ship earns no homecoming honor")
	var ashore := ShipUnit.new(4, "Hjemme", 1)
	ashore.docked = true
	ashore.voyage_traded = true
	check_eq(ashore.complete_voyage_honor(), 0, "a ship already home earns nothing")
	check_eq(GameState.economy.slot_production(pid, "SlotJarl"), 0, "the high seat produces no honor")
	check(not GameState.economy.set_slot_active(pid, "SlotJarl", true), "the high seat cannot be staffed")
	var home := pid
	var home_p: Player = p
	var home_index := -1
	for i in GameSession.players.size():
		var session_player: Player = GameSession.players[i]
		if session_player and session_player.id == home:
			home_index = i
			break
	if home_index < 0:
		GameSession.players.append(home_p)
		home_index = GameSession.players.size() - 1
	var honor_before: int = home_p.get_resource("honor")
	var fish_before: int = home_p.get_resource("fish")
	var fisher := ShipUnit.new(5, "Garn", 1)
	fisher.home_player_index = home_index
	fisher.task = ShipUnit.TASK_FISH
	fisher.fished_turns = 2
	fisher.add_cargo("fish", 3)
	GameState.trade.unload_cargo(fisher)
	check_eq(home_p.get_resource("honor"), honor_before + 1, "unloading a catch pays one honor")
	check_eq(home_p.get_resource("fish"), fish_before + 3, "the catch is landed")
	var fish_after: int = home_p.get_resource("fish")
	GameState.trade.unload_cargo(fisher)
	check_eq(home_p.get_resource("honor"), honor_before + 1, "a second unloading pays nothing")
	check_eq(home_p.get_resource("fish"), fish_after, "cargo is not duplicated")
	home_p.resources["honor"] = 9
	home_p.resources["iron"] = 4
	var raider := ShipUnit.new(6, "Herjing", 2)
	raider.event = {"type": "Raiders", "target_player_id": home, "data": {}}
	Events.apply_event_choice(raider, "yes", home)
	check_eq(home_p.get_resource("honor"), 9, "a raid cannot take honor")
	check(int(raider.cargo.get("honor", 0)) == 0, "honor never becomes loot")
	var pop_before: int = home_p.langhus_population
	var seeker := ShipUnit.new(7, "Leidang", 1)
	seeker.event = {"type": "WorkSeekers", "target_player_id": home, "data": {"resources": [{"id": "honor", "amount": 3}]}}
	Events.apply_event_choice(seeker, "yes", home)
	check_eq(home_p.get_resource("honor"), 9, "settlers cannot be paid in honor")
	check_eq(home_p.langhus_population, pop_before, "an honor demand does not add a settler")
	var payer := ShipUnit.new(8, "Mynt", 1)
	payer.add_cargo("wool", 3)
	payer.event = {"type": "Trade", "target_player_id": home, "data": {"cargo_resource": "wool", "cargo_amount": 2, "want_resource": "honor", "want_amount": 2}}
	Events.apply_event_choice(payer, "yes", home)
	check_eq(home_p.get_resource("honor"), 9, "honor is not a payment")
	check_eq(int(payer.cargo.get("wool", 0)), 3, "a refused trade leaves the cargo")
	var other_id := "ai_honor_host"
	var other_p: Player = GameState.get_player(other_id)
	if other_p == null:
		other_p = Player.new(other_id, false, "Nabo", 1)
		other_p.init_resources(["iron", "wool", "honor"])
		GameState.players._players[other_id] = other_p
	if other_p != null:
		var my_iron: int = home_p.get_resource("iron")
		var other_iron: int = other_p.get_resource("iron")
		var other_wool: int = other_p.get_resource("wool")
		other_p.resources["iron"] = other_iron + 3
		var stranger := ShipUnit.new(11, "Feil", 1)
		stranger.add_cargo("wool", 4)
		stranger.event = {"type": "Trade", "target_player_id": other_id, "data": {"cargo_resource": "wool", "cargo_amount": 2, "want_resource": "iron", "want_amount": 1}}
		Events.apply_event_choice(stranger, "yes", home)
		check_eq(home_p.get_resource("iron"), my_iron, "a trade cannot charge a settlement that is not the host")
		check_eq(other_p.get_resource("iron"), other_iron + 2, "the host settlement pays the goods")
		check_eq(other_p.get_resource("wool"), other_wool + 2, "the host settlement receives the cargo")
	var legacy := ShipUnit.from_dict({"id": 9, "name": "Gammel", "rom": 1, "cargo": {"honor": 4, "iron": 2}, "task": "fish", "fished_turns": 3})
	check_eq(int(legacy.cargo.get("honor", 0)), 0, "old honor cargo is discarded")
	check_eq(int(legacy.cargo.get("iron", 0)), 2, "old physical cargo is kept")
	check_eq(legacy.complete_voyage_honor(), 0, "an old voyage is not rewarded again")
	var wreck := ShipUnit.new(10, "Hav", 1)
	wreck.tile_pos = Vector2i(2, 2)
	wreck.home_player_index = home_index
	wreck.voyage_traded = true
	wreck.add_cargo("iron", 2)
	GameState.fleet.add(wreck)
	var honor_at_sea: int = home_p.get_resource("honor")
	check(GameState.wreck_ship(wreck), "an exposed ship can be wrecked")
	check_eq(home_p.get_resource("honor"), honor_at_sea, "a wreck pays no homecoming honor")
	check_eq(wreck.cargo.size(), 0, "a wreck loses its cargo")
	check(GameState.fleet.get_ship(10) == null, "a wrecked ship leaves the fleet")
	var expected_honor := {}
	var n := 1
	for sid in GameState.players.ids():
		GameState.get_player(sid).resources["honor"] = n * 3
		expected_honor[sid] = n * 3
		n += 1
	var saved_state: Dictionary = SaveSystem._serialize_game_state()
	for sid in expected_honor:
		GameState.get_player(sid).resources["honor"] = 0
	GameState.apply_loaded_state(saved_state)
	for sid in expected_honor:
		check_eq(GameState.get_player(sid).get_resource("honor"), expected_honor[sid], "every settlement keeps its honor")
	var old_save: Dictionary = saved_state.duplicate(true)
	old_save.erase("settlement_honor")
	old_save["resources"]["honor"] = 40
	GameState.apply_loaded_state(old_save)
	for sid in GameState.players.ids():
		check_eq(GameState.get_player(sid).get_resource("honor"), 0, "a save without settlement honor starts over at zero")
