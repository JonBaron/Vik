class_name ShipUnit
extends RefCounted
## A ship as seen by the game logic. Holds no scene nodes; the view maps id -> Node3D.
## A player's ships persist: back home they lie docked on land by the longhouse until the next voyage.

## Turns (months) a ship stays in port at its destination after the arrival event is resolved.
const PORT_TURNS: int = 3
## Turns (months) a ship rests on land at home before the next voyage.
const HOME_REST_TURNS: int = 4
## What a voyage is for: trade and exploration, or fishing near home (FishingRules).
const TASK_TRADE := "trade"
const TASK_FISH := "fish"
## Looking for a first farm. Not a voyage home, and not a trade.
const TASK_SEEK := "seek"
## Off to the market beyond the sea. The phases live on market_phase.
const TASK_MARKET := "market"
## Distance in tiles a sailship covers in one turn (month), measured along its route.
const SAIL_TILES_PER_TURN: float = 6.0
## Rowboats (1–2 rom, or any unrigged hull) cover fewer tiles per month.
const ROW_TILES_PER_TURN: float = 3.0
## From a founded farm, rowboats stay within this Chebyshev radius of home (home return exempt).
const ROWBOAT_LOCAL_RADIUS: int = 8
## Sail units mounted per rom on a new sailship (#116).
const SAIL_UNITS_PER_ROM: int = 6
## Rom at or below this are rowboats; 3+ with a rig are sailships.
const ROWBOAT_MAX_ROM: int = 2

## Birth tick is measured in the simulation calendar, not wall time.
var built_tick: int = -1
## Tick the current voyage began (built at sea or launched from home); -1 = unknown, use built_tick.
var launched_tick: int = -1
## Person IDs reserved during an active voyage; empty when home.
var crew_ids: Array[String] = []
var id: int = 0
var name: String = ""
var rom: int = 4
## Mast and standing rigging present. Starter færing and paid rowboats stay false.
var has_rig: bool = false
## Sail units currently mounted (sail inventory spent at build). Zero on rowboats.
var mounted_sails: int = 0
## Hull materials actually paid at build (planks/iron/ship_parts). Empty for gifts (#118).
var hull_invested: Dictionary = {}
## Engine-gifted starter færing: scrap returns no hull materials.
var is_gift: bool = false
var tile_pos: Vector2i = Vector2i(-1, -1)
## Same convention as Node3D.rotation.y: tile-space forward = (cos, -sin).
var heading_y: float = 0.0
## Corners of the last move, from the old tile to tile_pos inclusive. Not saved.
var last_route: Array[Vector2i] = []
## Frontier tile an exploring ship is heading for, or a fishing ship's fishing ground; kept across turns
## so it does not zigzag. (-1, -1) = none.
var explore_target: Vector2i = Vector2i(-1, -1)
## Index into GameSession.players; -1 for outside (homeless) ships.
var home_player_index: int = -1
var target_player_index: int = -1
var is_outside: bool = false
var task: String = TASK_TRADE
## Landings this voyage already tried for a site. Not saved; a loaded ship may try them again.
var seek_tried: Array[Vector2i] = []
## Frontier tiles the ship could not sail to. Cleared when the map grows. Not saved.
var seek_blocked: Array[Vector2i] = []
## Turns spent fishing on the fishing ground this voyage.
var fished_turns: int = 0
var voyage_traded: bool = false
var voyage_discovered: bool = false
var voyage_honor_paid: bool = false
var cargo: Dictionary = {}
## Empty while the ship is on an ordinary voyage. A market voyage uses to_edge, outbound, at_market, inbound, reentry.
var market_phase: String = ""
## Months already spent in the current off-map phase.
var market_months: int = 0
## The one sale and purchase at the market has been attempted.
var market_done: bool = false
## Edge tile this voyage leaves from and returns to.
var market_edge: Vector2i = Vector2i(-1, -1)
## Export and import decided at departure.
var market_plan: Dictionary = {}
## Silver a foreign ship carries for local trade. A home ship's silver stays on its owner.
var trade_silver: int = 0
## Scale in `cargo_capacity_for`: round(CARGO_BASE × rom^1.5). A færing stays at 10.
const CARGO_BASE := 10
var cargo_capacity: int = CARGO_BASE
var returning: bool = false
## Ship-arrived event; empty when none has been generated.
var event: Dictionary = {}
var event_resolved: bool = false
var stuck_turns: int = 0
## Lying on land at home (not at sea, occupies no water tile).
var docked: bool = false
## Turns left to stay put: in port at the destination, or resting at home while docked.
var port_turns: int = 0
## Appearance (wood type and plank seed, ornaments, colors) so the ship is rebuilt identically after a load.
var look: ShipLook = ShipLook.new()


func _init(p_id: int = 0, p_name: String = "", p_rom: int = 4) -> void:
	id = p_id
	name = p_name
	rom = p_rom
	cargo_capacity = cargo_capacity_for(rom)


