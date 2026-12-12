class_name TeaserWorld
extends Node3D
## Live backdrop for the start screen: a small farm built with the real world generator, stripped of
## everything interactive (scripts, collision, labels, viewports). A new world is generated every time
## the start screen opens. With USE_CACHE the first one is saved in user:// and reused instead, so
## starts only load meshes and materials; bump CACHE_VERSION when terrain, buildings or people change look.

signal shown

## Off for now (#48): a fresh world on every visit to the start screen.
const USE_CACHE := false
const CACHE_VERSION := 6
## Many random worlds put the farm near the map edge; try this many seeds, then use FALLBACK_SEED.
const MAX_SEED_ATTEMPTS := 8
const FALLBACK_SEED := 4
## Extra metres above the default ocean crest so the menu farm stays dry when waves peak (#168).
const DRY_YARD_MARGIN := 0.35
const CACHE_DIR := "user://teaser"
const GRID_SIZE := 16
## Wider orbit so a level-5 farm with workplaces stays in frame (#211).
const ORBIT_RADIUS := 72.0
const ORBIT_HEIGHT := 22.0
const ORBIT_SPEED := 0.035  # radians per second
const LOOK_HEIGHT := 5.0
## The orbit is raised so the camera clears the land (and its trees) it passes over on the way round.
const TREE_CLEARANCE := 26.0  # tallest trees: 18 m billboard height × 1.3
const SUMMER_PHASE := 4  # SeasonPhase: early summer

@onready var camera: Camera3D = $Camera3D

var content: Node3D = null
var _focus := Vector3.ZERO
var _camera_y := 0.0
var _angle := 0.6


static func cache_path() -> String:
	return "%s/teaser_world_v%d.scn" % [CACHE_DIR, CACHE_VERSION]


func _process(delta: float) -> void:
	if content == null:
		return
	_angle += delta * ORBIT_SPEED
	_place_camera()
	TeaserPassingShips.advance(content, delta)


## Build a new teaser (or, with USE_CACHE, load the cached one). Emits `shown` once content is in the scene.
func start() -> void:
	var loaded: Node3D = await _load_cached() if USE_CACHE else null
	if loaded == null:
		loaded = await build_random()
		if USE_CACHE:
			save_cache(loaded)
	_show(loaded)


func _show(node: Node3D) -> void:
	content = node
	if node.get_parent() != self:
		add_child(node)
	_focus = node.get_meta("focus", Vector3.ZERO)
	_camera_y = node.get_meta("camera_y", _focus.y + ORBIT_HEIGHT)
	_place_camera()
	camera.make_current()
	shown.emit()


func _place_camera() -> void:
	camera.position = Vector3(_focus.x + cos(_angle) * ORBIT_RADIUS, _camera_y, _focus.z + sin(_angle) * ORBIT_RADIUS)
	camera.look_at(_focus + Vector3.UP * LOOK_HEIGHT)


func _load_cached() -> Node3D:
	var path := cache_path()
	if not ResourceLoader.exists(path):
		return null
	if ResourceLoader.load_threaded_request(path) != OK:
		return null
	while ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		await get_tree().process_frame
	var packed := ResourceLoader.load_threaded_get(path) as PackedScene
	if packed == null or not packed.can_instantiate():
		push_warning("TeaserWorld: cache unreadable, rebuilding")
		DirAccess.remove_absolute(path)
		return null
	return packed.instantiate() as Node3D


## A farm from a random seed, with the farm well inside the map so the orbit stays over land and sea.
func build_random() -> Node3D:
	for attempt in MAX_SEED_ATTEMPTS:
		var node := await build(randi_range(1, 0x7fffffff))
		if is_centered(node) and is_dry_yard(node):
			return node
		node.free()
	return await build(FALLBACK_SEED)


static func is_centered(node: Node3D) -> bool:
	if not node.has_meta("focus"):
		return false
	var focus: Vector3 = node.get_meta("focus")
	var probe := WorldGrid.new()
	var span := GRID_SIZE * probe.TILE_SIZE
	probe.free()
	return focus.x > span * 0.25 and focus.x < span * 0.75 and focus.z > span * 0.25 and focus.z < span * 0.75


## True when the showcase farm sits above the default wave crest (#168 / #165).
static func is_dry_yard(node: Node3D) -> bool:
	return float(node.get_meta("yard_clearance", -INF)) >= DRY_YARD_MARGIN


## Rest surface + default WaveModel peak displacement.
static func ocean_crest() -> float:
	return WaveModel.WATER_LEVEL + WaveModel.SURFACE_OFFSET + WaveModel.new().height


## Lowest tile in the 3×3 minus the ocean crest. Positive means the yard stays dry at peak waves.
static func yard_clearance(grid: WorldGrid, center: Vector2i) -> float:
	var lowest := INF
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			lowest = minf(lowest, grid.get_height_at(center + Vector2i(dx, dy)))
	return lowest - ocean_crest()


