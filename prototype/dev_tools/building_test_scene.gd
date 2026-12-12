extends Node3D
## Test scene for the procedural building generators, three modes:
##   "Byggemåter"  - laftet stue, stolpebygd langhus, plankestavhus, leirklint hus, naust and bur on
##                   stone pads; front row on flat ground, back row on sloping ground (dry-stone
##                   foundations and earthfast walls follow the terrain)
##   "Tilfeldige"  - 4x4 grid of random buildings (BuildingGenerator: function + method), smallest first
##   "Gårdstun"    - SettlementGenerator farmyard on a hill by the sea; "+"/"−" add or remove a
##                   building while keeping the others where they are
##   "Arbeidsområder" - field, logging site, sheepfold, bog iron and the boatwright's yard,
##                   small in front and the larger step behind
## Seed controls change the variant in every mode.

@onready var _camera_controller: CameraController = $CameraController
@onready var _buildings: Node3D = $Buildings

const GRID: int = 4
const CELL: float = 26.0
const LABEL_FONT_SIZE_UI: int = 18
const ROOF_NAMES: Dictionary = {"turf": "torvtak", "board": "bordtak", "thatch": "stråtak"}
const FUNCTION_NAMES: Dictionary = {"langhus": "Langhus", "stue": "Stue", "bur": "Bur", "smie": "Smie",
	"fjos": "Fjøs", "naust": "Naust"}
const SHOWCASE_X: float = 27.0
const SLOPE_START_Z: float = 4.0

## [label, method, params] for the "Byggemåter" mode
const SHOWCASE: Array = [
	["Laftet stue", "laft", {"length": 8.5, "width": 6.2, "wall_height": 2.3, "foundation": "drystone"}],
	["Stolpebygd langhus", "post", {"length": 20.0, "width": 8.0, "wall_height": 2.0, "fill": "planks",
		"base": "earthfast", "inner_posts": "yes", "roof_pitch_deg": 34.0, "door_offset": -0.2, "post_spacing": 2.8}],
	["Plankestavhus", "post", {"length": 9.0, "width": 5.6, "fill": "planks", "base": "sill",
		"foundation": "drystone", "roof_type": "board"}],
	["Leirklint hus", "post", {"length": 10.0, "width": 5.8, "fill": "wattle", "base": "earthfast",
		"roof_type": "thatch", "roof_pitch_deg": 42.0, "eave_overhang": 0.6}],
	["Naust", "post", {"length": 10.0, "width": 5.6, "wall_height": 2.1, "fill": "planks", "base": "sill",
		"foundation": "pads", "foundation_height": 0.15, "roof_type": "board", "roof_pitch_deg": 32.0,
		"door_wall": "gable", "door_width": 3.4, "door_height": 1.9, "smoke_louvre": false}],
	["Bur på steinpunkter", "laft", {"length": 4.5, "width": 3.8, "wall_height": 2.0, "log_diameter": 0.22,
		"smoke_louvre": false, "foundation": "pads", "foundation_height": 0.5, "roof_type": "board"}],
]

enum Mode { SHOWCASE_MODE, RANDOM_MODE, FARMYARD_MODE, WORK_MODE }

const WORK_KINDS: Array[String] = ["aker", "hogst", "sauekve", "myrmalm", "batplass"]
const WORK_NAMES: Dictionary = {"aker": "Åker", "hogst": "Hogstplass", "sauekve": "Sauekve", "myrmalm": "Myrmalm", "batplass": "Båtbygger"}

var _mode: Mode = Mode.SHOWCASE_MODE
var _seed: int = 1
var _farm_count: int = 6
var _farm: Array = []
var _ground_node: Node3D = null
var _title: Label
var _seed_label: Label
var _farm_box: HBoxContainer


func _ready() -> void:
	_setup_environment()
	_create_ui()
	_rebuild()


