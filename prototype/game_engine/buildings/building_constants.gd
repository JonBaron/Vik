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

## Paid ships are the naust range. A færing is spawned by the engine, not bought.
const MIN_SHIP_ROM := 2
const MAX_SHIP_ROM := 8


## Honor threshold to build this rom. Rowboats: 0. Sailships: 10 + 5×(rom−3). Honor is not spent (#119).
static func ship_honor_threshold(rom: int) -> int:
	if rom < 3 or ShipUnit.is_rowboat_rom(rom):
		return 0
	return 10 + 5 * (rom - 3)


## Largest rom the settlement's honor unlocks (at least a rowboat if materials allow).
static func max_rom_for_honor(honor: int) -> int:
	for r in range(MAX_SHIP_ROM, MIN_SHIP_ROM - 1, -1):
		if honor >= ship_honor_threshold(r):
			return r
	return MIN_SHIP_ROM


## Returns the largest rom value the player can afford in materials, or 0 if none.
static func max_affordable_rom(res: Dictionary, with_sail: bool = true) -> int:
	for r in range(MAX_SHIP_ROM, MIN_SHIP_ROM - 1, -1):
		var c := get_ship_cost(r, with_sail)
		var ok := true
		for rid in c:
			if res.get(rid, 0) < c[rid]:
				ok = false
				break
		if ok:
			return r
	return 0


## Months on the stocks. Plan2: a 2-rom hull and a 3-rom sailship take 2 months; 8 rom takes 6.
static func ship_build_turns(rom: int) -> int:
	return clampi(rom - 1, 2, 6)


static func get_ship_type_name(rom: int) -> String:
	if rom <= 2: return "Færing"
	if rom <= 4: return "Snekke"
	if rom <= 6: return "Knarr"
	return "Langskip"


## First paid ship is a rowboat. Later growth is honor + materials + crew, one step above the
## largest owned hull. prefer_rowboat keeps building fishing boats when food is tight (#119).
## crew_households: people older than 13 who can row (FamilyCrew.crew_households).
static func choose_ai_ship_rom(affordable: int, honor: int, owned_roms: Array, crew_households: int,
		prefer_rowboat: bool = false) -> int:
	if affordable < MIN_SHIP_ROM:
		return 0
	var cap := mini(affordable, max_rom_for_honor(honor))
	var rom := MIN_SHIP_ROM
	if prefer_rowboat:
		rom = MIN_SHIP_ROM
	elif owned_roms.is_empty():
		rom = MIN_SHIP_ROM
	else:
		var largest := 0
		var rowboats := 0
		for r in owned_roms:
			var rr := int(r)
			largest = maxi(largest, rr)
			if ShipUnit.is_rowboat_rom(rr):
				rowboats += 1
		if largest < MIN_SHIP_ROM:
			rom = MIN_SHIP_ROM
		elif prefer_rowboat or (rowboats < 1 and cap >= MIN_SHIP_ROM):
			rom = MIN_SHIP_ROM
		else:
			rom = mini(cap, maxi(largest + 1, MIN_SHIP_ROM))
			# Once fishing boats exist and honor allows, step into sailships.
			if rom < 3 and cap >= 3 and rowboats >= 1:
				rom = 3
	var fleet_crew := 0
	for r in owned_roms:
		fleet_crew += FamilyCrew.required_count(int(r))
	while rom >= MIN_SHIP_ROM and fleet_crew + FamilyCrew.required_count(rom) > crew_households:
		rom -= 1
	if rom >= 3 and honor < ship_honor_threshold(rom):
		rom = MIN_SHIP_ROM
		while rom >= MIN_SHIP_ROM and fleet_crew + FamilyCrew.required_count(rom) > crew_households:
			rom -= 1
	return rom if rom >= MIN_SHIP_ROM else 0
