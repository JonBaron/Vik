extends RefCounted
class_name PlayerConstants
## Type-safe constants for player IDs and langhus slots.
## Aligned with game_state.gd and resource_constants.gd.

# --- Player ID constants ---
class Id:
	const HUMAN := "human"
	
	static func ai(index: int) -> String:
		return "ai_%d" % index


# --- Langhus slot IDs (node names). Use these instead of raw strings. ---
class LanghusSlot:
	const FARMER := "SlotFarmer"
	const FARMER2 := "SlotFarmer2"
	const FARMER3 := "SlotFarmer3"
	const LUMBER := "SlotLumber"
	const LUMBER2 := "SlotLumber2"
	const WEAVER := "SlotWeaver"
	const SAILMAKER := "SlotSailmaker"
	const CARPENTER := "SlotCarpenter"
	const HEARDER := "SlotHearder"
	const BOGIRON := "SlotBogiron"
	const SMITH := "SlotSmith"
	const SHIPBUILDER := "SlotShipbuilder"
