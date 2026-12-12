class_name SettlementWorkView
extends RefCounted
## What a farmstead shows of its work in the world: one workplace per kind of langhus slot, with the
## families working there and the stock of what they make, and the idle families in the yard.
## Data in, data out: WorldVillagePeople places the workplaces and people.

const ResourceConstants = preload("res://game_engine/economy/resource_constants.gd")

## Workplaces: id, sign title, resource made there and the building (BuildingGenerator function) it has.
const WORKPLACES: Array[Dictionary] = [
	{"id": "farm", "title": "Åker", "resource": "crops", "building": "aker"},
	{"id": "forest", "title": "Skog", "resource": "lumber", "building": "hogst"},
	{"id": "sheep", "title": "Sauekve", "resource": "wool", "building": "sauekve"},
	{"id": "bog", "title": "Myr", "resource": "bog_iron", "building": "myrmalm"},
	{"id": "smithy", "title": "Smie", "resource": "iron", "building": "smie"},
	{"id": "loom", "title": "Vevstue", "resource": "cloth", "building": "stue"},
	{"id": "carpenter", "title": "Snekker", "resource": "planks", "building": "stue"},
	{"id": "boatwright", "title": "Båtbygger", "resource": "ship_parts", "building": "naust"},
	{"id": "sailmaker", "title": "Seilmaker", "resource": "sail", "building": "langhus"},
]
## The sailmaker works beside the longhouse, so that workplace's sign is the house sign.
const LONGHOUSE_WORKPLACE := "sailmaker"
## Youngest age that goes to work.
const WORK_AGE: float = 15.0
## The eight tiles around the middle of the farm's 3x3 tiles, clockwise from north (-z).
const RING_TILES: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1),
	Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1)]


## Tile of every workplace (offset from the middle tile): the sailmaker in the middle by the
## longhouse, the boatwright on the ring tile toward the sea (index into RING_TILES), the others
## clockwise from there in WORKPLACES order.
static func tile_layout(sea_tile: int) -> Dictionary:
	var out := {"sailmaker": Vector2i.ZERO, "boatwright": RING_TILES[posmod(sea_tile, RING_TILES.size())]}
	var k := 1
	for w in WORKPLACES:
		if out.has(w.id):
			continue
		out[w.id] = RING_TILES[posmod(sea_tile + k, RING_TILES.size())]
		k += 1
	return out


## Ring tile (index into RING_TILES) toward the lowest ground two tiles out from the middle: the sea side.
static func sea_tile(ground: Callable, center: Vector2, tile_size: float) -> int:
	var sea := 0
	var lowest := INF
	for k in RING_TILES.size():
		var p := center + Vector2(RING_TILES[k]) * tile_size * 2.0
		var h: float = ground.call(p.x, p.y)
		if h < lowest:
			lowest = h
			sea = k
	return sea


## Free logging is always shown. The longhouse is always shown. Paid workplaces only when built.
## Sailmaker work uses the longhouse mesh; its established look is gated separately for signs.
static func is_visible_workplace(player: Player, workplace_id: String) -> bool:
	if workplace_id == "forest" or workplace_id == LONGHOUSE_WORKPLACE:
		return true
	if player == null:
		return false
	if workplace_id == "farm":
		return built_farmer_count(player) > 0
	for slot_id in ResourceConstants.SLOT_TO_RESOURCE_ID:
		if workplace_of(slot_id) != workplace_id:
			continue
		if Workplace.is_built(player, slot_id):
			return true
	return false


## How many farmer slots are paid for (one field grows with this count).
static func built_farmer_count(player: Player) -> int:
	if player == null:
		return 0
	var n := 0
	for slot_id in ResourceConstants.FARMER_SLOTS:
		if Workplace.is_built(player, slot_id):
			n += 1
	return n


## True when the sailmaker workplace is paid for (house sign may list sail stock).
static func sailmaker_established(player: Player) -> bool:
	return player != null and Workplace.is_built(player, PlayerConstants.LanghusSlot.SAILMAKER)


