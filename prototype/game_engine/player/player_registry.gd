class_name PlayerRegistry
extends RefCounted
## All players' state (resources, langhus, ship colors), keyed by player id.

const Resources = preload("res://game_engine/economy/resources.gd")
const ResourceConstants = preload("res://game_engine/economy/resource_constants.gd")
const PlayerConstants = preload("res://game_engine/player/player_constants.gd")

const HUMAN_ID := PlayerConstants.Id.HUMAN

## Emitted only for the human player's resources (UI).
signal resources_changed(resource_id: String, amount: int)

var _players: Dictionary = {}


func ids() -> Array:
	return _players.keys()


func get_player(player_id: String) -> Player:
	return _players.get(player_id, null)


func get_human_id() -> String:
	for pid in _players:
		var p: Player = _players[pid]
		if p and p.is_human:
			return pid
	return HUMAN_ID


## Player who triggers turn advance (human if present, else first player). For AI-only mode.
func get_turn_trigger_id() -> String:
	var human := get_human_id()
	if _players.has(human):
		return human
	var keys := _players.keys()
	return keys[0] if keys.size() > 0 else "system"


## Player whose state the UI shows: the human, or the first player in AI-only observer mode.
func get_local_player() -> Player:
	return get_player(get_turn_trigger_id())


## Player id at GameSession.players index, or "" if out of range.
func id_at_index(player_index: int) -> String:
	if player_index < 0 or player_index >= GameSession.players.size():
		return ""
	var pl: Player = GameSession.players[player_index]
	return pl.id if pl else ""


## Display name for any player_id — looks up Norse name from GameSession, falls back to player_id.
func display_name(player_id: String) -> String:
	for p in GameSession.players:
		var pl: Player = p as Player
		if pl and pl.id == player_id:
			return pl.display_name
	return player_id


## Norse name of a player by GameSession.players index. "Fremmed skip" for outside ships (-1).
func name_at_index(player_index: int) -> String:
	if player_index == -1:
		return "Fremmed skip"
	if player_index < 0 or player_index >= GameSession.players.size():
		return "ai_%d" % player_index
	var pl: Player = GameSession.players[player_index]
	return pl.display_name if pl else ("ai_%d" % player_index)


# --- Resources ---


func get_resource(player_id: String, resource_id: String) -> int:
	var p := get_player(player_id)
	return p.get_resource(resource_id) if p else 0


func has_resources(player_id: String, cost: Dictionary) -> bool:
	for rid in cost:
		if get_resource(player_id, rid) < cost[rid]:
			return false
	return true


func add_resource(player_id: String, resource_id: String, amount: int) -> void:
	var p := get_player(player_id)
	if not p:
		return
	p.add_resource(resource_id, amount)
	if player_id == get_human_id():
		resources_changed.emit(resource_id, p.get_resource(resource_id))


func remove_resource(player_id: String, resource_id: String, amount: int) -> bool:
	var p := get_player(player_id)
	if not p:
		return false
	var ok := p.remove_resource(resource_id, amount)
	if ok and player_id == get_human_id():
		resources_changed.emit(resource_id, p.get_resource(resource_id))
	return ok


# --- Setup ---


func _all_resource_ids() -> Array:
	var out: Array = []
	for rt in Resources.get_all():
		out.append(rt.id)
	out.append("stone")  # Building resource, not in Resources registry
	return out


## Single human player with default start state (before a session exists).
func init_default() -> void:
	_players.clear()
	var human := Player.new(HUMAN_ID, true, "Spiller", 0)
	human.init_resources(_all_resource_ids())
	human.init_ship_colors_random()
	human.resources["stone"] = 20
	human.resources[ResourceConstants.Id.CROPS] = 10
	human.langhus_population = 3
	human.set_slot_active(PlayerConstants.LanghusSlot.FARMER, true)
	human.set_slot_active(PlayerConstants.LanghusSlot.FARMER2, true)
	human.set_slot_active(PlayerConstants.LanghusSlot.LUMBER, true)
	_players[HUMAN_ID] = human


## Rebuild entirely from GameSession so stale entries (e.g. "human" left over from init_default
## when launching in AI-only mode) are removed. Falls back to init_default without a session.
func rebuild_from_session() -> void:
	if not GameSession or GameSession.players.is_empty():
		init_default()
		return
	_players.clear()
	for session_player in GameSession.players:
		var p: Player = session_player as Player
		if not p or p.id.is_empty():
			continue
		var player := Player.new(p.id, p.is_human, p.display_name, p.color_index)
		player.init_resources(_all_resource_ids())
		player.sail_color_1 = p.sail_color_1
		player.sail_color_2 = p.sail_color_2
		player.top_strake_color = p.top_strake_color
		player.stem_ornament_color = p.stem_ornament_color
		player.preferred_wood_type = p.preferred_wood_type
		player.naust_preferred_rom = clampi(p.naust_preferred_rom, 2, 8)
		if p.id == HUMAN_ID:
			player.resources["stone"] = 20
			player.resources[ResourceConstants.Id.CROPS] = 10
		else:
			_randomize_ai_start_resources(player.resources)
		player.langhus_population = p.langhus_population if p.langhus_population > 0 else 3
		_players[p.id] = player


## Give AI player varied start resources to create trade incentives.
## crops: 8–12, raw: lumber/wool/bog_iron 0–6 each, refined: 0–3 each.
func _randomize_ai_start_resources(res: Dictionary) -> void:
	res[ResourceConstants.Id.CROPS] = randi_range(8, 12)
	# Raw: lumber, wool, bog_iron (2–4 types with 0–6 each)
	var raw_ids: Array[String] = [ResourceConstants.Id.LUMBER, ResourceConstants.Id.WOOL, ResourceConstants.Id.BOG_IRON]
	raw_ids.shuffle()
	var num_raw: int = randi_range(2, raw_ids.size())
	for i in range(num_raw):
		res[raw_ids[i]] = randi_range(0, 6)
	# Refined: planks, cloth, iron, ship_parts (0–3 each)
	var refined_ids: Array[String] = [ResourceConstants.Id.PLANKS, ResourceConstants.Id.CLOTH, ResourceConstants.Id.IRON, ResourceConstants.Id.SHIP_PARTS]
	for rid in refined_ids:
		res[rid] = randi_range(0, 3)


## Apply loaded save data into the human player. Called via GameState.apply_loaded_state.
func apply_loaded_human_state(gs: Dictionary) -> void:
	var human := get_player(HUMAN_ID)
	if not human:
		return
	human.resources.clear()
	for k in gs.get("resources", {}):
		human.resources[k] = gs.resources[k]
	human.langhus_population = gs.get("langhus_population", 3)
	human.active_langhus_slots.clear()
	for slot_id in gs.get("active_langhus_slots", []):
		human.set_slot_active(slot_id, true)
	human.families_from_array(gs.get("families", []), int(gs.get("family_serial", 0)))
	var sc: Dictionary = gs.get("ship_colors", {})
	if not sc.is_empty():
		human.sail_color_1 = sc.get("sail_1", 0)
		human.sail_color_2 = sc.get("sail_2", 0)
		human.top_strake_color = sc.get("top_strake", 0)
		human.stem_ornament_color = sc.get("stem_ornament", 0)
		human.preferred_wood_type = int(sc.get("preferred_wood_type", human.preferred_wood_type))
