class_name FamilyDemographics
extends RefCounted
## Annual, deterministic demographic pass over existing Player.families.
## The economy remains household-based. No dependency on GameState or rendering.
## Contacts are explicit: {home_id: [known_home_ids]}. Never read hidden world state.
const ADULT_AGE := 18.0
const MAX_MOTHER_AGE := 43.0
const BIRTH_CHANCE := 0.29
const MARRIAGE_CHANCE := 0.45
## Collective honor required to found another household. It is not spent.
## The founding household is exempt: lack of honor never removes a family.
const NEW_HOUSEHOLD_HONOR := 3

static func advance(players: Array, tick: int, contacts: Dictionary = {}, away: Dictionary = {}) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	var by_id: Dictionary = {}
	var households: Dictionary = {}
	var owners: Dictionary = {}
	var ordered: Array = players.duplicate()
	ordered.sort_custom(func(a, b): return a.id < b.id)
	for player in ordered:
		player.sync_families()
		for family in player.families:
			family.ensure_people(player.id, tick)
			households[family.family_id] = family
			owners[family.family_id] = player
			for person in family.people:
				by_id[person.id] = person
		for person in player.departed_people:
			by_id[person.id] = person
	if tick <= 0 or tick % TurnClock.TICKS_PER_YEAR != 0:
		return events
	var ids: Array = by_id.keys()
	ids.sort()
	# Deaths first, so the matching and birth passes only see living people.
	for pid in ids:
		var person: FamilyPerson = by_id[pid]
		if not person.is_alive() or not households.has(person.household_id):
			continue
		var linked: FamilyPerson = by_id.get(person.partner_id)
		if not person.partner_id.is_empty() and (linked == null or not linked.is_alive() or not households.has(linked.household_id)):
			person.partner_id = ""
		var age := person.age_years(tick)
		var risk := 0.008 if age >= 5.0 else 0.025
		if age >= 50.0:
			risk += pow((age - 50.0) / 35.0, 2.0) * 0.35
		if age >= 95.0 or _roll(person.id, tick, "death") < risk:
			person.death_tick = tick
			person.death_cause = "natural"
			person.return_home_tick = -1
			events.append({"type": "death", "person_id": person.id, "home_id": person.home_id, "tick": tick})
			var partner: FamilyPerson = by_id.get(person.partner_id)
			if partner and partner.is_alive():
				partner.partner_id = ""
			person.partner_id = ""
	# Match unmarried adults. Prefer mutually known other settlements; no omniscient AI.
	var women: Array[FamilyPerson] = []
	var men: Array[FamilyPerson] = []
	for pid in ids:
		var person: FamilyPerson = by_id[pid]
		if not person.is_alive() or not households.has(person.household_id) or not person.partner_id.is_empty() or away.has(person.id) or person.return_home_tick >= 0:
			continue
		var age := person.age_years(tick)
		if age < ADULT_AGE or age > 65.0:
			continue
		if person.sex == "female":
			women.append(person)
		else:
			men.append(person)
	for woman in women:
		if _roll(woman.id, tick, "marry") >= MARRIAGE_CHANCE:
			continue
		var best: FamilyPerson = null
		var best_score := -INF
		for man in men:
			if not man.partner_id.is_empty() or _close_kin(woman, man, by_id):
				continue
			if absf(woman.age_years(tick) - man.age_years(tick)) > 20.0:
				continue
			var cross := woman.home_id != man.home_id
			if _has_dependents(households[woman.household_id], woman, tick):
				continue
			if cross and not (man.home_id in contacts.get(woman.home_id, []) and woman.home_id in contacts.get(man.home_id, [])):
				continue
			var man_home: Player = owners[man.household_id]
			var forms_new := not _has_dependents(households[man.household_id], man, tick)
			if forms_new and not can_found_household(settlement_honor(man_home)):
				continue
			if forms_new and not Longhouse.has_room(man_home):
				continue
			var score := (2.0 if cross else 0.0) + _roll(woman.id + man.id, tick, "match")
			if score > best_score:
				best_score = score
				best = man
		if best == null:
			continue
		var old_woman: Family = households[woman.household_id]
		var old_man: Family = households[best.household_id]
		var owner: Player = owners[best.household_id]
		var new_family := Family.new()
		new_family.looks_seed = ("%s#%d" % [owner.id, owner.family_serial]).hash()
		owner.family_serial += 1
		new_family.family_id = "%s:%d" % [owner.id, new_family.looks_seed]
		# Reuse an existing household for remarriage with dependents; otherwise form a new one.
		var destination := old_man
		if not _has_dependents(old_man, best, tick) and not _has_dependents(old_woman, woman, tick):
			destination = new_family
			owner.families.append(destination)
			owner.langhus_population += 1
			households[destination.family_id] = destination
			owners[destination.family_id] = owner
			_move(best, old_man, destination, owner.id)
		_move(woman, old_woman, destination, owner.id)
		woman.partner_id = best.id
		best.partner_id = woman.id
		events.append({"type": "marriage", "person_id": woman.id, "partner_id": best.id, "home_id": owner.id, "tick": tick})
	# Births, at most one per mother per year, with a two-year minimum interval.
	for pid in ids:
		var mother: FamilyPerson = by_id[pid]
		if not mother.is_alive() or mother.sex != "female" or not households.has(mother.household_id):
			continue
		var age := mother.age_years(tick)
		if age < ADULT_AGE or age > MAX_MOTHER_AGE:
			continue
		var father: FamilyPerson = by_id.get(mother.partner_id)
		if father == null or not father.is_alive() or father.household_id != mother.household_id or away.has(father.id) or father.return_home_tick >= 0:
			continue
		if away.has(mother.id) or mother.return_home_tick >= 0:
			continue
		var family: Family = households[mother.household_id]
		var recent := false
		for child in family.people:
			if child.mother_id == mother.id and tick - child.birth_tick < 2 * TurnClock.TICKS_PER_YEAR:
				recent = true
		if recent or _roll(mother.id, tick, "birth") >= BIRTH_CHANCE:
			continue
		var sex := "female" if _roll(mother.id, tick, "sex") < 0.5 else "male"
		var child := family.add_person(tick, sex, mother.home_id, mother, father)
		events.append({"type": "birth", "person_id": child.id, "mother_id": mother.id, "father_id": father.id, "home_id": mother.home_id, "tick": tick})
	# Retire empty households while keeping dead individuals for genealogy.
	for player in ordered:
		for i in range(player.families.size() - 1, -1, -1):
			var family: Family = player.families[i]
			family.refresh_members(tick)
			if family.members.is_empty():
				player.departed_people.append_array(family.people)
				player.families.remove_at(i)
				player.langhus_population -= 1
		while player.active_langhus_slots.size() > player.langhus_population:
			var slots: Array = player.active_langhus_slots.keys()
			slots.sort()
			player.active_langhus_slots.erase(slots.back())
		player.sync_families()
	return events

