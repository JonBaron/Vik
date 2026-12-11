extends "res://tests/test_suite.gd"
## Island height follows island size: the land rises a set number of metres per tile from the shore,
## so small maps get low hills instead of 100 m domes, while the share of land stays the same.
## Run: godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_heightmap_scale.gd

const SEEDS := 12


func _run_tests() -> void:
	var small := _stats(16)
	var large := _stats(60)
	check(small.mean_peak < 50.0, "16-tile maps have low hills (mean peak %.0f m)" % small.mean_peak)
	check(large.mean_peak > 70.0, "60-tile maps keep high islands (mean peak %.0f m)" % large.mean_peak)
	check(large.mean_peak > small.mean_peak * 2.5, "peaks grow with map size")
	check(small.land > 0.4 and small.land < 0.7, "16-tile maps keep their land (%.0f %%)" % (small.land * 100.0))
	check(large.land > 0.25 and large.land < 0.45, "60-tile maps keep their land (%.0f %%)" % (large.land * 100.0))
	check(small.spread > 5.0, "some worlds are flatter, some more rugged")


func _stats(size: int) -> Dictionary:
	var peaks: Array[float] = []
	var land := 0
	for s in SEEDS:
		var hm: Array = HeightmapGenerator.generate_heightmap(size, 7919 * (s + 1))
		var top := -INF
		for col: Array in hm:
			for h: float in col:
				top = maxf(top, h)
				if h > 0.0:
					land += 1
		peaks.append(top)
	var mean := 0.0
	for p in peaks:
		mean += p / peaks.size()
	return {"mean_peak": mean, "spread": peaks.max() - peaks.min(), "land": float(land) / (SEEDS * size * size)}