## Buildings of the farm for SettlementGenerator.layout_tiles: [{function, tile, workplace, ...}].
## Without a player, every workplace is planned (legacy / tools). With a player, only visible ones.
static func building_plan(sea_tile: int, player: Player = null) -> Array:
	var tiles := tile_layout(sea_tile)
	var out: Array = []
	for w in WORKPLACES:
		if player != null and not is_visible_workplace(player, w.id):
			continue
		var item := {"function": w.building, "tile": tiles[w.id], "workplace": w.id}
		if w.id == "farm":
			item["capacity"] = maxi(1, built_farmer_count(player)) if player != null else 1
		elif w.id == "forest":
			item["capacity"] = 1
		var overrides: Dictionary = {}
		if player != null:
			overrides.merge(BuildingPaint.overrides_for(player, hash([w.id, player.id])))
		if w.id == LONGHOUSE_WORKPLACE:
			var level := 1
			if player != null:
				level = maxi(1, player.longhouse_level)
			overrides["length"] = LonghouseAppearance.length_for_level(level)
		if not overrides.is_empty():
			item["overrides"] = overrides
		out.append(item)
	return out


## Workplace id of a langhus slot ("" for an unknown slot).
static func workplace_of(slot_id: String) -> String:
	var rid: String = ResourceConstants.SLOT_TO_RESOURCE_ID.get(slot_id, "")
	for w in WORKPLACES:
		if w.resource == rid:
			return w.id
	return ""


## Position of a slot among the slots of its workplace (SlotFarmer3 -> 2), so workers keep their place.
static func slot_index(slot_id: String) -> int:
	var workplace := workplace_of(slot_id)
	var i := 0
	for s in ResourceConstants.SLOT_TO_RESOURCE_ID:
		if s == slot_id:
			return i
		if workplace_of(s) == workplace:
			i += 1
	return -1


## One row per workplace, in WORKPLACES order: {id, title, resource, workers, stock}.
static func rows(active_slots: Dictionary, resources: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for w in WORKPLACES:
		var workers := 0
		for slot_id in active_slots:
			if active_slots[slot_id] and workplace_of(slot_id) == w.id:
				workers += 1
		out.append({"id": w.id, "title": w.title, "resource": w.resource, "workers": workers,
			"stock": int(resources.get(w.resource, 0))})
	return out


## Sign text over a workplace: title and workers, then the stock with the resource's name.
static func sign_text(row: Dictionary) -> String:
	var res = Resources.get_by_id(row.resource)
	var name: String = res.name if res else row.resource
	var who := "ingen i arbeid" if row.workers == 0 else "%d i arbeid" % row.workers
	return "%s · %s\n%s %d" % [row.title, who, name, row.stock]


## Sign text over the longhouse: the chieftain and the families, then how many of them are idle.
static func house_text(chieftain: String, population: int, active_slots: Dictionary) -> String:
	var working := 0
	for slot_id in active_slots:
		if active_slots[slot_id]:
			working += 1
	var idle := maxi(0, population - working)
	var families := "1 familie" if population == 1 else "%d familier" % population
	var idle_line := "Ingen ledige" if idle == 0 else "%d ledige" % idle
	return "%s · %s\n%s" % [chieftain, families, idle_line]


## The family member who goes to work: the oldest man of working age at home, else the oldest woman.
## null when everyone of working age is away (at sea).
static func worker(people: Array[FamilyPerson], tick: int, away: Dictionary) -> FamilyPerson:
	var best: FamilyPerson = null
	for p in people:
		if not p.is_alive() or away.has(p.id) or p.return_home_tick >= 0 or p.age_years(tick) < WORK_AGE:
			continue
		if best == null or (p.sex == "male" and best.sex != "male") \
				or (p.sex == best.sex and p.birth_tick < best.birth_tick):
			best = p
	return best
