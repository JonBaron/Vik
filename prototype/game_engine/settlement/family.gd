class_name Family
extends RefCounted
## One household in a longhouse: the unit of langhus population. A workplace (langhus slot) is
## held by a whole family. Members are person kinds understood by the people renderer
## ("man", "woman", "boy", "girl", "toddler", "elder_man", "elder_woman"); `looks_seed` fixes their looks.

var looks_seed: int = 0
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
	return {"seed": looks_seed, "members": members.duplicate(), "slot_id": slot_id}


static func from_dict(d: Dictionary) -> Family:
	var f := Family.new()
	f.looks_seed = int(d.get("seed", 0))
	for m in d.get("members", []):
		f.members.append(String(m))
	f.slot_id = String(d.get("slot_id", ""))
	return f
