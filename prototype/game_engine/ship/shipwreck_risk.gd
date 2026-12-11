class_name ShipwreckRisk
extends RefCounted
## Provisional game balance, not historical ship-loss statistics.
## Risk is set per year at sea and spread over the ticks (months) of the year.
const BASE_RISK_PER_YEAR := 0.004
const AGE_RISK_AT_30_PER_YEAR := 0.096
const MAX_RISK_PER_YEAR := 0.4

## Probability per exposed simulation tick.
static func probability(age_years: float) -> float:
	var relative_age := maxf(age_years, 0.0) / 30.0
	var per_year := minf(MAX_RISK_PER_YEAR, BASE_RISK_PER_YEAR + AGE_RISK_AT_30_PER_YEAR * relative_age * relative_age)
	return per_year / TurnClock.TICKS_PER_YEAR

static func is_exposed(unit: ShipUnit) -> bool:
	return not unit.docked and unit.port_turns <= 0 and not unit.has_pending_event() and unit.tile_pos.x >= 0 and unit.tile_pos.y >= 0

static func roll(world_seed: int, tick: int, ship_id: int) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%d:%d:%d:shipwreck" % [world_seed, tick, ship_id]).hash()
	return rng.randf()

static func should_wreck(unit: ShipUnit, world_seed: int, tick: int) -> bool:
	return is_exposed(unit) and roll(world_seed, tick, unit.id) < probability(unit.age_years(tick))

static func snapshot(unit: ShipUnit, tick: int) -> Dictionary:
	return {"type": "shipwreck", "ship_id": unit.id, "name": unit.name,
		"home_player_index": unit.home_player_index, "outside": unit.is_outside,
		"rom": unit.rom, "age_years": unit.age_years(tick), "tick": tick,
		"tile": [unit.tile_pos.x, unit.tile_pos.y], "cargo_lost": unit.cargo.duplicate(true),
		"risk_per_tick": probability(unit.age_years(tick)), "crew_outcome": "not_modelled"}
