extends "res://tests/test_suite.gd"
## #218: stable A/B paint identity for societies.


func _run_tests() -> void:
	_test_pair_differs_and_stable()
	_test_assign_and_ensure_legacy()
	_test_ship_look_uses_ab()
	_test_building_paint_overrides()


func _test_pair_differs_and_stable() -> void:
	var a := PlayerPaintIdentity.pair_for("ai_0", 3)
	var b := PlayerPaintIdentity.pair_for("ai_0", 3)
	check_eq(a, b, "same id+index yields the same pair")
	check(a.x != a.y, "A differs from B")
	check(a.x >= 0 and a.x < ShipLook.PAINT_COLOR_COUNT, "A in palette")
	check(a.y >= 0 and a.y < ShipLook.PAINT_COLOR_COUNT, "B in palette")
	var other := PlayerPaintIdentity.pair_for("ai_1", 3)
	check_eq(PlayerPaintIdentity.pair_for("ai_1", 3), other, "neighbor pair is stable")


func _test_assign_and_ensure_legacy() -> void:
	var player := Player.new("human", true, "Spiller", 5)
	PlayerPaintIdentity.assign_new(player)
	check_eq(player.paint_color_a, 5 % ShipLook.PAINT_COLOR_COUNT, "A follows color_index")
	check(player.paint_color_a != player.paint_color_b, "new profile has distinct B")
	check_eq(player.top_strake_color, player.paint_color_a, "legacy top strake follows A")
	check_eq(player.stem_ornament_color, player.paint_color_b, "legacy stem follows B")
	var old := Player.new("ai_2", false, "Nabo", 1)
	old.top_strake_color = 4
	old.stem_ornament_color = 7
	PlayerPaintIdentity.ensure(old)
	check_eq(old.paint_color_a, 4, "legacy save maps top strake to A")
	check_eq(old.paint_color_b, 7, "legacy save maps stem to B")
	var dict := old.to_dict()
	check_eq(int(dict.paint_color_a), 4, "to_dict keeps A")
	var loaded := Player.from_session_dict(dict)
	check_eq(loaded.paint_color_a, 4, "from_session_dict restores A")
	check_eq(loaded.paint_color_b, 7, "from_session_dict restores B")


func _test_ship_look_uses_ab() -> void:
	var grid := WorldGrid.new()
	add_child(grid)
	GameSession.create_ai_only_session(grid, 4)
	var owner: Player = GameSession.players[0]
	PlayerPaintIdentity.assign_new(owner)
	GameState.players.rebuild_from_session()
	var look: ShipLook = GameState.fleet_service.make_ship_look(0, {})
	check_eq(look.top_strake_color, owner.paint_color_a, "new ship top strake is A")
	check_eq(look.stem_ornament_color, owner.paint_color_b, "new ship stem is B")
	check_eq(look.flag_color, owner.paint_color_b, "flag prefers B")
	var overridden: ShipLook = GameState.fleet_service.make_ship_look(0, {
		"top_strake": 2, "stem_ornament": 9, "flag": 9
	})
	check_eq(overridden.top_strake_color, 2, "naust override wins for top strake")
	check_eq(overridden.stem_ornament_color, 9, "naust override wins for stem")
	GameSession.clear_tile_world()
	grid.free()


func _test_building_paint_overrides() -> void:
	var player := Player.new("ai_3", false, "Gard", 2)
	PlayerPaintIdentity.assign_new(player)
	var ov: Dictionary = BuildingPaint.overrides_for(player, 11)
	check(ov.has("board_color"), "buildings get board_color from A")
	check(ov.has("trim_color"), "buildings get trim_color from B")
	check(ov.board_color is Color, "board_color is a Color")
	var plan := SettlementWorkView.building_plan(0, player)
	var house_ov := {}
	for item in plan:
		if item.workplace == SettlementWorkView.LONGHOUSE_WORKPLACE:
			house_ov = item.get("overrides", {})
	check(house_ov.has("board_color"), "langhus plan carries paint overrides")
	check(house_ov.has("length"), "langhus length override remains")