static func can_found_household(honor: int) -> bool:
	return honor >= NEW_HOUSEHOLD_HONOR

static func settlement_honor(player: Player) -> int:
	if player == null:
		return 0
	return maxi(0, player.get_resource(ResourceConstants.Id.HONOR))

static func _move(person: FamilyPerson, source: Family, target: Family, home: String) -> void:
	if source == target:
		return
	source.people.erase(person)
	target.people.append(person)
	person.household_id = target.family_id
	person.home_id = home

static func _has_dependents(family: Family, adult: FamilyPerson, tick: int) -> bool:
	for person in family.people:
		if person.is_alive() and person.age_years(tick) < ADULT_AGE and (person.mother_id == adult.id or person.father_id == adult.id):
			return true
	return false

static func _close_kin(a: FamilyPerson, b: FamilyPerson, people: Dictionary) -> bool:
	if a.birth_family_id == b.birth_family_id:
		return true
	var aa := _ancestors(a, people)
	var bb := _ancestors(b, people)
	if aa.has(b.id) or bb.has(a.id):
		return true
	for ancestor in aa:
		if bb.has(ancestor):
			return true
	return false

static func _ancestors(person: FamilyPerson, people: Dictionary) -> Dictionary:
	var out := {}
	var frontier: Array[String] = [person.mother_id, person.father_id]
	for depth in range(2):
		var next: Array[String] = []
		for pid in frontier:
			if pid.is_empty() or out.has(pid):
				continue
			out[pid] = true
			var parent: FamilyPerson = people.get(pid)
			if parent:
				next.append_array([parent.mother_id, parent.father_id])
		frontier = next
	return out

static func _roll(id: String, tick: int, purpose: String) -> float:
	var rng := RandomNumberGenerator.new()
	rng.seed = ("%s:%d:%s" % [id, tick, purpose]).hash()
	return rng.randf()