func _setup_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.4, 0.6, 0.9)
	sky_mat.sky_horizon_color = Color(0.7, 0.8, 0.95)
	sky_mat.ground_bottom_color = Color(0.2, 0.25, 0.3)
	sky_mat.ground_horizon_color = Color(0.5, 0.55, 0.6)
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.ssao_enabled = true
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	$WorldEnvironment.environment = env
	var sun := $DirectionalLight3D as DirectionalLight3D
	sun.rotation_degrees = Vector3(-40, -35, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 220.0


# --- Ground --------------------------------------------------------------------------------------

## Flat in front (z < SLOPE_START_Z), rising and slightly rolling behind.
static func showcase_ground(x: float, z: float) -> float:
	if z < SLOPE_START_Z:
		return 0.0
	var t := z - SLOPE_START_Z
	return t * 0.07 + sin(x * 0.15) * 0.25 * smoothstep(0.0, 6.0, t)


## Gently rolling land sloping down to the sea towards +X (water level 0).
static func farm_ground(x: float, z: float) -> float:
	var land := 2.4 + sin(x * 0.09) * cos(z * 0.07) * 0.4 - z * z * 0.0004
	return land - maxf(0.0, x - 15.0) * 0.075 - maxf(0.0, -x - 35.0) * 0.1


func _ground_fn() -> Callable:
	match _mode:
		Mode.SHOWCASE_MODE: return showcase_ground
		Mode.FARMYARD_MODE: return farm_ground
	return BuildingSite.flat()


func _create_ground(extent: Vector2, water: bool) -> void:
	if _ground_node:
		remove_child(_ground_node)
		_ground_node.queue_free()
	_ground_node = Node3D.new()
	_ground_node.name = "Ground"
	add_child(_ground_node)
	var fn := _ground_fn()
	var step := 1.0
	var nx := int(extent.x * 2.0 / step)
	var nz := int(extent.y * 2.0 / step)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var grass := Color(0.36, 0.42, 0.24)
	var sand := Color(0.55, 0.5, 0.38)
	for i in nx:
		for k in nz:
			var quad: Array[Vector3] = []
			for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var x := -extent.x + (i + c.x) * step
				var z := -extent.y + (k + c.y) * step
				quad.append(Vector3(x, float(fn.call(x, z)), z))
			for idx in [0, 1, 2, 0, 2, 3]:
				var v: Vector3 = quad[idx]
				st.set_color(grass.lerp(sand, clampf(1.0 - v.y * 1.5, 0.0, 1.0)) if water else grass)
				st.add_vertex(v)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	mi.material_override = mat
	_ground_node.add_child(mi)
	if water:
		var sea := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = extent * 2.0
		sea.mesh = plane
		var wm := StandardMaterial3D.new()
		wm.albedo_color = Color(0.16, 0.3, 0.38)
		wm.roughness = 0.15
		wm.metallic_specular = 0.6
		sea.material_override = wm
		_ground_node.add_child(sea)


# --- Modes ----------------------------------------------------------------------------------------

func _clear_buildings() -> void:
	for child in _buildings.get_children():
		_buildings.remove_child(child)
		child.queue_free()


func _rebuild() -> void:
	_clear_buildings()
	_farm_box.visible = _mode == Mode.FARMYARD_MODE
	_seed_label.text = "Seed: %d" % _seed
	match _mode:
		Mode.SHOWCASE_MODE:
			_title.text = "Bygningstest – byggemåter (foran: flat grunn, bak: skrå grunn)"
			_create_ground(Vector2(SHOWCASE_X * 3.6, 45.0), false)
			_build_showcase()
			_set_camera(Vector3(0, 2, 2), 150.0, 34.0, Vector2(SHOWCASE_X * 3.6, 45.0))
		Mode.RANDOM_MODE:
			_title.text = "Bygningstest – tilfeldige bygninger (minst til størst)"
			_create_ground(Vector2(CELL * GRID * 0.5 + 20.0, CELL * GRID * 0.5 + 20.0), false)
			_build_random_grid()
			_set_camera(Vector3(0, 2, 0), 115.0, 42.0, Vector2.ONE * (CELL * GRID * 0.5 + 10.0))
		Mode.FARMYARD_MODE:
			_create_ground(Vector2(80.0, 80.0), true)
			_build_farm(false)
			_set_camera(Vector3(0, 3, 0), 95.0, 45.0, Vector2(70.0, 70.0))
		Mode.WORK_MODE:
			_title.text = "Bygningstest – arbeidsområder (foran: lite, bak: stort steg)"
			_create_ground(Vector2(70.0, 40.0), false)
			_build_work_areas()
			_set_camera(Vector3(0, 1, 2), 78.0, 46.0, Vector2(70.0, 40.0))


func _build_showcase() -> void:
	var fn := _ground_fn()
	for row in 2:
		var z := -14.0 if row == 0 else 18.0
		for i in SHOWCASE.size():
			var entry: Array = SHOWCASE[i]
			var p: Dictionary = (entry[2] as Dictionary).duplicate()
			p.seed = _seed * 31 + i
			var at := Vector3((i - (SHOWCASE.size() - 1) * 0.5) * SHOWCASE_X, 0.0, z)
			var q := BuildingGenerator.validated(entry[1], p)
			var world_ground := func(x: float, zz: float) -> float: return float(fn.call(at.x + x, at.z + zz))
			var site := BuildingSite.evaluate(world_ground, q.length, q.width)
			var node := BuildingGenerator.generator_build(entry[1], p, BuildingSite.relative(world_ground, site.origin_y))
			node.position = Vector3(at.x, site.origin_y, at.z)
			_buildings.add_child(node)
			var extra := "" if site.ok else "\n(for bratt: %.1f m fall)" % site.drop
			_label(node, "%s\n%s%s" % [entry[0], _describe(entry[1], q), extra])


func _build_random_grid() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed
	var specs: Array = []
	var functions := BuildingGenerator.FUNCTIONS.keys()
	for i in GRID * GRID:
		var function: String = functions[rng.randi() % functions.size()]
		specs.append(BuildingGenerator.params(function, rng.randi()))
	specs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.params.length) * float(a.params.width) < float(b.params.length) * float(b.params.width))
	var origin := -CELL * (GRID - 1) * 0.5
	for i in specs.size():
		var s: Dictionary = specs[i]
		var node := BuildingGenerator.generator_build(s.method, s.params)
		node.position = Vector3(origin + (i % GRID) * CELL, 0.0, origin + (i / GRID) * CELL)
		_buildings.add_child(node)
		var q := BuildingGenerator.validated(s.method, s.params)
		_label(node, "%d: %s %.1f × %.1f m\n%s" % [i + 1, FUNCTION_NAMES[s.function], q.length, q.width, _describe(s.method, q)])


