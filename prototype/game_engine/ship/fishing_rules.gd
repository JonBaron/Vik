class_name FishingRules
extends RefCounted
## Fishing voyages: a ship sails to a fishing ground near home, fishes a few months and brings the
## catch home as food (ResourceConstants.Id.FISH). Spec: Spec/Implementasjon/Fiske.md

## Fish caught per rom (one pair of oars, one cargo hold) per turn on the fishing ground.
const FISH_PER_ROM_PER_TURN := 2
## Turns (months) on the fishing ground before heading home with the catch.
const FISHING_TURNS := 3
## Turns (months) a fishing ship rests at home before the next trip.
const REST_TURNS := 1
## A fishing ground lies at least this many tiles from the settlement, at most MAX_DISTANCE.
const MIN_DISTANCE := 3
const MAX_DISTANCE := 8


## Fish the ship catches this turn: limited by what is left of its cargo capacity.
static func catch(unit: ShipUnit) -> int:
	return mini(FISH_PER_ROM_PER_TURN * maxi(unit.rom, 1), maxi(0, unit.cargo_capacity - unit.cargo_total()))


## Fish one turn on the ground. Returns the catch; marks the ship to head home when done or full.
static func fish(unit: ShipUnit) -> int:
	var caught := unit.add_cargo(ResourceConstants.Id.FISH, catch(unit))
	unit.fished_turns += 1
	if unit.fished_turns >= FISHING_TURNS or unit.cargo_total() >= unit.cargo_capacity:
		unit.returning = true
	return caught


## Fish one ship brings home in a year, used to judge how many ships to send.
static func yearly_catch(rom: int) -> int:
	var trip := FISHING_TURNS + REST_TURNS + 2
	var trips := float(TurnClock.TICKS_PER_YEAR - TurnClock.TICKS_PER_SEASON) / trip
	return int(trips * FISHING_TURNS * FISH_PER_ROM_PER_TURN * maxi(rom, 1))