## 1–2 rom, or any hull without a mast, rows. Sailships are 3+ rom with a rig.
func is_rowboat() -> bool:
	return rom <= ROWBOAT_MAX_ROM or not has_rig


static func is_rowboat_rom(rom_count: int) -> bool:
	return rom_count <= ROWBOAT_MAX_ROM


## Sail units required to fully rig a sailship of this size (0 for rowboat hulls).
static func sail_units_for(rom_count: int) -> int:
	if is_rowboat_rom(rom_count):
		return 0
	return maxi(rom_count, 1) * SAIL_UNITS_PER_ROM


## Mount a full sail set for this hull. No-op on rowboat rom.
func mount_full_rig() -> void:
	if is_rowboat_rom(rom):
		has_rig = false
		mounted_sails = 0
		return
	has_rig = true
	mounted_sails = sail_units_for(rom)


## Record hull materials paid for this ship (sails are tracked separately as mounted_sails).
func record_hull_investment(cost: Dictionary) -> void:
	hull_invested.clear()
	is_gift = false
	for rid in ["planks", "iron", "ship_parts"]:
		var amount := int(cost.get(rid, 0))
		if amount > 0:
			hull_invested[rid] = amount


## Materials returned when scrapping: 40% of hull investment (floor) plus all mounted sails (#118).
## Gifts return sails only (usually zero).
func scrap_refund() -> Dictionary:
	var out := {}
	if not is_gift:
		for rid in hull_invested:
			var got := int(floor(float(int(hull_invested[rid])) * BuildingConstants.SCRAP_HULL_FRACTION))
			if got > 0:
				out[rid] = got
	if mounted_sails > 0:
		out[ResourceConstants.Id.SAIL] = int(out.get(ResourceConstants.Id.SAIL, 0)) + mounted_sails
	return out


## Tiles covered this turn along the planned route.
## Sailships always use SAIL_TILES_PER_TURN. Rowboats use ROW_TILES_PER_TURN once the farm also
## owns a sailship; a lone færing keeps sail speed so seeking and early fishing stay viable (#116).
func tiles_per_turn(fleet_has_sailship: bool = false) -> float:
	if not is_rowboat():
		return SAIL_TILES_PER_TURN
	if task == TASK_SEEK or not fleet_has_sailship:
		return SAIL_TILES_PER_TURN
	return ROW_TILES_PER_TURN


func voyage_start_tick() -> int:
	return launched_tick if launched_tick >= 0 else built_tick


func has_event() -> bool:
	return not event.is_empty()


func has_pending_event() -> bool:
	return has_event() and not event_resolved


## Consume the one-time homecoming reward before unloading the cargo.
func complete_voyage_honor() -> int:
	if voyage_honor_paid or docked or is_outside:
		return 0
	voyage_honor_paid = true
	if voyage_traded:
		return 3
	if voyage_discovered:
		return 2
	if task == TASK_FISH and fished_turns > 0 and int(cargo.get("fish", 0)) > 0:
		return 1
	return 0


func cargo_total() -> int:
	var total := 0
	for rid in cargo:
		total += cargo[rid]
	return total


## Authoritative cargo capacity. 1 → 10, 2 → 28, 4 → 80, 8 → 226.
static func cargo_capacity_for(rom_count: int) -> int:
	var r := maxi(rom_count, 1)
	return maxi(1, roundi(float(CARGO_BASE) * pow(float(r), 1.5)))


## Share of the hold that is full, from 0 to 1.
func cargo_fill() -> float:
	if cargo_capacity <= 0:
		return 0.0
	return clampf(float(cargo_total()) / float(cargo_capacity), 0.0, 1.0)


## Barrels to show: the fill spread over the existing holds, never more than one per rom.
func cargo_holds() -> int:
	var total := cargo_total()
	if total <= 0:
		return 0
	var holds := maxi(rom, 1)
	var shown := ceili(cargo_fill() * float(holds))
	return clampi(shown, 1, holds)


## Add to cargo, clamped to cargo_capacity. Returns amount actually added.
func add_cargo(resource_id: String, amount: int) -> int:
	if not ResourceValues.is_cargo(resource_id):
		return 0
	var add: int = mini(amount, maxi(0, cargo_capacity - cargo_total()))
	if add <= 0:
		return 0
	cargo[resource_id] = cargo.get(resource_id, 0) + add
	return add


func set_heading_toward(to_tile: Vector2i) -> void:
	var d := to_tile - tile_pos
	if d != Vector2i.ZERO:
		heading_y = atan2(-d.y, d.x)


