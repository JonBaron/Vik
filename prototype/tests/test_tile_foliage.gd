extends "res://tests/test_suite.gd"

class FlatWorld extends Node:
	var grid_size := 16
	func get_terrain_at(_pos: Vector2i) -> String:
		return "meadow"

func _run_tests() -> void:
	var tile := Vector2i(3, 5)
	var a := TileFoliageRandom.for_tile(42, tile)
	var expected: Array[int] = []
	for i in 12:
		expected.append(a.randi())
	var other := TileFoliageRandom.for_tile(42, Vector2i(4, 5))
	check(other.randi() != expected[0], "Different tile has independent stream")
	var b := TileFoliageRandom.for_tile(42, tile)
	for i in expected.size():
		check_eq(b.randi(), expected[i], "Tile regeneration independent of other tile")
	var different := TileFoliageRandom.for_tile(43, tile)
	check(different.randi() != expected[0], "World seed changes foliage")
	var details := TerrainDetails.new()
	var root := Node3D.new()
	var known := Node3D.new()
	var unknown := Node3D.new()
	root.add_child(known)
	root.add_child(unknown)
	details._tag_tile_object(known, tile)
	details._tag_tile_object(unknown, Vector2i(12, 12))
	var world := FlatWorld.new()
	var knowledge := ExplorationKnowledge.new()
	knowledge.reveal(world, tile, 1)
	details.set_exploration_fog(knowledge, null, 512.0, root)
	check(known.visible and not unknown.visible, "Only known tiles show nearby vegetation")
	knowledge.begin_visibility()
	details.set_exploration_fog(knowledge, null, 512.0, root)
	check(known.visible, "Remembered static foliage remains visible")
	var late := Node3D.new()
	details._tag_tile_object(late, Vector2i(12, 12))
	check(not late.visible, "Newly loaded unknown chunk respects perspective")
	late.free()
	details.set_exploration_fog(null, null, 512.0, root)
	check(known.visible and unknown.visible, "Observer restores all foliage")
	root.free()
	world.free()
	details.free()
