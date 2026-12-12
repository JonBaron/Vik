class_name TeaserFarmFixture
extends RefCounted
## Deterministic "well-developed farm" state for the start-screen teaser only (#211).
## Uses real PlayerCommand / GameState APIs; does not change new-game founding rules.


const TARGET_LEVEL := 5
const TARGET_FAMILIES := 5
## Åker, sauekve, snekker, smie, naust — hogst is free and always visible.
const BUILT_SLOTS: Array[String] = [
	"SlotFarmer",
	"SlotHearder",
	"SlotCarpenter",
	"SlotSmith",
	"SlotShipbuilder",
]
## Four of five families at work; carpenter + naust stay built but empty (still visible).
const STAFFED_SLOTS: Array[String] = [
	"SlotLumber",
	"SlotFarmer",
	"SlotHearder",
	"SlotSmith",
]


## Expand the just-founded farm into the teaser showcase. Returns false if a step fails.
static func apply(player_id: String) -> bool:
	var player := GameState.get_player(player_id)
	if player == null or not player.settlement_founded:
		return false
	_credit_resources(player)
	for _i in range(TARGET_LEVEL - maxi(player.longhouse_level, 1)):
		if not bool(PlayerCommand.apply(player_id, "upgrade_longhouse").get("ok", false)):
			return false
	if player.longhouse_level < TARGET_LEVEL:
		return false
	GameState.set_player_langhus_population(player_id, TARGET_FAMILIES)
	player.sync_families()
	for slot_id in BUILT_SLOTS:
		if Workplace.is_built(player, slot_id):
			continue
		if not bool(PlayerCommand.apply(player_id, "build_workplace", {"slot_id": slot_id}).get("ok", false)):
			return false
	var previously: Array = player.active_langhus_slots.keys()
	for slot_id in previously:
		PlayerCommand.apply(player_id, "langhus_slot_toggle", {"slot_id": str(slot_id), "active": false})
	for slot_id in STAFFED_SLOTS:
		if not Workplace.can_staff(player, slot_id):
			continue
		PlayerCommand.apply(player_id, "langhus_slot_toggle", {"slot_id": slot_id, "active": true})
	player.sync_families()
	return (
		player.longhouse_level == TARGET_LEVEL
		and player.langhus_population == TARGET_FAMILIES
		and Workplace.is_built(player, "SlotFarmer")
		and Workplace.is_built(player, "SlotHearder")
		and Workplace.is_built(player, "SlotCarpenter")
		and Workplace.is_built(player, "SlotSmith")
		and Workplace.is_built(player, "SlotShipbuilder")
	)


static func _credit_resources(player: Player) -> void:
	var need: Dictionary = {}
	need[ResourceConstants.Id.LUMBER] = Longhouse.lumber_cost() * (TARGET_LEVEL - 1)
	for slot_id in BUILT_SLOTS:
		var cost := Workplace.cost_of(slot_id)
		for rid in cost:
			need[str(rid)] = int(need.get(str(rid), 0)) + int(cost[rid])
	for rid in need:
		player.resources[str(rid)] = maxi(player.get_resource(str(rid)), int(need[rid]))
