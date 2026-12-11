class_name TurnClock
extends RefCounted
## Game time: each tick is one month (3 ticks per season, 12 ticks per year). The game starts in March,
## the first month of spring; a game year runs March to February.
## Season, visual phase and month name all derive from the tick, so rules and display always agree.

const TICKS_PER_SEASON: int = 3
const TICKS_PER_YEAR: int = 12
## Calendar month (0 = January) of tick 0.
const START_MONTH: int = 2
const MONTH_NAMES: Array[String] = ["januar", "februar", "mars", "april", "mai", "juni", "juli", "august",
	"september", "oktober", "november", "desember"]

var tick_count: int = 0
var season: int = 1  # 0=winter, 1=spring, 2=summer, 3=autumn; game starts in spring


func advance() -> void:
	tick_count += 1
	season = season_at(tick_count)


## Restore a saved tick; the season follows from it.
func set_tick(tick: int) -> void:
	tick_count = maxi(tick, 0)
	season = season_at(tick_count)


func get_year() -> int:
	return tick_count / TICKS_PER_YEAR + 1


## Calendar month 0 (January) to 11 (December) at a tick.
static func month_at(tick: int) -> int:
	return (tick + START_MONTH) % 12


## Season at a tick: winter is December to February, spring March to May, and so on.
static func season_at(tick: int) -> int:
	return ((month_at(tick) + 1) % 12) / TICKS_PER_SEASON


## Visual phase 0–7 (SeasonPhase): the first two months of a season show the full season,
## the last month the blend toward the next.
static func phase_at(tick: int) -> int:
	var month_in_season: int = ((month_at(tick) + 1) % 12) % TICKS_PER_SEASON
	return season_at(tick) * 2 + (1 if month_in_season == TICKS_PER_SEASON - 1 else 0)


## E.g. "mars (vår)".
static func display_name_at(tick: int) -> String:
	return "%s (%s)" % [MONTH_NAMES[month_at(tick)], SeasonPhase.SEASON_NAMES[season_at(tick)].to_lower()]


func get_phase() -> int:
	return phase_at(tick_count)


func get_season_display_name() -> String:
	return display_name_at(tick_count)
