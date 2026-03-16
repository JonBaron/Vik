class_name SeasonPhase
extends RefCounted
## Central phase-to-season mapping for the 8-phase annual cycle.
##
## Phase 0-7 represents the year divided into 8 periods:
##   Phase 0: Early Winter (full winter)
##   Phase 1: Late Winter (winter→spring blend)
##   Phase 2: Early Spring (full spring)
##   Phase 3: Late Spring (spring→summer blend)
##   Phase 4: Early Summer (full summer)
##   Phase 5: Late Summer (summer→autumn blend)
##   Phase 6: Early Autumn (full autumn)
##   Phase 7: Late Autumn (autumn→winter blend)
##
## Season indices: 0=winter, 1=spring, 2=summer, 3=autumn
##
## All systems (terrain, foliage meshes, billboard textures) use this for consistency.

const SEASON_NAMES: Array[String] = ["Vinter", "Vår", "Sommer", "Høst"]
const SEASON_NAMES_EN: Array[String] = ["winter", "spring", "summer", "autumn"]

## Billboard textures switch 1 phase ahead of mesh colors so they appear in sync visually.
const BILLBOARD_TEXTURE_PHASE_OFFSET: int = 1


## Convert phase (0-7) to primary season index (0-3) and blend factor (0.0 or 0.5).
## Returns Dictionary with keys: season_a, season_b, blend, season_name
static func get_season_info(phase: int) -> Dictionary:
	phase = clampi(phase, 0, 7)
	var local_phase: int = (phase + 2) % 8
	var season_a: int = local_phase / 2
	var season_b: int = (season_a + 1) % 4
	var blend: float = 0.5 if phase % 2 == 1 else 0.0
	return {
		"season_a": season_a,
		"season_b": season_b,
		"blend": blend,
		"season_name": SEASON_NAMES[season_a],
		"season_name_en": SEASON_NAMES_EN[season_a],
		"is_transition": phase % 2 == 1
	}


## Get primary season index (0-3) for a phase (0-7).
static func phase_to_season(phase: int) -> int:
	phase = clampi(phase, 0, 7)
	var local_phase: int = (phase + 2) % 8
	return local_phase / 2


## Get season index for billboard texture selection (offset by BILLBOARD_TEXTURE_PHASE_OFFSET).
static func phase_to_billboard_season(phase: int) -> int:
	phase = clampi(phase, 0, 7)
	return ((phase + BILLBOARD_TEXTURE_PHASE_OFFSET) % 8) / 2


## Get blend factor for phase: 0.0 for even phases (full season), 0.5 for odd phases (transition).
static func phase_blend(phase: int) -> float:
	return 0.5 if phase % 2 == 1 else 0.0


## Lerp two colors based on phase blend.
static func lerp_color_for_phase(phase: int, color_a: Color, color_b: Color) -> Color:
	return color_a.lerp(color_b, phase_blend(phase))


## Get human-readable phase description (e.g. "Tidlig vinter" or "Sen høst").
static func get_phase_description(phase: int) -> String:
	phase = clampi(phase, 0, 7)
	var info := get_season_info(phase)
	var prefix: String = "Sen " if info.is_transition else "Tidlig "
	return prefix + info.season_name.to_lower()


## Get phase description in English.
static func get_phase_description_en(phase: int) -> String:
	phase = clampi(phase, 0, 7)
	var info := get_season_info(phase)
	var prefix: String = "Late " if info.is_transition else "Early "
	return prefix + info.season_name_en
