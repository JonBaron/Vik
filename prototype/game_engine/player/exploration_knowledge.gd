class_name ExplorationKnowledge
extends RefCounted
## Persistent observations, not references to the authoritative world.
const HOME_RADIUS := 4
const SHIP_RADIUS := 3
const UNKNOWN := ""
var _terrain: Dictionary = {}
var _visible: Dictionary = {}
var _settlements: Dictionary = {}
## Actual meetings are separate from sightings and do not reveal remote terrain.
var _contacts: Dictionary = {}

func terrain_at(pos: Vector2i) -> String:
	return _terrain.get(pos, UNKNOWN)

func is_discovered(pos: Vector2i) -> bool:
	return _terrain.has(pos)

func is_visible(pos: Vector2i) -> bool:
	return _visible.has(pos)

func begin_visibility() -> void:
	_visible.clear()

func discovered_count() -> int:
	return _terrain.size()

func known_tiles() -> Array:
	return _terrain.keys()

func known_settlements() -> Dictionary:
	return _settlements.duplicate(true)

## Only sample tiles inside actual observation radius; never copy the full map.
func reveal(world: Node, center: Vector2i, radius: int) -> void:
	if world == null or not is_instance_valid(world):
		return
	var size: int = world.grid_size
	if center.x < 0 or center.y < 0 or center.x >= size or center.y >= size:
		return
	for x in range(maxi(0, center.x - radius), mini(size, center.x + radius + 1)):
		for y in range(maxi(0, center.y - radius), mini(size, center.y + radius + 1)):
			var pos := Vector2i(x, y)
			if pos.distance_squared_to(center) <= radius * radius:
				_terrain[pos] = world.get_terrain_at(pos)
				_visible[pos] = true

## Bresenham matches the current movement engine's path validation.
static func route_tiles(start: Vector2i, finish: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var dx := absi(finish.x - start.x)
	var dy := absi(finish.y - start.y)
	var sx := 1 if start.x < finish.x else -1
	var sy := 1 if start.y < finish.y else -1
	var err := dx - dy
	var pos := start
	while true:
		out.append(pos)
		if pos == finish:
			return out
		var e2 := 2 * err
		if e2 > -dy:
			err -= dy
			pos.x += sx
		if e2 < dx:
			err += dx
			pos.y += sy
	return out

func discover_settlement(id: String, pos: Vector2i, tick: int) -> bool:
	if id.is_empty() or not is_visible(pos) or _settlements.has(id):
		return false
	_settlements[id] = {"x": pos.x, "y": pos.y, "first_seen_tick": tick}
	return true

## Contact conveys the other community's identity and reported home position, not its map.
## A reported location need not have been physically observed.
func record_contact(id: String, home: Vector2i, tick: int) -> bool:
	if id.is_empty() or home.x < 0 or home.y < 0 or tick < 0:
		return false
	if _contacts.has(id):
		return false
	_contacts[id] = {"x": home.x, "y": home.y, "first_contact_tick": tick}
	return true

func has_contact(id: String) -> bool:
	return _contacts.has(id)

func known_contacts() -> Dictionary:
	return _contacts.duplicate(true)

func to_dict() -> Dictionary:
	var tiles: Array = []
	var keys := _terrain.keys()
	keys.sort_custom(func(a, b): return a.x < b.x or (a.x == b.x and a.y < b.y))
	for pos in keys:
		tiles.append([pos.x, pos.y, _terrain[pos]])
	return {"tiles": tiles, "settlements": _settlements.duplicate(true), "contacts": _contacts.duplicate(true)}

func restore(data: Dictionary, size: int) -> void:
	_terrain.clear()
	_visible.clear()
	_settlements.clear()
	_contacts.clear()
	for row in data.get("tiles", []):
		if row is Array and row.size() == 3:
			var pos := Vector2i(int(row[0]), int(row[1]))
			if pos.x >= 0 and pos.y >= 0 and pos.x < size and pos.y < size:
				_terrain[pos] = str(row[2])
	var saved: Dictionary = data.get("settlements", {})
	for id in saved:
		var record: Dictionary = saved[id]
		var pos := Vector2i(int(record.get("x", -1)), int(record.get("y", -1)))
		if is_discovered(pos):
			_settlements[str(id)] = {"x": pos.x, "y": pos.y, "first_seen_tick": int(record.get("first_seen_tick", -1))}

	var saved_contacts: Dictionary = data.get("contacts", {})
	for id in saved_contacts:
		if not saved_contacts[id] is Dictionary:
			continue
		var record: Dictionary = saved_contacts[id]
		var pos := Vector2i(int(record.get("x", -1)), int(record.get("y", -1)))
		var tick := int(record.get("first_contact_tick", -1))
		if pos.x >= 0 and pos.y >= 0 and pos.x < size and pos.y < size:
			record_contact(str(id), pos, tick)
