class_name QuaterniusSeasonColors
extends RefCounted
## Shared season colors for Quaternius foliage. Used by TerrainDetails and nature_pack_test_scene.
## Season: 0=winter, 1=spring, 2=summer, 3=autumn
## Phase: 0-7 — see SeasonPhase for mapping details.

const _DECIDUOUS_WINTER: Color = Color(0.80, 0.82, 0.84)
const _DECIDUOUS_SPRING: Color = Color(0.32, 0.48, 0.28)
const _DECIDUOUS_SUMMER: Color = Color(0.18, 0.30, 0.18)
const _AUTUMN_DECIDUOUS_PALETTE: Array[Color] = [
	Color(0.62, 0.50, 0.22), Color(0.68, 0.52, 0.18), Color(0.52, 0.35, 0.20),
	Color(0.58, 0.42, 0.22), Color(0.48, 0.38, 0.22), Color(0.65, 0.48, 0.20),
	Color(0.50, 0.34, 0.18), Color(0.60, 0.46, 0.22)
]

const _CONIFEROUS_WINTER: Color = Color(0.78, 0.82, 0.84)
const _CONIFEROUS_SPRING: Color = Color(0.18, 0.32, 0.20)
const _CONIFEROUS_SUMMER: Color = Color(0.12, 0.22, 0.14)


static func get_foliage_color(season_index: int, foliage_index: int, is_deciduous: bool) -> Color:
	season_index = clampi(season_index, 0, 3)
	if is_deciduous:
		match season_index:
			0: return _DECIDUOUS_WINTER
			1: return _DECIDUOUS_SPRING
			2: return _DECIDUOUS_SUMMER
			3: return _AUTUMN_DECIDUOUS_PALETTE[foliage_index % _AUTUMN_DECIDUOUS_PALETTE.size()]
			_: return _DECIDUOUS_SUMMER
	else:
		## Coniferous: green all year except winter (snow). No autumn colors.
		match season_index:
			0: return _CONIFEROUS_WINTER
			1: return _CONIFEROUS_SPRING
			2, 3: return _CONIFEROUS_SUMMER
			_: return _CONIFEROUS_SUMMER


## Phase 0-7. Winter (phase 0,1) stays pure winter - no blend towards spring.
static func get_foliage_color_for_phase(phase: int, foliage_index: int, is_deciduous: bool) -> Color:
	var w := SeasonPalette.phase_weights(phase, true)
	var c_a: Color = get_foliage_color(w.season_a, foliage_index, is_deciduous)
	var c_b: Color = get_foliage_color(w.season_b, foliage_index, is_deciduous)
	return c_a.lerp(c_b, w.blend)


static func get_deciduous_colors_for_phase(phase: int, count: int) -> Array[Color]:
	return _colors_for_phase(phase, count, true)


static func get_coniferous_colors_for_phase(phase: int, count: int) -> Array[Color]:
	return _colors_for_phase(phase, count, false)


static func _colors_for_phase(phase: int, count: int, is_deciduous: bool) -> Array[Color]:
	var out: Array[Color] = []
	for i in range(count):
		out.append(get_foliage_color_for_phase(phase, i, is_deciduous))
	return out
