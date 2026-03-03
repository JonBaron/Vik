extends Node
## GameEngine domain model (autoload "GameSession"): holds tile world, players, and game session state.
## View layer reads from here; NewGame and SaveSystem read/write this state.

# Tile world (WorldGrid) - created when World scene loads, added as child
var tile_world: Node = null

# Players: 1 human + optional AI. Each entry: { "id": string, "is_human": bool, "name": string }
var players: Array = []

# Set by start screen when user clicks New Game. Default from WorldGrid; set once in start_new_game.
var pending_new_game_grid_size: int = WorldGrid.DEFAULT_GRID_SIZE

# Norse names pool for AI chieftains. Shuffled each new game so names are varied.
const _NORSE_NAMES: Array[String] = [
	"Ulfr", "Björn", "Gunnar", "Sigurðr", "Hákon", "Leifr", "Ragnarr", "Þórr",
	"Óláfr", "Eiríkr", "Ivarr", "Ketill", "Egill", "Helgi", "Sveinn", "Ásmundr",
	"Flóki", "Hallvarðr", "Rúnólfr", "Skúli", "Þorsteinn", "Víðarr", "Yngvarr", "Álvir",
	"Brandr", "Dagfinnr", "Eindriði", "Fróði", "Grímr", "Hrólfr",
]
var _name_pool: Array[String] = []


func get_tile_world() -> Node:
	return tile_world


func set_tile_world(node: Node) -> void:
	tile_world = node
	if GameState:
		GameState.world_grid = tile_world


func clear_tile_world() -> void:
	if GameState and GameState.world_grid == tile_world:
		GameState.world_grid = null
	if tile_world and is_instance_valid(tile_world):
		tile_world.queue_free()
	tile_world = null


## Start a new game: set grid size on tile world, generate world, place one settlement per player, initialize players.
## 4 AI players + 1 human. Call from World when starting new game; tile_world must already exist.
## Expects a node with set_grid_size(), generate_world(), get_land_near_coast_candidates(), set_settlements() (e.g. WorldGrid).
func start_new_game(tile_world_node: Node) -> void:
	if not tile_world_node.has_method("set_grid_size") or not tile_world_node.has_method("generate_world"):
		push_error("GameSession: start_new_game expects a tile world node (set_grid_size, generate_world)")
		return
	set_tile_world(tile_world_node)
	print("GameSession: new game grid size = ", pending_new_game_grid_size)
	tile_world_node.set_grid_size(pending_new_game_grid_size)
	tile_world_node.generate_world()
	var positions := _pick_settlements(tile_world_node, 4)
	_set_players_for_positions(positions, false)
	tile_world_node.set_settlements(positions, 0)
	# Emit after set_settlements so World places langhus at the chosen settlement tile.
	if tile_world_node.has_signal("terrain_generated"):
		tile_world_node.terrain_generated.emit()
	GameState.reset_for_new_game()


## Pick up to `count` settlement positions from land tiles near coast, with progressive radius fallback.
func _pick_settlements(tile_world_node: Node, count: int) -> Array[Vector2i]:
	if not tile_world_node.has_method("get_land_near_coast_candidates") \
			or not tile_world_node.has_method("pick_settlement_positions_from_candidates") \
			or not tile_world_node.has_method("set_settlements"):
		push_warning("GameSession: tile world missing required settlement methods, using center fallback")
		var gs: int = tile_world_node.get("grid_size") if tile_world_node.get("grid_size") != null else WorldGrid.DEFAULT_GRID_SIZE
		var center := Vector2i(gs / 2, gs / 2)
		var fallback: Array[Vector2i] = [center]
		return fallback

	var candidates: Array[Vector2i] = tile_world_node.get_land_near_coast_candidates()
	print("GameSession: land-near-coast candidates = ", candidates.size())

	# Try progressively smaller min_radius until we find enough settlements
	var gs: int = tile_world_node.get("grid_size") if tile_world_node.get("grid_size") != null else WorldGrid.DEFAULT_GRID_SIZE
	var radii: Array[float] = [float(gs) / 3.0, float(gs) / 4.0, float(gs) / 6.0, 3.0, 1.0]
	for r in radii:
		var positions: Array[Vector2i] = tile_world_node.pick_settlement_positions_from_candidates(candidates, count, r)
		if positions.size() >= count:
			print("GameSession: placed %d/%d settlements (min_radius=%.1f)" % [positions.size(), count, r])
			return positions
		if positions.size() > 0:
			print("GameSession: placed %d/%d settlements with min_radius=%.1f, trying lower" % [positions.size(), count, r])

	# Last resort: return as many as possible with radius 1
	var last: Array[Vector2i] = tile_world_node.pick_settlement_positions_from_candidates(candidates, count, 1.0)
	push_warning("GameSession: could only place %d/%d settlements, using %d" % [last.size(), count, last.size()])
	if last.size() == 0:
		var center := Vector2i(gs / 2, gs / 2)
		last.append(center)
	return last


## Set up players array from settlement positions. all_ai=true makes all players AI (observer mode).
func _set_players_for_positions(positions: Array[Vector2i], all_ai: bool = false) -> void:
	players.clear()
	_shuffle_name_pool()
	if all_ai:
		for i in positions.size():
			players.append({"id": "ai_%d" % i, "is_human": false, "name": _next_ai_name()})
		return
	if positions.size() <= 1:
		players.append({"id": "human", "is_human": true, "name": "Spiller"})
		return
	players.append({"id": "human", "is_human": true, "name": "Spiller"})
	for i in range(positions.size() - 1):
		players.append({"id": "ai_%d" % i, "is_human": false, "name": _next_ai_name()})


func _shuffle_name_pool() -> void:
	_name_pool = _NORSE_NAMES.duplicate()
	_name_pool.shuffle()


func _next_ai_name() -> String:
	if _name_pool.is_empty():
		_shuffle_name_pool()
	return _name_pool.pop_back()


## True if the session has at least one human player.
func has_human_player() -> bool:
	for p in players:
		if p.get("is_human", false):
			return true
	return false


## Add an AI player to the session. Call before start_new_game or before first turn.
func add_player(player_id: String, is_human: bool = false) -> void:
	for p in players:
		if p.get("id", "") == player_id:
			return
	players.append({"id": player_id, "is_human": is_human})


## Start a game with only AI players (no human). For observer/simulation mode.
func create_ai_only_session(tile_world_node: Node, ai_count: int = 3) -> void:
	if not tile_world_node.has_method("set_grid_size") or not tile_world_node.has_method("generate_world"):
		push_error("GameSession: create_ai_only_session expects a tile world node")
		return
	set_tile_world(tile_world_node)
	tile_world_node.set_grid_size(pending_new_game_grid_size)
	tile_world_node.generate_world()
	var positions := _pick_settlements(tile_world_node, ai_count)
	_set_players_for_positions(positions, true)
	tile_world_node.set_settlements(positions, -1)
	if tile_world_node.has_signal("terrain_generated"):
		tile_world_node.terrain_generated.emit()
	GameState.reset_for_new_game()
