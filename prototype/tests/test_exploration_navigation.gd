extends "res://tests/test_suite.gd"

const INVALID := ExplorationNavigation.INVALID


func _run_tests() -> void:
	_test_straight_route()
	_test_route_turns_corners()
	_test_diagonal_route()
	_test_frontier_choice()
	_test_hidden_occupancy()


func _knowledge(water: Array[Vector2i], size: int) -> ExplorationKnowledge:
	var k := ExplorationKnowledge.new()
	var tiles: Array = []
	for pos in water:
		tiles.append([pos.x, pos.y, "coast"])
	k.restore({"tiles": tiles}, size)
	return k


func _row(from_x: int, to_x: int, y: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for x in range(from_x, to_x + 1):
		out.append(Vector2i(x, y))
	return out


func _test_straight_route() -> void:
	var k := _knowledge(_row(2, 14, 5), 40)
	var start := Vector2i(2, 5)
	var a := ExplorationNavigation.plan_route(k, start, [], Vector2i(14, 5), 0, 6.0)
	check_eq(a, [start, Vector2i(8, 5)] as Array[Vector2i], "sails six tiles along a known route")
	var b := ExplorationNavigation.plan_route(k, start, [Vector2i(8, 5)], Vector2i(14, 5), 0, 6.0)
	check_eq(b[-1], Vector2i(7, 5), "stops short of an occupied tile")
	var c := ExplorationNavigation.plan_route(k, start, [Vector2i(5, 5)], Vector2i(7, 5), 0, 6.0)
	check_eq(c[-1], Vector2i(7, 5), "sails past another ship")
	check(ExplorationNavigation.plan_route(k, start, [], Vector2i(20, 5), 0, 6.0).is_empty(), "no route over unknown water")
	check(ExplorationNavigation.plan_route(k, start, [], Vector2i(4, 5), 4, 6.0).is_empty(), "already within arrival radius")


func _test_route_turns_corners() -> void:
	var water := _row(2, 6, 5)
	for y in range(6, 11):
		water.append(Vector2i(6, y))
	var k := _knowledge(water, 40)
	var start := Vector2i(2, 5)
	var full := ExplorationNavigation.plan_route(k, start, [], Vector2i(6, 10), 0, 20.0)
	check_eq(full, [start, Vector2i(6, 5), Vector2i(6, 10)] as Array[Vector2i], "route turns at the corner")
	var month := ExplorationNavigation.plan_route(k, start, [], Vector2i(6, 10), 0, 6.0)
	check_eq(month, [start, Vector2i(6, 5), Vector2i(6, 7)] as Array[Vector2i], "six tiles including the turn")


func _test_diagonal_route() -> void:
	var water: Array[Vector2i] = []
	for y in range(0, 10):
		water.append_array(_row(0, 9, y))
	var k := _knowledge(water, 10)
	var route := ExplorationNavigation.plan_route(k, Vector2i.ZERO, [], Vector2i(8, 8), 0, 6.0)
	check_eq(route, [Vector2i.ZERO, Vector2i(4, 4)] as Array[Vector2i], "open water is crossed in one straight leg")
	# The straight line to (5, 1), where six tiles of the leg toward (10, 3) end, crosses (2, 0).
	var wide: Array[Vector2i] = []
	for y in range(0, 6):
		wide.append_array(_row(0, 11, y))
	wide.erase(Vector2i(2, 0))
	var rocky := _knowledge(wide, 12)
	var cut := ExplorationNavigation.plan_route(rocky, Vector2i.ZERO, [], Vector2i(10, 3), 0, 6.0)
	check(cut.size() >= 2, "a route around the rock exists")
	var clear := true
	for i in range(1, cut.size()):
		clear = clear and ExplorationNavigation.is_line_clear(rocky, cut[i - 1], cut[i])
	check(clear, "every leg of a route cut short is open water")


func _test_frontier_choice() -> void:
	var k := _knowledge(_row(2, 14, 5), 40)
	var home := Vector2i(2, 5)
	var start := Vector2i(8, 5)
	var outward := ExplorationNavigation.choose_frontier(k, start, 40, home)
	check(outward.x > start.x, "prefers frontiers away from home")
	check_eq(ExplorationNavigation.choose_frontier(k, start, 40, home, Vector2i(3, 5)), Vector2i(3, 5), "keeps its target while it is a frontier")
	var spread := ExplorationNavigation.choose_frontier(k, start, 40, home, INVALID, [outward])
	check(spread.x < start.x, "avoids another ship's target")
	var all_known: Array[Vector2i] = []
	for y in range(0, 6):
		all_known.append_array(_row(0, 5, y))
	check_eq(ExplorationNavigation.choose_frontier(_knowledge(all_known, 6), Vector2i(2, 2), 6, Vector2i.ZERO), INVALID, "nothing left to explore")


class SightMap extends Node:
	var grid_size := 40
	func get_terrain_at(_pos: Vector2i) -> String:
		return "coast"


func _test_hidden_occupancy() -> void:
	var k := _knowledge(_row(2, 14, 5), 40)
	var start := Vector2i(2, 5)
	var hidden := [Vector2i(8, 5)]
	var planned := ExplorationNavigation.plan_route(k, start, ExplorationNavigation.known_blockers(k, hidden), Vector2i(14, 5), 0, 6.0)
	check_eq(planned[-1], Vector2i(8, 5), "a hidden ship does not shorten the route")
	check(ExplorationNavigation.collides(planned, hidden), "a real ship still refuses that stop")
	var world := SightMap.new()
	k.reveal(world, Vector2i(8, 5), 0)
	var seen := ExplorationNavigation.plan_route(k, start, ExplorationNavigation.known_blockers(k, hidden), Vector2i(14, 5), 0, 6.0)
	check_eq(seen[-1], Vector2i(7, 5), "a ship in sight still blocks the stop")
	var frontier := ExplorationNavigation.choose_frontier(k, start, 40, start)
	check(k.is_discovered(frontier), "exploration aims at water the sailor already knows")
	check(ExplorationNavigation.plan_route(k, start, [], Vector2i(30, 30), 4, 6.0).is_empty(), "an unknown settlement is not a route")
	world.free()
