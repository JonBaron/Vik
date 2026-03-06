extends Node
## GameEngine domain model (autoload "GameSession"): holds tile world, players, and game session state.
## View layer reads from here; NewGame and SaveSystem read/write this state.

# Tile world (WorldGrid) - created when World scene loads, added as child
var tile_world: Node = null

# Players: 1 human + optional AI. Each entry: { "id": string, "is_human": bool, "name": string, "color_index": int }
# color_index 0-11 maps to ShipMaterials.TOP_STRAKE_COLORS (used for ship flag, bordgang, etc.)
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
## Player count = (grid_size / 10) - 1 (e.g. 40 → 3). human_index=0 means first player is human.
func start_new_game(tile_world_node: Node) -> void:
	_start_session(tile_world_node, 0)


## Start a game with only AI players (observer/simulation mode). human_index=-1 means no human.
func create_ai_only_session(tile_world_node: Node) -> void:
	_start_session(tile_world_node, -1)


## Shared session start: generate world (settlements placed inside), set players. human_index = which settlement is human (-1 = all AI).
func _start_session(tile_world_node: Node, human_index: int) -> void:
	if not tile_world_node.has_method("set_grid_size") or not tile_world_node.has_method("generate_world"):
		push_error("GameSession: expects a tile world node (set_grid_size, generate_world)")
		return
	set_tile_world(tile_world_node)
	var player_count := maxi(1, (pending_new_game_grid_size / 10) - 1)
	print("GameSession: new game grid size = ", pending_new_game_grid_size, ", players = ", player_count)
	tile_world_node.set_grid_size(pending_new_game_grid_size)
	tile_world_node.generate_world(0, {}, player_count)
	var positions: Array = tile_world_node.settlement_tiles if tile_world_node is WorldGrid else []
	_set_players_for_positions(positions, human_index < 0)
	tile_world_node.set_settlements(positions, human_index)
	if tile_world_node.has_signal("terrain_generated"):
		tile_world_node.terrain_generated.emit()
	GameState.reset_for_new_game()


## Set up players array from settlement positions. all_ai=true makes all players AI (observer mode).
## Each player gets a color_index 0-11 (ShipMaterials.TOP_STRAKE_COLORS) for ship flag, bordgang, etc.
func _set_players_for_positions(positions: Array[Vector2i], all_ai: bool = false) -> void:
	players.clear()
	_shuffle_name_pool()
	var color_indices: Array[int] = []
	for i in 12:
		color_indices.append(i)
	color_indices.shuffle()
	var color_idx: int = 0
	if all_ai:
		for i in positions.size():
			players.append({"id": "ai_%d" % i, "is_human": false, "name": _next_ai_name(), "color_index": color_indices[color_idx % 12]})
			color_idx += 1
		return
	if positions.size() <= 1:
		players.append({"id": "human", "is_human": true, "name": "Spiller", "color_index": color_indices[0]})
		return
	players.append({"id": "human", "is_human": true, "name": "Spiller", "color_index": color_indices[0]})
	color_idx = 1
	for i in range(positions.size() - 1):
		players.append({"id": "ai_%d" % i, "is_human": false, "name": _next_ai_name(), "color_index": color_indices[color_idx % 12]})
		color_idx += 1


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
	players.append({"id": player_id, "is_human": is_human, "color_index": randi() % 12})
