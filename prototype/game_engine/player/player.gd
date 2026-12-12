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
## Private map memory; observer rendering must never populate this.
var exploration := ExplorationKnowledge.new()
var langhus_population: int = 0
## House size. 0 while still at sea. Founding sets 1. Later levels are #184.
var longhouse_level: int = 0
var active_langhus_slots: Dictionary = {}
## Paid workplaces that exist even when nobody is staffing them. Logging is not listed; it is free.
var built_workplaces: Dictionary = {}
## Sticky AI investment target: workplace slot id, "longhouse", or "" (#188).
var ai_investment_goal: String = ""
## Naust order in progress. Empty when the yard is free. `reserved` is already out of `resources` (#135).
var ship_project: Dictionary = {}
## Households making up langhus_population (one Family per unit); kept in step by sync_families().
var families: Array[Family] = []
## Archived people from households removed by the economy.
var departed_people: Array[FamilyPerson] = []
## Families ever founded here; seeds the looks of the next one.
var family_serial: int = 0
var bases: Array = []
## Ids of this player's ShipUnits (GameState.fleet); kept by GameState.register_ship / restore_fleet.
var ships: Array = []
var land_units: Array = []
## False while this player is still at sea looking for a first farm. The autoload human starts founded.
var settlement_founded: bool = true
## Turn the farm was founded. -1 while still seeking. 0 for a farm that was already there when the save was old.
var founded_tick: int = 0
## Centers the command rejected for good. A ship that has not arrived yet is not listed.
var rejected_sites: Array[Vector2i] = []
## How often a founding was refused, by reason. Measurement only.
var founding_rejections: Dictionary = {}

# --- Society paint identity A/B (0–11). Legacy ship prefs stay in sync for the naust UI (#218). ---
var paint_color_a: int = -1
var paint_color_b: int = -1
var sail_color_1: int = 0
var sail_color_2: int = 0
var top_strake_color: int = 0
var stem_ornament_color: int = 0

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


## Assign stable A/B paint identity for a new session. Does not use the game RNG.
func init_ship_colors_random() -> void:
	PlayerPaintIdentity.assign_new(self)


## Set slot active/inactive. Returns true if change was valid (capacity check is caller's responsibility).
func set_slot_active(slot_id: String, active: bool) -> void:
	if active:
		active_langhus_slots[slot_id] = true
	else:
		active_langhus_slots.erase(slot_id)


## Families after bringing them in step with langhus_population and the active slots.
func get_families() -> Array[Family]:
	sync_families()
	return families


## One family per unit of population: new families are founded or the idle ones leave first;
## each active slot is held by one family.
func sync_families() -> void:
	while families.size() < langhus_population:
		families.append(Family.generate(("%s#%d" % [id, family_serial]).hash()))
		family_serial += 1
	while families.size() > maxi(langhus_population, 0):
		var leaving := families.size() - 1
		for i in range(families.size() - 1, -1, -1):
			if families[i].slot_id.is_empty():
				leaving = i
				break
		departed_people.append_array(families[leaving].people)
		families.remove_at(leaving)
	var held := {}
	for f in families:
		if not f.slot_id.is_empty() and (not is_slot_active(f.slot_id) or held.has(f.slot_id)):
			f.slot_id = ""
		if not f.slot_id.is_empty():
			held[f.slot_id] = true
	for slot_id in active_langhus_slots:
		if held.has(slot_id):
			continue
		for f in families:
			if f.slot_id.is_empty():
				f.slot_id = slot_id
				break


## Family working `slot_id`, or null.
func family_for_slot(slot_id: String) -> Family:
	for f in get_families():
		if f.slot_id == slot_id:
			return f
	return null


func departed_people_to_array() -> Array:
	var out: Array = []
	for person in departed_people:
		out.append(person.to_dict())
	return out


func departed_people_from_array(records: Array) -> void:
	departed_people.clear()
	for record in records:
		if record is Dictionary:
			departed_people.append(FamilyPerson.from_dict(record))


func families_to_array() -> Array:
	var out: Array = []
	for f in families:
		out.append(f.to_dict())
	return out


func families_from_array(arr: Array, serial: int) -> void:
	families.clear()
	for d in arr:
		if d is Dictionary:
			families.append(Family.from_dict(d))
	family_serial = maxi(serial, families.size())
	sync_families()


## Remember a site the command refused. The seeker will not sail back to it.
func note_site_rejection(center: Vector2i, reason: String) -> void:
	if center not in rejected_sites:
		rejected_sites.append(center)
	founding_rejections[reason] = int(founding_rejections.get(reason, 0)) + 1


## Old saves staffed SlotJarl. That seat is the sailmaker now; honor is not a workplace.
func migrate_legacy_slots() -> void:
	if active_langhus_slots.has("SlotJarl"):
		if active_langhus_slots["SlotJarl"]:
			active_langhus_slots["SlotSailmaker"] = true
		active_langhus_slots.erase("SlotJarl")
	for family in families:
		if family.slot_id == "SlotJarl":
			family.slot_id = "SlotSailmaker"
	if not resources.has(ResourceConstants.Id.SAIL):
		resources[ResourceConstants.Id.SAIL] = 0


## Serialize for save/load. Returns dict compatible with apply_from_dict.
func to_dict() -> Dictionary:
	return {
		"id": id,
		"is_human": is_human,
		"name": display_name,
		"color_index": color_index,
		"paint_color_a": paint_color_a,
		"paint_color_b": paint_color_b,
		"sail_color_1": sail_color_1,
		"sail_color_2": sail_color_2,
		"top_strake_color": top_strake_color,
		"stem_ornament_color": stem_ornament_color,
		"naust_preferred_rom": naust_preferred_rom,
		"resources": resources.duplicate(),
		"langhus_population": langhus_population,
		"active_langhus_slots": active_langhus_slots.duplicate(),
		"families": families_to_array(),
		"family_serial": family_serial,
		"departed_people": departed_people_to_array(),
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
	p.paint_color_a = int(d.get("paint_color_a", -1))
	p.paint_color_b = int(d.get("paint_color_b", -1))
	p.sail_color_1 = d.get("sail_color_1", 0)
	p.sail_color_2 = d.get("sail_color_2", 0)
	p.top_strake_color = d.get("top_strake_color", 0)
	p.stem_ornament_color = d.get("stem_ornament_color", 0)
	p.naust_preferred_rom = clampi(d.get("naust_preferred_rom", 2), 2, 8)
	PlayerPaintIdentity.ensure(p)
	return p
