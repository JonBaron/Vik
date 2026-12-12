class_name LonghouseAppearance
extends RefCounted
## Visual length of the longhouse from built level (#125). Gameplay capacity stays in Longhouse.

## Level 1 base outer length (m). Width, method and materials stay seed-driven.
const BASE_LENGTH_M := 14.0
## Each extra level adds one construction section of this length (m).
const SECTION_LENGTH_M := 2.0


static func length_for_level(level: int) -> float:
	return BASE_LENGTH_M + float(maxi(level, 1) - 1) * SECTION_LENGTH_M