## keep: extend or shrink the current layout instead of starting over.
func _build_farm(keep: bool) -> void:
	var fn := _ground_fn()
	if keep and _farm_count > _farm.size():
		_farm = SettlementGenerator.layout(_seed, _farm_count, fn, 0.0, Vector2.ZERO, _farm)
	elif keep:
		_farm = _farm.slice(0, _farm_count)
	else:
		_farm = SettlementGenerator.layout(_seed, _farm_count, fn, 0.0)
	var root := SettlementGenerator.build_nodes(_farm, fn)
	_buildings.add_child(root)
	for node in root.get_children():
		var e: Dictionary = _farm[int(String(node.name).get_slice("_", 1))]
		_label(node, "%s\n%s" % [FUNCTION_NAMES[e.function], _describe(e.method, BuildingGenerator.validated(e.method, e.params))])
	var failed := _farm.filter(func(e: Dictionary) -> bool: return not e.ok)
	_title.text = "Bygningstest – gårdstun (%d bygninger%s)" % [_farm.size() - failed.size(),
		"" if failed.is_empty() else ", %d fikk ikke plass" % failed.size()]


func _build_work_areas() -> void:
	for row in 2:
		var capacity := 1 if row == 0 else 2
		var z := -14.0 if row == 0 else 16.0
		for i in WORK_KINDS.size():
			var kind: String = WORK_KINDS[i]
			var at := Vector3((i - 2) * 16.0, 0.0, z)
			_place_work_area(kind, capacity, at)
	# Third row: one field through the year (winter → summer → harvest stub).
	var season_phases: Array[int] = [1, 4, 7]
	var season_names: Array[String] = ["vinterstubb", "sommer", "innhøsting"]
	for i in season_phases.size():
		var at := Vector3((i - 1) * 16.0, 0.0, 36.0)
		var node := _place_work_area("aker", 1, at, season_phases[i])
		_label(node, "Åker\n%s" % season_names[i])


func _place_work_area(kind: String, capacity: int, at: Vector3, phase: int = -1) -> Node3D:
	var world_ground := func(x: float, z: float) -> float:
		return showcase_ground(at.x + x, at.z + z)
	var node: Node3D
	if kind == "batplass":
		var site := BuildingSite.evaluate(world_ground, 10.0, 5.4)
		node = BuildingGenerator.build("naust", _seed + capacity, {"length": 10.0, "width": 5.4, "door_wall": "gable"},
			BuildingSite.relative(world_ground, site.origin_y))
		node.position = Vector3(at.x, site.origin_y, at.z)
		WorkArea.attach_boatyard(node, _seed + capacity)
	else:
		var use_phase := phase if phase >= 0 else (4 if capacity == 1 else 7)
		node = WorkArea.build(kind, _seed + capacity * 17, capacity, world_ground, use_phase)
		node.position = at
	_buildings.add_child(node)
	if phase < 0:
		var step := "lite" if capacity == 1 else "stort"
		_label(node, "%s\n%s" % [WORK_NAMES[kind], step])
	return node


