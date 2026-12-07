class_name TurnClock
extends RefCounted
## Game time: each tick is half a season (2 ticks per season, 8 ticks per year).

const TICKS_PER_SEASON: int = 2
const TICKS_PER_YEAR: int = 8

var tick_count: int = 0
var season: int = 1  # 0=winter, 1=spring, 2=summer, 3=autumn; game starts in spring


func advance() -> void:
	tick_count += 1
	season = ((tick_count / TICKS_PER_SEASON) + 1) % 4  # +1 offset so tick 0 = spring


func get_year() -> int:
	return tick_count / TICKS_PER_YEAR + 1


## Year divided into 8 phases for visual fading: 0=tidlig vinter, 1=sen vinter, 2=tidlig vår, 3=sen vår, etc.
func get_phase() -> int:
	return tick_count % TICKS_PER_YEAR


func get_season_display_name() -> String:
	return SeasonPhase.get_phase_description(get_phase())
