class_name ShipwreckCrewOutcomes
extends RefCounted
## Provisional gameplay value, not a historical survival estimate.
const SURVIVAL_CHANCE := 0.45
const RETURN_DELAY_TICKS := 3

static func resolve(unit: ShipUnit, owner: Player, tick: int, world_seed: int,
		survival_chance: float = SURVIVAL_CHANCE) -> Dictionary:
	var result := {"survived": [], "died": [], "unknown": [], "already_dead": []}
	var seen := {}
	for id in unit.crew_ids:
		if seen.has(id):
			continue
		seen[id] = true
		var person := FamilyCrew.find_person(owner, id)
		if person == null:
			result.unknown.append(id)
			continue
		if not person.is_alive():
			result.already_dead.append(id)
			continue
		var rng := RandomNumberGenerator.new()
		rng.seed = ("%d:%d:%d:%s:survival" % [world_seed, tick, unit.id, id]).hash()
		if rng.randf() < clampf(survival_chance, 0.0, 1.0):
			person.return_home_tick = tick + RETURN_DELAY_TICKS
			result.survived.append(id)
		else:
			person.death_tick = tick
			person.death_cause = "shipwreck"
			person.death_ship_id = unit.id
			person.return_home_tick = -1
			var partner := FamilyCrew.find_person(owner, person.partner_id)
			if partner and partner.partner_id == person.id:
				partner.partner_id = ""
			person.partner_id = ""
			result.died.append(id)
	if owner:
		for family in owner.families:
			family.refresh_members(tick)
	return result

## Return surviving people after a short abstract rescue journey, independent of rendering.
static func process_returns(owner: Player, tick: int) -> Array[String]:
	var returned: Array[String] = []
	for family in owner.families:
		for person in family.people:
			if person.is_alive() and person.return_home_tick >= 0 and person.return_home_tick <= tick:
				person.return_home_tick = -1
				returned.append(person.id)
	return returned
