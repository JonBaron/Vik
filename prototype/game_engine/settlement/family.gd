class_name Family
extends RefCounted
## One household in a longhouse: the unit of langhus population. A workplace (langhus slot) is
## held by a whole family. Members are person kinds understood by the people renderer
## ("man", "woman", "boy", "girl", "toddler", "elder_man", "elder_woman"); `looks_seed` fixes their looks.

var looks_seed: int = 0
var family_id: String = ""
var people: Array[FamilyPerson] = []
var person_serial: int = 0
var members: Array[String] = []
## Langhus slot this family works, or "" when idle.
var slot_id: String = ""


static func generate(p_seed: int) -> Family:
	var f := Family.new()
	f.looks_seed = p_seed
	var rng := RandomNumberGenerator.new()
	rng.seed = p_seed
	f.members.append_array(["man", "woman"])
	var children: int = [0, 1, 2, 2, 3, 3, 4][rng.randi() % 7]
	for i in children:
		var r := rng.randf()
		f.members.append("toddler" if r < 0.2 else ("boy" if r < 0.6 else "girl"))
	if rng.randf() < 0.3:
		f.members.append("elder_woman" if rng.randf() < 0.6 else "elder_man")
	return f


func to_dict() -> Dictionary:
	var records: Array = []
	for person in people:
		records.append(person.to_dict())
	return {"seed": looks_seed, "members": members.duplicate(), "slot_id": slot_id,
		"family_id": family_id, "person_serial": person_serial, "people": records}


static func from_dict(d: Dictionary) -> Family:
	var f := Family.new()
	f.looks_seed = int(d.get("seed", 0))
	for m in d.get("members", []):
		f.members.append(String(m))
	f.slot_id = String(d.get("slot_id", ""))
	f.family_id = str(d.get("family_id", ""))
	for record in d.get("people", []):
		if record is Dictionary:
			f.people.append(FamilyPerson.from_dict(record))
	f.person_serial = maxi(int(d.get("person_serial", 0)), f.people.size())
	return f


## Migrate old kind-only households once; existing economic population is unchanged.
func ensure_people(home: String, tick: int) -> void:
	if not family_id.is_empty():
		return
	family_id = "%s:%d" % [home, looks_seed]
	var rng := RandomNumberGenerator.new()
	rng.seed = looks_seed
	var mother: FamilyPerson = null
	var father: FamilyPerson = null
	var year := TurnClock.TICKS_PER_YEAR
	for kind in members:
		var age := rng.randi_range(25, 38)
		if kind == "toddler":
			age = rng.randi_range(0, 2)
		elif kind in ["boy", "girl"]:
			age = rng.randi_range(4, 12)
		elif kind.begins_with("elder"):
			age = rng.randi_range(60, 72)
		var sex := "female" if kind in ["woman", "girl", "elder_woman"] else "male"
		if kind == "toddler":
			sex = "female" if rng.randf() < 0.5 else "male"
		var child := age < 18
		var p := add_person(tick - age * year, sex, home, mother if child else null, father if child else null)
		if kind == "woman":
			mother = p
		elif kind == "man":
			father = p
	if mother and father:
		mother.partner_id = father.id
		father.partner_id = mother.id
	refresh_members(tick)

func add_person(born: int, sex: String, home: String, mother: FamilyPerson = null, father: FamilyPerson = null) -> FamilyPerson:
	var p := FamilyPerson.create("%s/%d" % [family_id, person_serial], born, sex, family_id, home, mother, father)
	person_serial += 1
	people.append(p)
	return p

func refresh_members(tick: int) -> void:
	members.clear()
	for p in people:
		if p.is_alive():
			members.append(p.kind_at(tick))
