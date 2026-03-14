class_name QuaterniusSeasonColors
extends RefCounted
## Shared season colors for Quaternius foliage. Used by TerrainDetails and nature_pack_test_scene.
## Season: 0=winter, 1=spring, 2=summer, 3=autumn

const _DECIDUOUS_WINTER: Color = Color(0.88, 0.9, 0.92)
const _DECIDUOUS_SPRING: Color = Color(0.4, 0.6, 0.35)
const _DECIDUOUS_SUMMER: Color = Color(0.18, 0.32, 0.18)
const _AUTUMN_DECIDUOUS_PALETTE: Array[Color] = [
	Color(0.75, 0.45, 0.12), Color(0.85, 0.55, 0.08), Color(0.65, 0.28, 0.15),
	Color(0.72, 0.35, 0.18), Color(0.55, 0.32, 0.18), Color(0.82, 0.48, 0.22),
	Color(0.58, 0.25, 0.12), Color(0.78, 0.52, 0.15)
]

const _CONIFEROUS_WINTER: Color = Color(0.85, 0.9, 0.92)
const _CONIFEROUS_SPRING: Color = Color(0.2, 0.38, 0.22)
const _CONIFEROUS_SUMMER: Color = Color(0.12, 0.24, 0.14)
const _AUTUMN_CONIFEROUS_PALETTE: Array[Color] = [
	Color(0.22, 0.28, 0.20), Color(0.26, 0.30, 0.22), Color(0.20, 0.26, 0.18), Color(0.28, 0.32, 0.24)
]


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
		match season_index:
			0: return _CONIFEROUS_WINTER
			1: return _CONIFEROUS_SPRING
			2: return _CONIFEROUS_SUMMER
			3: return _AUTUMN_CONIFEROUS_PALETTE[foliage_index % _AUTUMN_CONIFEROUS_PALETTE.size()]
			_: return _CONIFEROUS_SUMMER


static func get_deciduous_colors_for_materials(season_index: int, count: int) -> Array[Color]:
	var out: Array[Color] = []
	season_index = clampi(season_index, 0, 3)
	match season_index:
		0:
			for _i in range(count):
				out.append(_DECIDUOUS_WINTER)
		1:
			for _i in range(count):
				out.append(_DECIDUOUS_SPRING)
		2:
			for _i in range(count):
				out.append(_DECIDUOUS_SUMMER)
		3:
			for i in range(count):
				out.append(_AUTUMN_DECIDUOUS_PALETTE[i % _AUTUMN_DECIDUOUS_PALETTE.size()])
		_:
			for _i in range(count):
				out.append(_DECIDUOUS_SUMMER)
	return out


static func get_coniferous_colors_for_materials(season_index: int, count: int) -> Array[Color]:
	var out: Array[Color] = []
	season_index = clampi(season_index, 0, 3)
	match season_index:
		0:
			for _i in range(count):
				out.append(_CONIFEROUS_WINTER)
		1:
			for _i in range(count):
				out.append(_CONIFEROUS_SPRING)
		2:
			for _i in range(count):
				out.append(_CONIFEROUS_SUMMER)
		3:
			for i in range(count):
				out.append(_AUTUMN_CONIFEROUS_PALETTE[i % _AUTUMN_CONIFEROUS_PALETTE.size()])
		_:
			for _i in range(count):
				out.append(_CONIFEROUS_SUMMER)
	return out
