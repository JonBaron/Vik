extends "res://tests/test_suite.gd"
## AiSlotPlanner: which slot an idle AI family takes.

const FARMS: Array = ["SlotFarmer", "SlotFarmer2", "SlotFarmer3"]


func _run_tests() -> void:
	var values := {"crops": 0.3, "lumber": 0.5, "wool": 0.4, "bog_iron": 0.2, "honor": 0.1,
		"planks": 0.9, "cloth": 0.8, "iron": 0.7, "ship_parts": 0.6}
	var plenty := {"lumber": 10, "wool": 10, "bog_iron": 10}

	check_eq(AiSlotPlanner.pick_slot_for_idle({}, FARMS, plenty, values), "SlotCarpenter",
		"highest value with inputs in stock")
	check_eq(AiSlotPlanner.pick_slot_for_idle({}, FARMS, {}, values), "SlotLumber",
		"without inputs only raw slots, the most valuable first")
	check_eq(AiSlotPlanner.pick_slot_for_idle({"SlotLumber": true}, FARMS, {}, values), "SlotLumber2",
		"second slot for the same resource")
	check_eq(AiSlotPlanner.pick_slot_for_idle({}, FARMS, {"lumber": 2}, values), "SlotLumber",
		"refined slot needs a full turn of input")

	var food_first := values.duplicate()
	food_first["crops"] = 2.0
	check_eq(AiSlotPlanner.pick_slot_for_idle({}, FARMS, plenty, food_first), "SlotFarmer",
		"scarce food takes the first open farm")
	var farms_full := {"SlotFarmer": true, "SlotFarmer2": true, "SlotFarmer3": true}
	check(AiSlotPlanner.pick_slot_for_idle(farms_full, FARMS, plenty, food_first) not in ResourceConstants.FARMER_SLOTS,
		"no farm beyond the open ones")

	var all_active := {}
	for slot_id in ResourceConstants.SLOT_TO_RESOURCE_ID:
		all_active[slot_id] = true
	check_eq(AiSlotPlanner.pick_slot_for_idle(all_active, ResourceConstants.FARMER_SLOTS, plenty, values), "",
		"nothing left when every slot is active")
