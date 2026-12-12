extends "res://tests/test_suite.gd"
## Longhouse visual length follows built level (#125), not population.


func _run_tests() -> void:
	check_eq(LonghouseAppearance.BASE_LENGTH_M, 14.0, "level 1 base length")
	check_eq(LonghouseAppearance.SECTION_LENGTH_M, 2.0, "one section per extra level")
	check_eq(LonghouseAppearance.length_for_level(1), 14.0, "level 1")
	check_eq(LonghouseAppearance.length_for_level(2), 16.0, "level 2")
	check_eq(LonghouseAppearance.length_for_level(3), 18.0, "level 3")
	check_eq(LonghouseAppearance.length_for_level(10), 32.0, "level 10")
	check_eq(LonghouseAppearance.length_for_level(0), 14.0, "level 0 clamps to base")

	var seed := 4242
	var a := BuildingGenerator.params("langhus", seed, {"length": LonghouseAppearance.length_for_level(3)})
	var b := BuildingGenerator.params("langhus", seed, {"length": LonghouseAppearance.length_for_level(3)})
	check_eq(float(a.params.length), 18.0, "override length wins")
	check_eq(float(a.params.length), float(b.params.length), "same seed and level repeat length")
	check_eq(float(a.params.width), float(b.params.width), "same seed keeps width")
	check_eq(str(a.method), str(b.method), "same seed keeps method")

	var short := BuildingGenerator.params("langhus", seed, {"length": LonghouseAppearance.length_for_level(1)})
	check(float(short.params.length) < float(a.params.length), "higher level is longer")
	check_eq(float(short.params.width), float(a.params.width), "width is not scaled with level")