func _describe(method: String, q: Dictionary) -> String:
	var how := "laft"
	if method == "post":
		how = "%s, %s" % ["planker" if q.fill == "planks" else "flettverk/leire",
			"jordgravd" if q.base == "earthfast" else "svill"]
	var found: String = {"drystone": "tørrmur", "pads": "steinpunkter", "none": "ingen mur"}[q.get("foundation", "none")]
	return "%s, %s, %s" % [how, ROOF_NAMES[q.roof_type], found]


func _label(building: Node3D, text: String) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 16
	label.pixel_size = 0.001
	label.fixed_size = true
	label.outline_size = 5
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.position = Vector3(0.0, float(building.get_meta("ridge_height")) + 1.5, 0.0)
	building.add_child(label)


# --- UI and camera ---------------------------------------------------------------------------------

func _create_ui() -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	var container := Control.new()
	container.set_anchors_preset(Control.PRESET_FULL_RECT)
	container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	canvas.add_child(container)

	_title = Label.new()
	_title.position = Vector2(20, 20)
	_title.add_theme_font_size_override("font_size", LABEL_FONT_SIZE_UI)
	container.add_child(_title)

	var bar := HBoxContainer.new()
	bar.position = Vector2(20, 56)
	bar.add_theme_constant_override("separation", 8)
	container.add_child(bar)
	for m in [[Mode.SHOWCASE_MODE, "Byggemåter"], [Mode.RANDOM_MODE, "Tilfeldige"], [Mode.FARMYARD_MODE, "Gårdstun"], [Mode.WORK_MODE, "Arbeidsområder"]]:
		bar.add_child(_button(m[1], func():
			_mode = m[0]
			_rebuild()))
	bar.add_child(VSeparator.new())
	bar.add_child(_button("◀", func():
		_seed = maxi(1, _seed - 1)
		_rebuild()))
	_seed_label = Label.new()
	bar.add_child(_seed_label)
	bar.add_child(_button("▶", func():
		_seed += 1
		_rebuild()))
	bar.add_child(_button("Regenerer", func():
		_seed = randi() % 100000 + 1
		_rebuild()))

	_farm_box = HBoxContainer.new()
	_farm_box.position = Vector2(20, 96)
	_farm_box.add_theme_constant_override("separation", 8)
	container.add_child(_farm_box)
	_farm_box.add_child(_button("− bygning", func(): _change_farm(-1)))
	_farm_box.add_child(_button("+ bygning", func(): _change_farm(1)))

	var help := Label.new()
	help.text = "Kamera som i verden (WASD/piler, Q/E, R/F, Z/X, hjul, MMB/RMB) | ESC – Tilbake"
	help.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	help.position = Vector2(20, -40)
	help.add_theme_font_size_override("font_size", LABEL_FONT_SIZE_UI)
	container.add_child(help)

	var close_btn := Button.new()
	close_btn.text = "Lukk"
	close_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	close_btn.offset_left = -90
	close_btn.offset_top = 10
	close_btn.offset_right = -10
	close_btn.offset_bottom = 50
	close_btn.focus_mode = Control.FOCUS_NONE
	close_btn.pressed.connect(_go_to_start_screen)
	container.add_child(close_btn)


func _button(text: String, action: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	return b


func _change_farm(delta: int) -> void:
	var n := clampi(_farm_count + delta, 2, 10)
	if n == _farm_count or _mode != Mode.FARMYARD_MODE:
		return
	_farm_count = n
	_clear_buildings()
	_build_farm(true)


func _set_camera(focus: Vector3, distance: float, pitch: float, bounds: Vector2) -> void:
	_camera_controller.set_pan_bounds(-bounds.x, bounds.x, -bounds.y, bounds.y)
	_camera_controller.min_distance = 6.0
	_camera_controller.max_distance = 240.0
	_camera_controller.focus_on(focus)
	_camera_controller.distance = distance
	_camera_controller.pitch = pitch
	_camera_controller.yaw = 20.0


func _go_to_start_screen() -> void:
	get_tree().change_scene_to_file("res://start_screen/start_screen.tscn")


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_go_to_start_screen()
