extends RefCounted
class_name BuildingConstants
## Ship construction costs and helpers.
## Archaeological basis: Gokstad ship (rom≈8) used ~1500 iron rivets and large amounts of oak planks.
## All costs scale linearly with rom (rowing benches per side).

## Returns resource cost for building a ship of given rom.
## with_sail=true adds cloth for the sail.
static func get_ship_cost(rom: int, with_sail: bool = true) -> Dictionary:
	var cost := {
		"planks":     rom * 8,   # oak planks for hull strakes
		"iron":       rom * 6,   # iron rivets/nails (Gokstad ~1500, rom=8)
		"ship_parts": rom * 4,   # oars, rope, fittings
	}
	if with_sail:
		cost["cloth"] = rom * 3  # sail cloth
	return cost


## Returns the largest rom value the player can afford, or 0 if none.
static func max_affordable_rom(res: Dictionary, with_sail: bool = true) -> int:
	for r in [8, 7, 6, 5, 4, 3, 2]:
		var c := get_ship_cost(r, with_sail)
		var ok := true
		for rid in c:
			if res.get(rid, 0) < c[rid]:
				ok = false
				break
		if ok:
			return r
	return 0


static func get_ship_type_name(rom: int) -> String:
	if rom <= 2: return "Færing"
	if rom <= 4: return "Snekke"
	if rom <= 6: return "Knarr"
	return "Langskip"
