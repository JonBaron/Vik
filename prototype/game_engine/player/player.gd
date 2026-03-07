extends RefCounted
class_name Player
## Domain model for a game player. Holds session metadata and runtime game state.
## Replaces Dictionary-based player entries in GameSession and GameState.

# --- Session metadata (set at game start, rarely changes) ---
var id: String = ""
var is_human: bool = false
var display_name: String = ""
var color_index: int = 0

# --- Runtime game state ---
var resources: Dictionary = {}
var langhus_population: int = 0
var active_langhus_slots: Dictionary = {}
var bases: Array = []
var ships: Array = []
var land_units: Array = []


func _init(
	p_id: String,
	p_is_human: bool = false,
	p_display_name: String = "",
	p_color_index: int = 0
) -> void:
	id = p_id
	is_human = p_is_human
	display_name = p_display_name if not p_display_name.is_empty() else p_id
	color_index = p_color_index


## Initialize resources dict with all resource types at 0. Call after Resources registry is ready.
func init_resources(resource_ids: Array) -> void:
	resources.clear()
	for rid in resource_ids:
		resources[rid] = 0


## Get resource amount. Returns 0 if resource_id not in dict.
func get_resource(resource_id: String) -> int:
	return resources.get(resource_id, 0)


## Add resource. Emits no signal; caller (GameState) handles signals.
func add_resource(resource_id: String, amount: int) -> void:
	if resource_id in resources:
		resources[resource_id] += amount
	else:
		resources[resource_id] = amount


## Remove resource. Returns true if successful.
func remove_resource(resource_id: String, amount: int) -> bool:
	if resource_id not in resources:
		return false
	if resources[resource_id] < amount:
		return false
	resources[resource_id] -= amount
	return true


## Check if slot is active.
func is_slot_active(slot_id: String) -> bool:
	return active_langhus_slots.get(slot_id, false)


## Set slot active/inactive. Returns true if change was valid (capacity check is caller's responsibility).
func set_slot_active(slot_id: String, active: bool) -> void:
	if active:
		active_langhus_slots[slot_id] = true
	else:
		active_langhus_slots.erase(slot_id)


## Serialize for save/load. Returns dict compatible with apply_from_dict.
func to_dict() -> Dictionary:
	return {
		"id": id,
		"is_human": is_human,
		"name": display_name,
		"color_index": color_index,
		"resources": resources.duplicate(),
		"langhus_population": langhus_population,
		"active_langhus_slots": active_langhus_slots.duplicate(),
		"bases": bases.duplicate(),
		"ships": ships.duplicate(),
		"land_units": land_units.duplicate()
	}


## Create from session dict (id, is_human, name, color_index). Resources/slots initialized separately.
static func from_session_dict(d: Dictionary) -> Player:
	var pid: String = d.get("id", "")
	if pid.is_empty():
		return null
	return Player.new(
		pid,
		d.get("is_human", false),
		d.get("name", pid),
		d.get("color_index", 0)
	)
