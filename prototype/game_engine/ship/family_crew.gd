class_name FamilyCrew
extends RefCounted
## Anyone older than 13 can row, several from the same household. A ship sails with required_count.
## A færing (STARTER_BOAT_ROM) is sailed by one person, so one family can fish and explore.
const STARTER_BOAT_ROM := 1
## A person rows from the day they are older than this many years. No upper age.
const MIN_ROWER_AGE := 13.0

static func required_count(rom: int) -> int:
	return 1 if rom <= STARTER_BOAT_ROM else ShipCrewSpec.crew(rom)

static func away_ids(ships: Array[ShipUnit]) -> Dictionary:
	var out := {}
	for ship in ships:
		if ship.docked or ship.is_outside:
			continue
		for pid in ship.crew_ids:
			out[pid] = true
	return out

## Crew of ships that have been at sea a whole year: they neither marry nor have a child this year.
static func away_all_year_ids(ships: Array[ShipUnit], tick: int) -> Dictionary:
	var out := {}
	for ship in ships:
		if ship.docked or ship.is_outside or tick - ship.voyage_start_tick() < TurnClock.TICKS_PER_YEAR:
			continue
		for pid in ship.crew_ids:
			out[pid] = true
	return out

static func find_person(owner: Player, person_id: String) -> FamilyPerson:
	if owner == null:
		return null
	for family in owner.families:
		for person in family.people:
			if person.id == person_id:
				return person
	for person in owner.departed_people:
		if person.id == person_id:
			return person
	return null

static func select(owner: Player, ships: Array[ShipUnit], tick: int, count: int) -> Array[String]:
	var chosen: Array[String] = []
	if owner == null or count <= 0:
		return chosen
	var away := away_ids(ships)
	var eligible: Array[FamilyPerson] = []
	for family in owner.families:
		for person in family.people:
			if _can_row(person, tick) and not away.has(person.id):
				eligible.append(person)
	eligible.sort_custom(func(a: FamilyPerson, b: FamilyPerson) -> bool: return a.id < b.id)
	for person in eligible:
		if chosen.size() >= count:
			break
		chosen.append(person.id)
	return chosen

## People older than MIN_ROWER_AGE who could row if no ship were out, including those already at sea.
static func crew_households(owner: Player, tick: int) -> int:
	if owner == null:
		return 0
	var people := 0
	for family in owner.families:
		people += family.people.size()
	var no_ships: Array[ShipUnit] = []
	return select(owner, no_ships, tick, people).size()

static func assign(unit: ShipUnit, owner: Player, ships: Array[ShipUnit], tick: int) -> bool:
	var count := required_count(unit.rom)
	var selected := select(owner, ships, tick, count)
	if selected.size() != count:
		return false
	unit.crew_ids = selected
	return true

static func release(unit: ShipUnit) -> void:
	unit.crew_ids.clear()


static func _can_row(person: FamilyPerson, tick: int) -> bool:
	return person.is_alive() and person.return_home_tick < 0 and person.age_years(tick) > MIN_ROWER_AGE
