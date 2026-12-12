class_name ShipFleet
extends RefCounted
## All ships: players' fleets (at sea or docked at home) and outside visitors. The view maps ShipUnit.id -> Node3D.

## Emitted after a ship was removed (an outside visitor left the map).
signal ship_removed(unit: ShipUnit)

var ships: Array[ShipUnit] = []
var _next_id: int = 1


## New unit with a unique id; not added until add() is called.
func create(ship_name: String, rom: int, tile_pos: Vector2i, heading_y: float, target_player_index: int) -> ShipUnit:
	var unit := ShipUnit.new(_next_id, ship_name, rom)
	_next_id += 1
	unit.tile_pos = tile_pos
	unit.heading_y = heading_y
	unit.target_player_index = target_player_index
	return unit


func add(unit: ShipUnit) -> ShipUnit:
	ships.append(unit)
	return unit


func get_ship(ship_id: int) -> ShipUnit:
	for unit in ships:
		if unit.id == ship_id:
			return unit
	return null


func remove(unit: ShipUnit) -> void:
	var idx := ships.find(unit)
	if idx < 0:
		return
	ships.remove_at(idx)
	ship_removed.emit(unit)


func clear() -> void:
	ships.clear()
	# A new game starts at id 1. Wreck rolls are hashed with the ship id, so a second game in the
	# same process must hand out the same ids or the same seed tells a different story.
	_next_id = 1


func next_id() -> int:
	return _next_id


## Loaded ships; ids keep counting after the highest saved one.
func restore(units: Array[ShipUnit], saved_next_id: int) -> void:
	ships.clear()
	_next_id = maxi(1, saved_next_id)
	for unit in units:
		ships.append(unit)
		_next_id = maxi(_next_id, unit.id + 1)


func occupied_tiles() -> Array:
	var out: Array = []
	for unit in ships:
		if not unit.docked and unit.tile_pos.x >= 0 and unit.tile_pos.y >= 0:
			out.append(unit.tile_pos)
	return out


## Largest rom among AI chieftains' ships (outside ships excluded). 0 if none.
## The next ship built by any AI must be larger than this.
func max_ai_rom() -> int:
	var max_rom := 0
	for unit in ships:
		if not unit.is_outside:
			max_rom = maxi(max_rom, unit.rom)
	return max_rom
