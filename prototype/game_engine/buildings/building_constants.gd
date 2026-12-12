extends RefCounted
class_name BuildingConstants
## Ship construction costs and helpers.
## Archaeological basis: Gokstad ship (rom≈8) used ~1500 iron rivets and large amounts of oak planks.
## All costs scale linearly with rom (rowing benches per side).

## Returns resource cost for building a ship of given rom.
## with_sail / wants_rig: sailships (3+ rom) pay sail units (not cloth). Rowboats are hull-only.
static func get_ship_cost(rom: int, with_sail: bool = true) -> Dictionary:
	var cost := {
		"planks":     rom * 8,   # oak planks for hull strakes
		"iron":       rom * 6,   # iron rivets/nails (Gokstad ~1500, rom=8)
		"ship_parts": rom * 4,   # oars, rope, fittings
	}
	if with_sail and not ShipUnit.is_rowboat_rom(rom):
		cost[ResourceConstants.Id.SAIL] = ShipUnit.sail_units_for(rom)
	return cost


## True when this rom is built as a sailship (pays and mounts sail units).
static func ship_wants_rig(rom: int, with_sail: bool = true) -> bool:
	return with_sail and not ShipUnit.is_rowboat_rom(rom)


## Fraction of invested hull materials returned when scrapping a paid ship (#118).
const SCRAP_HULL_FRACTION: float = 0.4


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
## crew_households: people older than 13 who can row (FamilyCrew.crew_households). The whole
## fleet, the new ship included, must be crewable at once; otherwise the size steps down, or 0.
static func choose_ai_ship_rom(affordable: int, elapsed_years: int, owned_roms: Array, crew_households: int) -> int:
	if affordable < MIN_SHIP_ROM:
		return 0
	var rom := MIN_SHIP_ROM
	# Prefer another small boat until there is already a meaningful local fleet.
	if owned_roms.size() >= 2:
		var largest := MIN_SHIP_ROM
		for r in owned_roms:
			largest = maxi(largest, int(r))
		rom = mini(mini(affordable, unlocked_ship_rom(elapsed_years)), largest + 1)
	var fleet_crew := 0
	for r in owned_roms:
		fleet_crew += FamilyCrew.required_count(int(r))
	while rom >= MIN_SHIP_ROM and fleet_crew + FamilyCrew.required_count(rom) > crew_households:
		rom -= 1
	return rom if rom >= MIN_SHIP_ROM else 0
