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
	_test_clear_zones(details)
	details.free()


## #91: clearing the same spot again adds nothing; a new zone only removes foliage inside itself.
func _test_clear_zones(details: TerrainDetails) -> void:
	var root := Node3D.new()
	add_child(root)
	var near := Node3D.new()
	var far := Node3D.new()
	root.add_child(near)
	root.add_child(far)
	near.position = Vector3(10.0, 0.0, 10.0)
	far.position = Vector3(200.0, 0.0, 200.0)
	details.add_clear_zone(Vector2(10, 10), Vector2(10, 10), 2.0, root)
	details.add_clear_zone(Vector2(10, 10), Vector2(10, 10), 2.0, root)
	details.add_clear_zone(Vector2(10, 10), Vector2(10, 10), 1.0, root)
	check_eq(details._clear_zones.size(), 1, "the same clear zone is kept once")
	check(near.is_queued_for_deletion() and not far.is_queued_for_deletion(), "only foliage inside the zone goes")
	check(details.is_cleared(10.5, 10.0) and not details.is_cleared(200.0, 200.0), "is_cleared follows the zones")
	root.queue_free()