## Generate the farm with the game's own world, terrain and settlement builders.
## Uses the shared session for the duration, then leaves it as the start screen found it.
func build(world_seed: int) -> Node3D:
	var build_root := Node3D.new()
	build_root.name = "TeaserContent"
	add_child(build_root)

	var grid := WorldGrid.new()
	grid.name = "TeaserTileWorld"
	GameSession.add_child(grid)
	grid.set_grid_size(GRID_SIZE)
	grid.generate_world(world_seed, {}, 1)
	GameSession.setup_for_custom_world(grid, 0)
	_found_shown_farm(grid)

	var terrain := TerrainRenderer.new()
	terrain.name = "TerrainRenderer"
	terrain.world_grid_path = NodePath()
	build_root.add_child(terrain)
	terrain.world_grid = grid
	await terrain.generate_terrain()
	terrain.apply_season(SUMMER_PHASE, false)

	var markers := WorldSettlementMarkers.new()
	markers.rebuild(build_root, grid, terrain)
	var village := WorldVillagePeople.new()
	village.setup(build_root, terrain)
	village.rebuild(grid)
	var focus := Vector3.ZERO
	if markers.langhus_marker:
		focus = markers.langhus_marker.global_position
		build_root.set_meta("focus", focus)
		build_root.set_meta("camera_y", orbit_camera_y(terrain.height_field, focus))
	var farm_tile: Vector2i = grid.get_settlement_tile(0)
	if farm_tile.x >= 0:
		build_root.set_meta("yard_clearance", yard_clearance(grid, farm_tile))
	TeaserPassingShips.spawn(build_root, terrain, focus, world_seed)
	await get_tree().process_frame

	remove_child(build_root)
	_strip(build_root)
	add_child(build_root)

	GameSession.players.clear()
	GameSession.clear_tile_world()
	GameState.players.rebuild_from_session()
	return build_root


## The menu picture is one established farm. A new game still starts at sea; this only places the
## farm the camera orbits, through the same command as play.
static func _found_shown_farm(grid: WorldGrid) -> void:
	GameState.spawn_starter_boats()
	var sites := SettlementSite.packed_centers(grid)
	var ships := GameState.get_player_ships(0)
	if sites.is_empty() or ships.is_empty():
		return
	var owner := GameState.get_player(GameState.get_player_id_at_index(0))
	if owner == null:
		return
	var ordered: Array[Vector2i] = []
	var mid := float(grid.grid_size) * 0.5
	for center in sites:
		var inside := center.x > grid.grid_size * 0.25 and center.x < grid.grid_size * 0.75 \
			and center.y > grid.grid_size * 0.25 and center.y < grid.grid_size * 0.75
		if inside:
			ordered.append(center)
	if ordered.is_empty():
		ordered = sites
	## Prefer a dry terrace over wave crest, then closer to map centre (#168).
	ordered.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var ca := yard_clearance(grid, a)
		var cb := yard_clearance(grid, b)
		var dry_a := ca >= DRY_YARD_MARGIN
		var dry_b := cb >= DRY_YARD_MARGIN
		if dry_a != dry_b:
			return dry_a
		if not is_equal_approx(ca, cb):
			return ca > cb
		var da := Vector2(float(a.x) + 0.5 - mid, float(a.y) + 0.5 - mid).length_squared()
		var db := Vector2(float(b.x) + 0.5 - mid, float(b.y) + 0.5 - mid).length_squared()
		return da < db)
	for center in ordered:
		var landings := SettlementSite.open_landings(grid, center)
		if landings.is_empty():
			continue
		ships[0].tile_pos = landings[0]
		ships[0].docked = false
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				owner.exploration.reveal(grid, center + Vector2i(dx, dy), 0)
		owner.exploration.reveal(grid, landings[0], 1)
		if GameState.perform_action(owner.id, "found_settlement", {"ship_id": ships[0].id, "center": center}):
			TeaserFarmFixture.apply(owner.id)
			return


## Camera height for the whole orbit: ORBIT_HEIGHT above the farm, or higher where the land between
## the farm and the orbit rises so the view would pass through hills or trees.
static func orbit_camera_y(heights: TerrainHeightField, focus: Vector3) -> float:
	var y := focus.y + ORBIT_HEIGHT
	for i in 48:
		var dir := Vector2.from_angle(TAU * i / 48.0)
		for r: float in [0.5, 0.7, 0.85, 1.0]:
			var p := Vector2(focus.x, focus.z) + dir * ORBIT_RADIUS * r
			y = maxf(y, maxf(0.0, heights.height_at(p.x, p.y)) + TREE_CLEARANCE)
	return y


func save_cache(node: Node3D) -> void:
	DirAccess.make_dir_recursive_absolute(CACHE_DIR)
	for file in DirAccess.get_files_at(CACHE_DIR):
		DirAccess.remove_absolute("%s/%s" % [CACHE_DIR, file])
	_own(node, node)
	var packed := PackedScene.new()
	if packed.pack(node) != OK:
		push_warning("TeaserWorld: could not pack teaser")
		return
	var err := ResourceSaver.save(packed, cache_path(), ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		push_warning("TeaserWorld: could not save cache (%d)" % err)


## Keep only what draws: no scripts, input, physics, text, cameras, sound or viewports.
static func _strip(node: Node) -> void:
	for child in node.get_children():
		if _is_interactive(child):
			node.remove_child(child)
			child.free()
		else:
			_strip(child)
	if node is GeometryInstance3D:
		_drop_viewport_textures(node as GeometryInstance3D)
	if node.get_script() != null:
		node.set_script(null)


static func _is_interactive(node: Node) -> bool:
	return node is CollisionObject3D or node is CollisionShape3D or node is Label3D \
		or node is Camera3D or node is Viewport or node is AudioStreamPlayer3D \
		or node is AudioListener3D or node is Timer or node is Control


## Water binds the live reflection viewport; it does not exist in the teaser.
static func _drop_viewport_textures(geometry: GeometryInstance3D) -> void:
	var mat := geometry.material_override as ShaderMaterial
	if mat == null or mat.shader == null:
		return
	for uniform in mat.shader.get_shader_uniform_list():
		var uniform_name: String = uniform.name
		if mat.get_shader_parameter(uniform_name) is ViewportTexture:
			mat.set_shader_parameter(uniform_name, null)
	if mat.get_shader_parameter("has_reflection_texture") != null:
		mat.set_shader_parameter("has_reflection_texture", false)


static func _own(node: Node, owner_node: Node) -> void:
	for child in node.get_children():
		child.owner = owner_node
		child.scene_file_path = ""
		_own(child, owner_node)
