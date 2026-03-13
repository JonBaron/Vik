extends Control
## In-game minimap: terrain colors, white dots for langhus bases, yellow dots for ships.
## V marker shows camera focus position and look direction.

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


func _process(_delta: float) -> void:
	# Redraw when camera moves so V marker updates
	if world_grid != null and _get_camera_controller() != null:
		queue_redraw()


func _get_camera_controller() -> Node:
	var parent = get_parent()
	if parent:
		parent = parent.get_parent()
		if parent:
			return parent.get_node_or_null("CameraController")
	return null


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
	# V marker: camera focus position and look direction
	_draw_camera_marker(gs, cell_w, cell_h)


func _draw_camera_marker(gs: int, cell_w: float, cell_h: float) -> void:
	var cam_ctrl = _get_camera_controller()
	if cam_ctrl == null or not "focus_point" in cam_ctrl or not "camera" in cam_ctrl:
		return
	var cam_node: Camera3D = cam_ctrl.camera
	if cam_node == null:
		return
	var tile_size: float = world_grid.TILE_SIZE
	var focus: Vector3 = cam_ctrl.focus_point
	var cam_pos: Vector3 = cam_node.global_position
	# World (X,Z) -> minimap screen. grid (x,y) = (wx/tile_size, wz/tile_size)
	# screen: (tx*cell_w, (gs-1-ty)*cell_h)
	var tx: float = clampf(focus.x / tile_size, 0.0, float(gs - 1))
	var ty: float = clampf(focus.z / tile_size, 0.0, float(gs - 1))
	var px: float = tx * cell_w
	var py: float = (gs - 1 - ty) * cell_h
	# Look direction in XZ plane (camera toward focus)
	var dx: float = focus.x - cam_pos.x
	var dz: float = focus.z - cam_pos.z
	var len_sq: float = dx * dx + dz * dz
	if len_sq < 0.01:
		return
	var inv_len: float = 1.0 / sqrt(len_sq)
	# In minimap: +screen_x = +world X, +screen_y = -world Z
	var dir_screen = Vector2(dx * cell_w / tile_size * inv_len, -dz * cell_h / tile_size * inv_len)
	dir_screen = dir_screen.normalized()
	# V shape: tip points in look direction
	var v_len: float = maxf(8.0, minf(cell_w, cell_h) * 1.2)
	var v_width: float = v_len * 0.6
	var tip = Vector2(px, py) + dir_screen * v_len
	var perp = Vector2(-dir_screen.y, dir_screen.x)
	var base_left = Vector2(px, py) - dir_screen * v_len * 0.5 + perp * v_width * 0.5
	var base_right = Vector2(px, py) - dir_screen * v_len * 0.5 - perp * v_width * 0.5
	var pts: PackedVector2Array = [tip, base_left, base_right]
	draw_colored_polygon(pts, Color(1.0, 0.9, 0.2, 0.95))
	draw_polyline(pts, Color(0.2, 0.18, 0.1, 1.0))