func to_dict() -> Dictionary:
	return {
		"id": id, "name": name, "rom": rom, "built_tick": built_tick, "launched_tick": launched_tick,
		"crew_ids": crew_ids.duplicate(),
		"tile_pos": [tile_pos.x, tile_pos.y], "heading_y": heading_y,
		"home_player_index": home_player_index, "target_player_index": target_player_index,
		"is_outside": is_outside, "cargo": cargo.duplicate(), "cargo_capacity": cargo_capacity,
		"returning": returning, "event": event.duplicate(true), "event_resolved": event_resolved,
		"stuck_turns": stuck_turns, "docked": docked, "port_turns": port_turns,
		"explore_target": [explore_target.x, explore_target.y],
		"task": task, "fished_turns": fished_turns,
		"voyage_traded": voyage_traded, "voyage_discovered": voyage_discovered,
		"voyage_honor_paid": voyage_honor_paid,
		"market_phase": market_phase,
		"market_months": market_months,
		"market_done": market_done,
		"market_edge": [market_edge.x, market_edge.y],
		"market_plan": market_plan.duplicate(),
		"trade_silver": trade_silver,
		"has_rig": has_rig, "mounted_sails": mounted_sails,
		"hull_invested": hull_invested.duplicate(), "is_gift": is_gift,
		"look": look.to_dict(),
	}


static func from_dict(d: Dictionary) -> ShipUnit:
	var u := ShipUnit.new(int(d.get("id", 0)), d.get("name", ""), int(d.get("rom", 4)))
	u.built_tick = int(d.get("built_tick", -1))
	u.launched_tick = int(d.get("launched_tick", -1))
	for person_id in d.get("crew_ids", []):
		u.crew_ids.append(str(person_id))
	var tp: Array = d.get("tile_pos", [-1, -1])
	u.tile_pos = Vector2i(int(tp[0]), int(tp[1]))
	u.heading_y = float(d.get("heading_y", 0.0))
	u.home_player_index = int(d.get("home_player_index", -1))
	u.target_player_index = int(d.get("target_player_index", -1))
	u.is_outside = d.get("is_outside", false)
	var cargo_in: Dictionary = d.get("cargo", {})
	for rid in cargo_in:
		if ResourceValues.is_cargo(str(rid)):
			u.cargo[str(rid)] = int(cargo_in[rid])
	u.market_phase = str(d.get("market_phase", ""))
	u.market_months = maxi(0, int(d.get("market_months", 0)))
	u.market_done = bool(d.get("market_done", false))
	var edge: Array = d.get("market_edge", [-1, -1])
	if edge.size() >= 2:
		u.market_edge = Vector2i(int(edge[0]), int(edge[1]))
	var plan: Dictionary = d.get("market_plan", {})
	u.market_plan = plan.duplicate()
	u.trade_silver = maxi(0, int(d.get("trade_silver", 0)))
	u.cargo_capacity = cargo_capacity_for(u.rom)
	u.returning = d.get("returning", false)
	u.event = _ints_from_json(d.get("event", {}))
	u.event_resolved = d.get("event_resolved", false)
	u.stuck_turns = int(d.get("stuck_turns", 0))
	u.docked = d.get("docked", false)
	u.port_turns = int(d.get("port_turns", 0))
	u.task = str(d.get("task", TASK_TRADE))
	u.fished_turns = int(d.get("fished_turns", 0))
	u.voyage_traded = bool(d.get("voyage_traded", false))
	u.voyage_discovered = bool(d.get("voyage_discovered", false))
	u.voyage_honor_paid = bool(d.get("voyage_honor_paid", true))
	var et: Array = d.get("explore_target", [-1, -1])
	u.explore_target = Vector2i(int(et[0]), int(et[1]))
	# Old saves had no rig fields: treat 3+ rom as already-rigged sailships, 1–2 as rowboats.
	if d.has("has_rig"):
		u.has_rig = bool(d.get("has_rig", false))
		u.mounted_sails = int(d.get("mounted_sails", 0))
	elif not is_rowboat_rom(u.rom):
		u.mount_full_rig()
	if d.has("hull_invested") or d.has("is_gift"):
		u.is_gift = bool(d.get("is_gift", false))
		var invested_in: Dictionary = d.get("hull_invested", {})
		for rid in invested_in:
			u.hull_invested[str(rid)] = int(invested_in[rid])
	elif u.rom <= FamilyCrew.STARTER_BOAT_ROM and not u.has_rig:
		u.is_gift = true
	else:
		# Legacy paid hull: assume standard hull cost was invested.
		u.record_hull_investment(BuildingConstants.get_ship_cost(u.rom, false))
	u.look = ShipLook.from_dict(d.get("look", {}))
	return u


## JSON reads every number as float; give whole numbers back as int.
static func _ints_from_json(value: Variant) -> Variant:
	if value is Dictionary:
		var out := {}
		for k in value:
			out[k] = _ints_from_json(value[k])
		return out
	if value is Array:
		return (value as Array).map(_ints_from_json)
	if value is float and value == floorf(value) and absf(value) < 1e15:
		return int(value)
	return value


func age_years(current_tick: int) -> float:
	return float(maxi(0, current_tick - built_tick)) / TurnClock.TICKS_PER_YEAR if built_tick >= 0 else 0.0
