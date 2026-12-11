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
	a.record_contact("b", Vector2i(20, 20), 3)
	check(not a.is_discovered(Vector2i(20, 20)), "a reported home is not map knowledge")
	var saved_a: Dictionary = a.to_dict()
	var saved_b: Dictionary = b.to_dict()
	var loaded_a := ExplorationKnowledge.new()
	var loaded_b := ExplorationKnowledge.new()
	loaded_a.restore(saved_a, world.grid_size)
	loaded_b.restore(saved_b, world.grid_size)
	check(loaded_a.is_discovered(Vector2i(2, 2)) and not loaded_b.is_discovered(Vector2i(2, 2)), "save keeps the players apart")
	check(not loaded_a.is_discovered(Vector2i(20, 20)), "save does not turn a contact into terrain")
	check(loaded_a.has_contact("b") and not loaded_b.has_contact("a"), "contacts stay with the sailor who made them")
	var before_a: Dictionary = loaded_a.to_dict()
	var before_b: Dictionary = loaded_b.to_dict()
	var observer := ExplorationPerspective.new()
	check(observer.knowledge() == null, "observer has no private map")
	check_eq(observer.tile_state(Vector2i(20, 20)), 2, "observer sees a tile nobody has shared")
	check_eq(loaded_a.to_dict(), before_a, "looking as observer leaves the first sailor unchanged")
	check_eq(loaded_b.to_dict(), before_b, "looking as observer leaves the second sailor unchanged")
	world.free()
