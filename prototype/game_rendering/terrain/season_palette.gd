class_name SeasonPalette
extends RefCounted
## Shared helpers for season-dependent colors (water, terrain, crops, foliage).
##
## A palette is an Array indexed by season (0=winter, 1=spring, 2=summer, 3=autumn).
## Entries are either a Color or a Dictionary of shader parameters (Color or float values).
## Phase 0-7 is mapped to seasons via SeasonPhase.


## Season pair and blend factor for a phase. hold_winter: no blend towards spring in late winter.
static func phase_weights(phase: int, hold_winter: bool = false) -> Dictionary:
	var info := SeasonPhase.get_season_info(phase)
	var blend: float = info.blend
	if hold_winter and info.season_a == 0:
		blend = 0.0
	return {"season_a": info.season_a, "season_b": info.season_b, "blend": blend}


static func color_for_phase(palette: Array, phase: int, hold_winter: bool = false) -> Color:
	var w := phase_weights(phase, hold_winter)
	return (palette[w.season_a] as Color).lerp(palette[w.season_b], w.blend)


static func params_for_phase(palette: Array, phase: int, hold_winter: bool = false) -> Dictionary:
	var w := phase_weights(phase, hold_winter)
	return lerp_params(palette[w.season_a], palette[w.season_b], w.blend)


## Lerp every key of b. Float values lerp as floats, everything else as Color.
static func lerp_params(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var out := {}
	for key in b:
		var to = b[key]
		var from = a.get(key, to)
		if to is float:
			out[key] = lerpf(from if from is float else to, to, t)
		else:
			out[key] = to_color(from).lerp(to_color(to), t)
	return out


static func read_params(mat: ShaderMaterial, keys: Array) -> Dictionary:
	var out := {}
	for key in keys:
		out[key] = mat.get_shader_parameter(key)
	return out


static func apply_params(mat: ShaderMaterial, params: Dictionary) -> void:
	for key in params:
		mat.set_shader_parameter(key, params[key])


## Shader parameters may come back as Color or Vector4; ensure we have Color for lerp.
static func to_color(v) -> Color:
	if v is Color:
		return v
	if v is Vector4:
		return Color(v.x, v.y, v.z, v.w)
	return Color.WHITE
