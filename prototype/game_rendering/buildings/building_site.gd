class_name BuildingSite
extends RefCounted
## Checks whether a building fits the terrain and where to put its floor. The whole footprint is
## sampled, including the interior, so a bump inside the walls is not hidden by the wall lines.
## The origin sits on the highest sample. The foundation then reaches down to the lowest. The
## steepest step between neighbouring samples decides: at or above 30° from horizontal the spot
## is refused. That is the same limit as WorldGrid.SETTLEMENT_MAX_SLOPE_DEG.

const MAX_SLOPE_DEG: float = 30.0
## A naust stands on the natural beach. A shore may be steeper than the yard; only a near-vertical
## face is refused, and the foundation still runs down to the ground.
const NAUST_MAX_SLOPE_DEG: float = 75.0
const SAMPLE_STEP: float = 0.5


static func flat() -> Callable:
	return func(_x: float, _z: float) -> float: return 0.0


## ground: Callable(x, z) -> height, in the building's local frame (X along the ridge).
## Returns {"ok", "origin_y" (highest ground), "low_y", "drop", "slope_deg", "reason"}.
static func evaluate(ground: Callable, length: float, width: float, max_slope_deg: float = MAX_SLOPE_DEG) -> Dictionary:
	var samples := footprint_samples(length, width)
	var heights: Array[float] = []
	var hi := -INF
	var lo := INF
	for pt in samples:
		var g: float = ground.call(pt.x, pt.y)
		if not is_finite(g):
			return {"ok": false, "origin_y": 0.0, "low_y": 0.0, "drop": INF, "slope_deg": INF,
				"reason": "ground height is not finite"}
		heights.append(g)
		hi = maxf(hi, g)
		lo = minf(lo, g)
	var limit := tan(deg_to_rad(max_slope_deg))
	var steepest := 0.0
	var blocked := false
	var nx := maxi(1, ceili(length / SAMPLE_STEP))
	var nz := maxi(1, ceili(width / SAMPLE_STEP))
	for ix in nx:
		for iz in nz:
			var i00 := ix * (nz + 1) + iz
			var i10 := (ix + 1) * (nz + 1) + iz
			var i01 := ix * (nz + 1) + iz + 1
			var a: Vector2 = samples[i00]
			var dx: float = samples[i10].x - a.x
			var dz: float = samples[i01].y - a.y
			if absf(dx) < 0.001 or absf(dz) < 0.001:
				continue
			var dhdx := (heights[i10] - heights[i00]) / dx
			var dhdz := (heights[i01] - heights[i00]) / dz
			var grade := sqrt(dhdx * dhdx + dhdz * dhdz)
			var angle := rad_to_deg(atan(grade))
			steepest = maxf(steepest, angle)
			if grade >= limit:
				blocked = true
	if blocked:
		steepest = maxf(steepest, max_slope_deg)
	return {"ok": not blocked, "origin_y": hi, "low_y": lo, "drop": hi - lo, "slope_deg": steepest,
		"reason": "" if not blocked else "slope too steep: %.1f° (max %.1f°)" % [steepest, max_slope_deg]}


## Ground shifted so the building origin (y = 0) is at `origin_y`.
static func relative(ground: Callable, origin_y: float) -> Callable:
	return func(x: float, z: float) -> float: return float(ground.call(x, z)) - origin_y


## Points (x, z) over the whole footprint, at most SAMPLE_STEP apart, corners included.
static func footprint_samples(length: float, width: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var hx := length * 0.5
	var hz := width * 0.5
	var nx := maxi(1, ceili(length / SAMPLE_STEP))
	var nz := maxi(1, ceili(width / SAMPLE_STEP))
	for ix in nx + 1:
		var x := lerpf(-hx, hx, float(ix) / float(nx))
		for iz in nz + 1:
			pts.append(Vector2(x, lerpf(-hz, hz, float(iz) / float(nz))))
	return pts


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
