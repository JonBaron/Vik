class_name VoyageRules
extends RefCounted
## When ships sail. Ships do not set out in winter. A voyage may last through one winter; when the
## next autumn comes the ship heads home, so the crew is never away two winters. A man away a whole
## year fathers no child that year (FamilyCrew.away_all_year_ids). Spec: Spec/Implementasjon/Mannskap.md

const WINTER := 0
const AUTUMN := 3


static func can_set_out(season: int) -> bool:
	return season != WINTER


static func season_at(tick: int) -> int:
	return TurnClock.season_at(tick)


## Winters begun after start_tick, up to and including tick.
static func winters_since(start_tick: int, tick: int) -> int:
	var count := 0
	for t in range(maxi(start_tick, 0) + 1, tick + 1):
		if season_at(t) == WINTER and season_at(t - 1) != WINTER:
			count += 1
	return count


## A player's ship at sea that has wintered out and now sees autumn again (or a second winter).
static func should_turn_home(unit: ShipUnit, tick: int) -> bool:
	if unit.docked or unit.is_outside or unit.returning or unit.task == ShipUnit.TASK_MARKET:
		return false
	var winters := winters_since(unit.voyage_start_tick(), tick)
	return winters >= 2 or (winters == 1 and season_at(tick) == AUTUMN)
