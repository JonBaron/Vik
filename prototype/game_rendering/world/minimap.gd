extends Control
## In-game minimap: terrain colors, white dots for langhus bases, yellow dots for ships.

var world_grid: WorldGrid = null:
	set(v):
		if world_grid != null and world_grid.terrain_generated.is_connected(_on_terrain_generated):
			world_grid.terrain_generated.disconnect(_on_terrain_generated)
		world_grid = v
		if world_grid != null:
			world_grid.terrain_generated.connect(_on_terrain_generated)
		queue_redraw()


func _ready() -> void:
	if GameState:
		GameState.unit_moved.connect(_on_unit_moved)
		GameState.turn_advanced.connect(_on_turn_advanced)


func _on_unit_moved(_unit: Dictionary, _old: Vector2i, _new: Vector2i) -> void:
	queue_redraw()


func _on_turn_advanced(_tick: int, _season: int) -> void:
	queue_redraw()


# Same terrain colors as tile_world_map_test_scene (no text/borders)
const _TERRAIN_COLORS: Dictionary = {
	"deep_sea": Color(0.05, 0.12, 0.35),
	"coast": Color(0.25, 0.45, 0.65),
	"hard_wood_forest": Color(0.12, 0.35, 0.18),
	"soft_wood_forest": Color(0.18, 0.42, 0.22),
	"bog": Color(0.38, 0.35, 0.30),
	"meadow": Color(0.45, 0.62, 0.35),
	"farmland": Color(0.72, 0.62, 0.42),
	"rocks": Color(0.45, 0.45, 0.48),
}


func _on_terrain_generated() -> void:
	queue_redraw()


func _draw() -> void:
	if world_grid == null or world_grid.terrain.is_empty():
		return
	var gs = world_grid.grid_size
	var w = size.x
	var h = size.y
	var cell_w = w / float(gs)
	var cell_h = h / float(gs)
	# Draw so minimap matches 3D view: grid (x,y) -> world (X,Z). Camera looks with +Z "up" on screen,
	# so we flip Y: minimap screen y = (gs-1-y)*cell_h so grid y=0 is bottom, grid y=gs-1 is top.
	for x in range(gs):
		for y in range(gs):
			var terrain_id = world_grid.terrain[x][y]
			var col: Color = _TERRAIN_COLORS[terrain_id] if terrain_id in _TERRAIN_COLORS else Color(0.3, 0.3, 0.3)
			var screen_y = (gs - 1 - y) * cell_h
			var rect = Rect2(x * cell_w, screen_y, cell_w, cell_h)
			draw_rect(rect, col)
	var dot_r = maxf(3.0, minf(cell_w, cell_h) * 0.4)
	# Hvit prikk for alle langhus-baser (settlements)
	for sc in world_grid.settlement_tiles:
		if sc.x >= 0 and sc.x < gs and sc.y >= 0 and sc.y < gs:
			var cx = (sc.x + 0.5) * cell_w
			var cy = (gs - 1 - sc.y + 0.5) * cell_h
			draw_arc(Vector2(cx, cy), dot_r, 0.0, TAU, 24, Color.WHITE, -1.0)
			draw_arc(Vector2(cx, cy), dot_r, 0.0, TAU, 24, Color(0.15, 0.15, 0.25), 1.5)
	# Gul prikk for hvert skip
	if GameState:
		for ai in GameState.ai_players:
			for unit in ai.get("units", []):
				var pos: Vector2i = unit.get("tile_pos", Vector2i(-1, -1))
				if pos.x >= 0 and pos.x < gs and pos.y >= 0 and pos.y < gs:
					var cx = (pos.x + 0.5) * cell_w
					var cy = (gs - 1 - pos.y + 0.5) * cell_h
					draw_arc(Vector2(cx, cy), dot_r * 0.8, 0.0, TAU, 24, Color.YELLOW, -1.0)
					draw_arc(Vector2(cx, cy), dot_r * 0.8, 0.0, TAU, 24, Color(0.2, 0.18, 0.1), 1.0)
