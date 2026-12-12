extends "res://tests/test_suite.gd"
## Sailmaker: wool's cloth becomes sail units. The old jarl seat loads as this slot.

const FARMS: Array = ["SlotFarmer", "SlotFarmer2", "SlotFarmer3"]


func _run_tests() -> void:
	check_eq(SettlementEconomy.sail_units(0), 0, "no cloth, no sail")
	check_eq(SettlementEconomy.sail_units(1), 0, "one cloth is not a sail")
	check_eq(SettlementEconomy.sail_units(2), 1, "two cloth make one sail")
	check_eq(SettlementEconomy.sail_units(3), 1, "a leftover cloth waits")
	check_eq(SettlementEconomy.sail_units(4), 2, "a month caps at two sails")
	check_eq(SettlementEconomy.sail_units(10), 2, "extra cloth does not raise the cap")
	check_eq(ResourceValues.get_base_silver_value("sail"), 8, "a sail is worth its two cloth")
	check_eq(ResourceValues.get_base_silver_value("cloth") * 2, 8, "cloth is 4 silver, and a sail is two cloth")
	check(ResourceValues.is_tradeable("sail"), "sail is a physical good")
	check(not ResourceValues.is_tradeable("honor"), "honor is still not goods")
	var parts = Resources.get_by_id("ship_parts")
	check(parts != null and not str(parts.description).contains("seil"), "ship parts are not sails")

	var pid := "human"
	var player := GameState.get_player(pid)
	player.langhus_population = 2
	player.built_workplaces["SlotSailmaker"] = true
	check(GameState.perform_action(pid, "langhus_slot_toggle", {"slot_id": "SlotSailmaker", "active": true}), "the sailmaker can be staffed")
	_sew(player, pid, 4, 0, 2, 0, "four cloth become two sails")
	_sew(player, pid, 3, 0, 1, 1, "three cloth become one sail")
	_sew(player, pid, 1, 5, 5, 1, "too little cloth changes nothing")
	_sew(player, pid, 0, 5, 5, 0, "an empty shelf changes nothing")
	check(GameState.perform_action(pid, "langhus_slot_toggle", {"slot_id": "SlotSailmaker", "active": false}), "the sailmaker can stand down")
	player.resources["cloth"] = 8
	var sails := player.get_resource("sail")
	GameState.economy._produce(pid)
	check_eq(player.get_resource("sail"), sails, "an idle sailmaker sews nothing")
	check_eq(player.get_resource("cloth"), 8, "idle cloth stays in store")

	var values := {"sail": 9.0, "cloth": 1.0, "crops": 0.2, "lumber": 0.2, "wool": 0.2, "bog_iron": 0.2,
		"planks": 0.2, "iron": 0.2, "ship_parts": 0.2, "honor": 5.0}
	check_eq(AiSlotPlanner.pick_slot_for_idle({}, FARMS, {"cloth": 4}, values), "SlotSailmaker", "AI sews when cloth is on hand")
	check(AiSlotPlanner.pick_slot_for_idle({}, FARMS, {"cloth": 1}, values) != "SlotSailmaker", "AI does not staff a sailmaker without cloth")
	check(AiSlotPlanner.pick_slot_for_idle({}, FARMS, {}, values) != "SlotSailmaker", "AI does not make honor or sail from nothing")

	GameState.apply_loaded_state({
		"tick_count": 4,
		"resources": {"cloth": 6, "crops": 8},
		"langhus_population": 2,
		"active_langhus_slots": ["SlotJarl", "SlotFarmer"],
		"family_states": {
			pid: {
				"population": 2,
				"slots": {"SlotJarl": true, "SlotFarmer": true},
				"families": [{"seed": 1, "members": ["man", "woman"], "slot_id": "SlotJarl", "family_id": "human:1", "people": []}],
				"serial": 1,
			},
		},
		"settlement_honor": {pid: 4},
		"fleet": {},
		"exploration": {},
	})
	player = GameState.get_player(pid)
	check(player.is_slot_active("SlotSailmaker"), "an old jarl seat loads as the sailmaker")
	check(not player.active_langhus_slots.has("SlotJarl"), "the jarl seat is gone")
	check_eq(player.get_families()[0].slot_id, "SlotSailmaker", "the household follows the seat")
	check_eq(player.get_resource("honor"), 4, "loaded honor is kept")
	check_eq(player.get_resource("sail"), 0, "a save without sails starts at zero")
	check_eq(player.get_resource("cloth"), 6, "loaded cloth is kept")
	var saved: Dictionary = player.to_dict()
	check(saved.resources.has("sail"), "sails are stored")
	check(saved.active_langhus_slots.has("SlotSailmaker"), "the sailmaker seat is stored")
	check(not saved.active_langhus_slots.has("SlotJarl"), "the jarl seat is not stored")
	GameState.economy._produce(pid)
	check_eq(player.get_resource("sail"), 2, "loaded cloth is sewn after load")
	check_eq(player.get_resource("cloth"), 2, "four cloth were used")
	check_eq(SettlementWorkView.workplace_of("SlotSailmaker"), SettlementWorkView.LONGHOUSE_WORKPLACE, "the sailmaker is mapped onto the longhouse")
	var row: Dictionary = {}
	for r in SettlementWorkView.rows(player.active_langhus_slots, player.resources):
		if r.id == "sailmaker":
			row = r
	check_eq(row.workers, 1, "the sign counts the sailmaker")
	check(SettlementWorkView.sign_text(row).begins_with("Seilmaker"), "the sign names the sailmaker")


func _sew(player: Player, pid: String, cloth: int, sails: int, want_sails: int, want_cloth: int, message: String) -> void:
	player.resources["cloth"] = cloth
	player.resources["sail"] = sails
	GameState.economy._produce(pid)
	check_eq(player.get_resource("sail"), want_sails, message)
	check_eq(player.get_resource("cloth"), want_cloth, message)
