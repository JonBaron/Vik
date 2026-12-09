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
## Ids of this player's ShipUnits (GameState.fleet); kept by GameState.register_ship / restore_fleet.
var ships: Array = []
var land_units: Array = []

# --- Ship colors (0–11, ShipMaterials.TOP_STRAKE_COLORS). Set at new game, editable in naust. ---
var sail_color_1: int = 0
var sail_color_2: int = 0
var top_strake_color: int = 0
var stem_ornament_color: int = 0
## Finish this player tends to build with (ShipLook wood type: 0 light varnish … 8 black tar).
var preferred_wood_type: int = -1

# --- Naust UI: preferred ship size (rom 2–8) between dialog openings. ---
var naust_preferred_rom: int = 2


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


## Set ship colors to random values 0–11. Call when creating new game session.
func init_ship_colors_random() -> void:
	sail_color_1 = randi() % 12
	sail_color_2 = randi() % 12
	top_strake_color = randi() % 12
	stem_ornament_color = randi() % 12
	preferred_wood_type = ShipLook.random_wood_type()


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
		"sail_color_1": sail_color_1,
		"sail_color_2": sail_color_2,
		"top_strake_color": top_strake_color,
		"stem_ornament_color": stem_ornament_color,
		"preferred_wood_type": preferred_wood_type,
		"naust_preferred_rom": naust_preferred_rom,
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
	var p := Player.new(
		pid,
		d.get("is_human", false),
		d.get("name", pid),
		d.get("color_index", 0)
	)
	p.sail_color_1 = d.get("sail_color_1", 0)
	p.sail_color_2 = d.get("sail_color_2", 0)
	p.top_strake_color = d.get("top_strake_color", 0)
	p.stem_ornament_color = d.get("stem_ornament_color", 0)
	p.preferred_wood_type = int(d.get("preferred_wood_type", -1))
	p.naust_preferred_rom = clampi(d.get("naust_preferred_rom", 2), 2, 8)
	return p
