class_name ShipProject
extends RefCounted
## One naust order per farm (#135). Materials in `reserved` are already removed from the stores.
## The hull is launched when `turns_left` reaches 0, not when the order is placed.


static func begin(rom: int, with_sail: bool, reserved: Dictionary, overrides: Dictionary) -> Dictionary:
	var turns := BuildingConstants.ship_build_turns(rom)
	return {
		"rom": rom,
		"with_sail": with_sail,
		"turns_left": turns,
		"total_turns": turns,
		"reserved": reserved.duplicate(),
		"overrides": overrides.duplicate(),
	}


## One month of work. A finished order stays at 0 until it is launched or cancelled.
static func tick(project: Dictionary) -> void:
	if project.is_empty():
		return
	var left := int(project.get("turns_left", 0))
	if left > 0:
		project["turns_left"] = left - 1


static func is_ready(project: Dictionary) -> bool:
	return not project.is_empty() and int(project.get("turns_left", 1)) <= 0


## Empty when the save has no project or the record cannot be a hull. Caller refunds a rejected record.
static func restore(raw: Variant) -> Dictionary:
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var data: Dictionary = raw
	if data.is_empty():
		return {}
	var rom := int(data.get("rom", 0))
	if rom < BuildingConstants.MIN_SHIP_ROM or rom > BuildingConstants.MAX_SHIP_ROM:
		return {}
	var turns_left := maxi(0, int(data.get("turns_left", 0)))
	var total := maxi(turns_left, int(data.get("total_turns", turns_left)))
	var reserved: Dictionary = {}
	var raw_reserved: Variant = data.get("reserved", {})
	if raw_reserved is Dictionary:
		for rid in raw_reserved:
			var amount := int(raw_reserved[rid])
			if amount > 0:
				reserved[str(rid)] = amount
	var overrides: Dictionary = {}
	var raw_overrides: Variant = data.get("overrides", {})
	if raw_overrides is Dictionary:
		overrides = (raw_overrides as Dictionary).duplicate()
	return {
		"rom": rom,
		"with_sail": bool(data.get("with_sail", true)),
		"turns_left": turns_left,
		"total_turns": total,
		"reserved": reserved,
		"overrides": overrides,
	}
