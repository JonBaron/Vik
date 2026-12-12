class_name Workplace
extends RefCounted
## A built workplace is separate from the family staffing it. Logging is free.
## Every other slot is paid for once from the home store. Fishing needs a ship, not a building.

const FREE_SLOTS: Array[String] = ["SlotLumber", "SlotLumber2"]

const BUILD_COST: Dictionary = {
	"SlotFarmer": {"lumber": 4},
	"SlotFarmer2": {"lumber": 4},
	"SlotFarmer3": {"lumber": 4},
	"SlotFarmer4": {"lumber": 4},
	"SlotFarmer5": {"lumber": 4},
	"SlotFarmer6": {"lumber": 4},
	"SlotFarmer7": {"lumber": 4},
	"SlotFarmer8": {"lumber": 4},
	"SlotHearder": {"lumber": 6},
	"SlotBogiron": {"lumber": 4},
	"SlotCarpenter": {"lumber": 6},
	"SlotWeaver": {"lumber": 6, "planks": 2},
	"SlotSmith": {"lumber": 8, "planks": 4},
	"SlotShipbuilder": {"lumber": 10, "planks": 6},
	"SlotSailmaker": {"lumber": 6, "planks": 4},
}


static func is_known(slot_id: String) -> bool:
	return ResourceConstants.SLOT_TO_RESOURCE_ID.has(slot_id)


static func is_free(slot_id: String) -> bool:
	return slot_id in FREE_SLOTS


static func is_built(player: Player, slot_id: String) -> bool:
	return player != null and bool(player.built_workplaces.get(slot_id, false))


static func can_staff(player: Player, slot_id: String) -> bool:
	return player != null and (is_free(slot_id) or is_built(player, slot_id))


static func cost_of(slot_id: String) -> Dictionary:
	var raw: Dictionary = BUILD_COST.get(slot_id, {})
	var cost := {}
	for rid in raw:
		cost[str(rid)] = int(raw[rid])
	return cost


## Pay and record the workplace. Does not staff it. A refusal changes nothing.
static func try_build(player: Player, slot_id: String) -> String:
	if player == null:
		return PlayerCommand.INVALID_OWNER
	if not player.settlement_founded:
		return PlayerCommand.UNAVAILABLE
	if not is_known(slot_id):
		return PlayerCommand.UNKNOWN_ID
	if is_free(slot_id) or is_built(player, slot_id):
		return PlayerCommand.DUPLICATE
	var cost := cost_of(slot_id)
	var reason := PlayerCommand.check_spend(player.resources, cost)
	if reason != PlayerCommand.OK:
		return reason
	for rid in cost:
		player.remove_resource(str(rid), int(cost[rid]))
	player.built_workplaces[slot_id] = true
	return PlayerCommand.OK


## Old founded farms already had every open workplace. `open_farms` is the farms that population may use.
static func migrate_legacy(player: Player, open_farms: Array) -> void:
	if player == null or not player.settlement_founded:
		return
	for slot_id in ResourceConstants.SLOT_TO_RESOURCE_ID:
		if is_free(slot_id):
			continue
		var farm_closed: bool = false
		if slot_id in ResourceConstants.FARMER_SLOTS:
			farm_closed = not open_farms.has(slot_id)
		if farm_closed and not player.is_slot_active(slot_id):
			continue
		player.built_workplaces[slot_id] = true
