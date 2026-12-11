class_name FamilyCrew
extends RefCounted
## A sailing crew uses one adult man per household; a ship sails with ShipCrewSpec.crew.
## A færing (STARTER_BOAT_ROM) is sailed by one man, so a settlement of one family can fish and explore.
const STARTER_BOAT_ROM := 1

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

## Crew of ships that have been at sea a whole year: they neither marry nor father children this year.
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
	var busy_households := {}
	for pid in away:
		var person := find_person(owner, str(pid))
		if person:
			busy_households[person.household_id] = true
	# Selection does not allocate households or change economic state.
	for family in owner.families:
		if busy_households.has(family.family_id) or _has_rescue_absence(family):
			continue
		var eligible: Array[FamilyPerson] = []
		for person in family.people:
			var age := person.age_years(tick)
			if person.is_alive() and person.return_home_tick < 0 and person.sex == "male" and age >= 18.0 and age < 65.0 and not away.has(person.id):
				eligible.append(person)
		eligible.sort_custom(func(a, b): return a.id < b.id)
		if not eligible.is_empty():
			chosen.append(eligible[0].id)
		if chosen.size() >= count:
			break
	return chosen

## Households that could send a man to sea if no ship were out: the most crew the settlement can man at once.
static func crew_households(owner: Player, tick: int) -> int:
	if owner == null:
		return 0
	var no_ships: Array[ShipUnit] = []
	return select(owner, no_ships, tick, owner.families.size()).size()

static func assign(unit: ShipUnit, owner: Player, ships: Array[ShipUnit], tick: int) -> bool:
	var count := required_count(unit.rom)
	var selected := select(owner, ships, tick, count)
	if selected.size() != count:
		return false
	unit.crew_ids = selected
	return true

static func release(unit: ShipUnit) -> void:
	unit.crew_ids.clear()


static func _has_rescue_absence(family: Family) -> bool:
	for person in family.people:
		if person.is_alive() and person.return_home_tick >= 0:
			return true
	return false
