class_name FrameStats
extends RefCounted
## Frame times over one reporting window: mean FPS, slowest frame and hitches (frames slower than
## HITCH_MS, which the player sees as the game hanging). Pure data, used by the FpsMonitor autoload.

## A frame this slow (about 7 missed frames at 60 FPS) counts as a hitch.
const HITCH_MS: float = 100.0

var frames: int = 0
var total_sec: float = 0.0
var slowest_ms: float = 0.0
var hitches: int = 0


## Adds one frame; returns true when it was a hitch.
func add(delta_sec: float) -> bool:
	frames += 1
	total_sec += delta_sec
	var ms := delta_sec * 1000.0
	slowest_ms = maxf(slowest_ms, ms)
	var hitch := ms >= HITCH_MS
	if hitch:
		hitches += 1
	return hitch


func mean_fps() -> float:
	return frames / total_sec if total_sec > 0.0 else 0.0


## FPS the slowest frame would give if every frame were that slow.
func min_fps() -> float:
	return 1000.0 / slowest_ms if slowest_ms > 0.0 else 0.0


func reset() -> void:
	frames = 0
	total_sec = 0.0
	slowest_ms = 0.0
	hitches = 0


func summary() -> String:
	return "snitt %.0f FPS, min %.0f FPS (tregeste frame %.0f ms), %d heng over %.0f s" % [
		mean_fps(), min_fps(), slowest_ms, hitches, total_sec]
