class_name BuildingSite
extends RefCounted
## Checks whether a building fits the terrain and where to put its floor. The building origin is
## set at the highest ground under the wall lines so no wooden wall is buried; the foundation then
## reaches down to the lowest point. Sites where that drop is larger than `max_drop` are rejected.

const DEFAULT_MAX_DROP: float = 1.2
const SAMPLE_STEP: float = 0.5


static func flat() -> Callable:
	return func(_x: float, _z: float) -> float: return 0.0


## ground: Callable(x, z) -> height, in the building's local frame (X along the ridge).
## Returns {"ok", "origin_y" (highest ground), "low_y", "drop", "reason"}.
static func evaluate(ground: Callable, length: float, width: float, max_drop: float = DEFAULT_MAX_DROP) -> Dictionary:
	var hi := -INF
	var lo := INF
	for pt in wall_samples(length, width):
		var g: float = ground.call(pt.x, pt.y)
		if not is_finite(g):
			return {"ok": false, "origin_y": 0.0, "low_y": 0.0, "drop": INF, "reason": "ground height is not finite"}
		hi = maxf(hi, g)
		lo = minf(lo, g)
	var drop := hi - lo
	var ok := drop <= max_drop
	return {"ok": ok, "origin_y": hi, "low_y": lo, "drop": drop,
		"reason": "" if ok else "slope too steep: %.2f m drop under the walls (max %.2f)" % [drop, max_drop]}


## Ground shifted so the building origin (y = 0) is at `origin_y`.
static func relative(ground: Callable, origin_y: float) -> Callable:
	return func(x: float, z: float) -> float: return float(ground.call(x, z)) - origin_y


## Points (x, z) along the four wall lines, at most SAMPLE_STEP apart, corners included.
static func wall_samples(length: float, width: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var corners := [Vector2(-length, -width) * 0.5, Vector2(length, -width) * 0.5,
		Vector2(length, width) * 0.5, Vector2(-length, width) * 0.5]
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		var n := maxi(1, ceili(a.distance_to(b) / SAMPLE_STEP))
		for k in n:
			pts.append(a.lerp(b, float(k) / n))
	return pts
