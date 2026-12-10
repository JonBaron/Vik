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


## Provisional gameplay progression, measured in elapsed simulation years.
## Large ships remain late-game, independent of the largest ship elsewhere.
const MIN_SHIP_ROM := 2

static func unlocked_ship_rom(elapsed_years: int) -> int:
	if elapsed_years < 10:
		return 2
	if elapsed_years < 20:
		return 3
	if elapsed_years < 35:
		return 4
	if elapsed_years < 50:
		return 5
	if elapsed_years < 70:
		return 6
	if elapsed_years < 90:
		return 7
	return 8

## First ship is always small. Grow capacity only when an additional boat is justified.
static func choose_ai_ship_rom(affordable: int, elapsed_years: int, owned_roms: Array, families: int) -> int:
	# Allow at most one vessel per two household units; crew accounting is a separate issue.
	if affordable < MIN_SHIP_ROM or owned_roms.size() >= maxi(0, families / 2):
		return 0
	if owned_roms.is_empty():
		return MIN_SHIP_ROM
	var ceiling := mini(affordable, unlocked_ship_rom(elapsed_years))
	# Prefer another small boat until there is already a meaningful local fleet.
	if owned_roms.size() < 2:
		return MIN_SHIP_ROM
	var largest := MIN_SHIP_ROM
	for rom in owned_roms:
		largest = maxi(largest, int(rom))
	return mini(ceiling, largest + 1)
