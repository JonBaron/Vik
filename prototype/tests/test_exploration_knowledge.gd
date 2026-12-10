extends "res://tests/test_suite.gd"

class TestWorld extends Node:
	var grid_size := 24
	func get_terrain_at(pos: Vector2i) -> String:
		return "coast" if pos.x < 12 else "meadow"

func _run_tests() -> void:
	var world := TestWorld.new()
	var a := ExplorationKnowledge.new()
	var b := ExplorationKnowledge.new()
	a.reveal(world, Vector2i(2, 2), 4)
	b.reveal(world, Vector2i(20, 20), 4)
	check(a.is_discovered(Vector2i(2, 2)), "Home known")
	check(not b.is_discovered(Vector2i(2, 2)), "No shared knowledge")
	check(a.terrain_at(Vector2i(20, 20)) == "", "Unknown terrain not exposed")
	var route := ExplorationKnowledge.route_tiles(Vector2i(2, 2), Vector2i(16, 2))
	check(route.size() == 15, "Route includes intermediate positions")
	for pos in route:
		a.reveal(world, pos, 3)
	check(a.is_discovered(Vector2i(9, 4)), "Intermediate route revealed")
	check(a.discover_settlement("other", Vector2i(16, 2), 5), "First sighting")
	check(not a.discover_settlement("other", Vector2i(16, 2), 6), "No duplicate discovery")
	check(not b.discover_settlement("hidden", Vector2i(16, 2), 5), "Hidden settlement cannot be discovered")
	a.begin_visibility()
	check(a.is_discovered(Vector2i(16, 2)) and not a.is_visible(Vector2i(16, 2)), "Memory outlives visibility")
	var restored := ExplorationKnowledge.new()
	restored.restore(JSON.parse_string(JSON.stringify(a.to_dict())), world.grid_size)
	check(restored.to_dict() == a.to_dict(), "JSON round trip")
	check(not restored.is_visible(Vector2i(16, 2)), "Visibility not persisted")
	world.free()
