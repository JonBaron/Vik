class_name BuildingGenerator
extends RefCounted
## Entry point that separates what a building is for (function) from how it is built (method):
##   functions: langhus, stue, bur, smie, fjos, naust - size ranges, door wall, smoke louvre
##   methods:   "laft" (LogBuildingGenerator) or "post" (PostBuildingGenerator, with fill
##              "planks"/"wattle" and base "sill"/"earthfast")
##   roof_type: "turf" | "board" | "thatch" (GableRoof)
## A seed gives a variant of the function's preset within validated limits. Dimensions, method and
## materials come from separate RNG streams, so overriding e.g. the method does not change the size.
## Explicit overrides always win; they may hold any parameter of the chosen generator plus
## "method".

const FUNCTIONS: Dictionary = {
	"langhus": {"length": [14.0, 22.0], "width": [6.5, 8.5], "wall_height": [1.9, 2.4], "pitch": [28.0, 36.0],
		"door_wall": "long", "louvre": true, "methods": {"post": 0.75, "laft": 0.25},
		"roofs": {"turf": 0.6, "thatch": 0.3, "board": 0.1}},
	"stue": {"length": [7.0, 11.0], "width": [5.0, 6.5], "wall_height": [2.0, 2.4], "pitch": [26.0, 34.0],
		"door_wall": "long", "louvre": true, "methods": {"laft": 0.6, "post": 0.4},
		"roofs": {"turf": 0.7, "thatch": 0.15, "board": 0.15}},
	"bur": {"length": [3.6, 5.2], "width": [3.2, 4.0], "wall_height": [1.8, 2.1], "pitch": [24.0, 32.0],
		"door_wall": "long", "louvre": false, "methods": {"laft": 0.7, "post": 0.3},
		"roofs": {"turf": 0.5, "board": 0.5}, "foundation": "pads", "foundation_height": [0.35, 0.55]},
	"smie": {"length": [4.5, 6.5], "width": [4.0, 5.0], "wall_height": [1.9, 2.2], "pitch": [24.0, 32.0],
		"door_wall": "long", "louvre": true, "methods": {"post": 0.6, "laft": 0.4},
		"roofs": {"turf": 0.6, "board": 0.4}},
	"fjos": {"length": [8.0, 14.0], "width": [5.0, 6.5], "wall_height": [1.8, 2.1], "pitch": [28.0, 36.0],
		"door_wall": "long", "louvre": false, "methods": {"post": 0.7, "laft": 0.3},
		"roofs": {"turf": 0.6, "thatch": 0.4}},
	"naust": {"length": [8.0, 12.0], "width": [5.0, 6.0], "wall_height": [1.8, 2.2], "pitch": [28.0, 34.0],
		"door_wall": "gable", "louvre": false, "methods": {"post": 0.6, "laft": 0.4},
		"roofs": {"board": 0.6, "turf": 0.4}, "foundation": "pads", "foundation_height": [0.1, 0.25]},
}

const METHODS: Array = ["laft", "post"]


## Returns {"function", "method", "params"} (params for the chosen generator, not yet validated).
static func params(function: String, seed: int, overrides: Dictionary = {}) -> Dictionary:
	var f: Dictionary = FUNCTIONS.get(function, FUNCTIONS.stue)
	var dims := _stream(seed, function, "dims")
	var how := _stream(seed, function, "method")
	var look := _stream(seed, function, "materials")
	var method: String = overrides.get("method", _pick(how, f.methods))
	if not METHODS.has(method):
		method = "laft"
	var p := {
		"seed": seed,
		"length": _range(dims, f.length),
		"width": _range(dims, f.width),
		"wall_height": _range(dims, f.wall_height),
		"roof_pitch_deg": _range(dims, f.pitch),
		"door_wall": f.door_wall,
		"door_offset": dims.randf_range(-0.3, 0.3) if f.door_wall == "long" else dims.randf_range(-0.1, 0.1),
		"smoke_louvre": f.louvre,
		"roof_type": _pick(look, f.roofs),
		"foundation": f.get("foundation", "drystone"),
	}
	if f.has("foundation_height"):
		p.foundation_height = _range(dims, f.foundation_height)
	if function == "naust":
		p.door_width = minf(float(p.width) - 1.6, 3.4)
		p.door_height = 1.9
	if method == "post":
		var earthfast := how.randf() < (0.6 if function in ["langhus", "fjos"] else 0.25)
		p.base = "earthfast" if earthfast and p.foundation != "pads" else "sill"
		p.fill = "wattle" if how.randf() < (0.55 if function in ["langhus", "fjos", "smie"] else 0.25) else "planks"
		if function == "naust":
			p.fill = "planks"
		p.post_spacing = dims.randf_range(2.3, 2.9)
		p.wood_color = Color(0.42, 0.33, 0.24) * look.randf_range(0.88, 1.08)
		p.plank_color = Color(0.46, 0.37, 0.27).lerp(Color(0.47, 0.45, 0.42), look.randf()) * look.randf_range(0.85, 1.05)
	else:
		var weathered := look.randf()
		p.log_color = Color(0.46, 0.38, 0.29).lerp(Color(0.47, 0.45, 0.42), weathered) * look.randf_range(0.85, 1.05)
		p.log_diameter = lerpf(0.21, 0.28, clampf((float(p.length) - 3.6) / 15.0, 0.0, 1.0))
	for c in ["wood_color", "plank_color", "log_color"]:
		if p.has(c):
			var col: Color = p[c]
			col.a = 1.0
			p[c] = col
	for key in overrides:
		if key != "method":
			p[key] = overrides[key]
	return {"function": function, "method": method, "params": p}


## Builds the building for `function` and `seed` (see params()). `ground` as in the generators.
static func build(function: String, seed: int, overrides: Dictionary = {}, ground: Callable = BuildingSite.flat()) -> Node3D:
	var spec := params(function, seed, overrides)
	var node := generator_build(spec.method, spec.params, ground)
	node.set_meta("function", function)
	node.set_meta("method", spec.method)
	return node


static func generator_build(method: String, p: Dictionary, ground: Callable = BuildingSite.flat()) -> Node3D:
	if method == "post":
		return PostBuildingGenerator.build(p, ground)
	return LogBuildingGenerator.build(p, ground)


static func validated(method: String, p: Dictionary) -> Dictionary:
	if method == "post":
		return PostBuildingGenerator.validate(p).params
	return LogBuildingGenerator.validate(p).params


## Outer size including roof overhangs, without building any geometry.
static func footprint(method: String, p: Dictionary) -> Vector2:
	var q := validated(method, p)
	var ends: float = q.gable_overhang
	var sides: float = q.eave_overhang
	if method == "laft":
		ends = maxf(ends, q.corner_overhang)
		sides = maxf(sides, q.corner_overhang)
	return Vector2(float(q.length) + 2.0 * ends + 0.3, float(q.width) + 2.0 * sides + 0.3)


static func _stream(seed: int, function: String, purpose: String) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed, function, purpose])
	return rng


static func _range(rng: RandomNumberGenerator, r: Array) -> float:
	return rng.randf_range(r[0], r[1])


static func _pick(rng: RandomNumberGenerator, weights: Dictionary) -> String:
	var total := 0.0
	for k in weights:
		total += float(weights[k])
	var x := rng.randf() * total
	for k in weights:
		x -= float(weights[k])
		if x <= 0.0:
			return k
	return weights.keys()[0]
