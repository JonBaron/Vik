extends Node3D
## Showcase for the procedural ship generator (ShipGenerator), four modes:
##   "Størrelser" - one ship per size from 1 to 25 rom side by side, new, rowing with a full load
##   "Tilfeldige" - 4x4 grid of random ships (size, age, paint, stripes, ornaments, sail or oars),
##                  smallest first, like ships in an AI game: built light, darker with age
##   "Alder"      - the same new-built 4-rom ship at 0 to 25 years (3x3 grid)
##   "Treverk"    - the same 4-rom ship in every wood finish (3x3 grid), light varnish to black tar
## Seed controls change the variant in every mode. The detailed single-ship view is "Skipstest".

@onready var _camera_controller: CameraController = $CameraController
@onready var _ships: Node3D = $Ships

const SIZES: Array[int] = [1, 2, 3, 4, 5, 6, 8, 10, 12, 15, 20, 25]
const GRID: int = 4
const CELL_X: float = 30.0
const CELL_Z: float = 18.0
const WOOD_ROM: int = 4
const WOOD_CELL: Vector2 = Vector2(15.0, 12.0)
const AGES: Array[int] = [0, 3, 6, 9, 12, 15, 18, 21, 25]
const MAX_AGE: int = 25
const SIDE_GAP: float = 3.0
const LABEL_FONT_SIZE_UI: int = 18

enum Mode { SIZES_MODE, RANDOM_MODE, AGE_MODE, WOOD_MODE }

var _mode: Mode = Mode.SIZES_MODE
var _seed: int = 1
var _sea: MeshInstance3D
var _title: Label
var _seed_label: Label


func _ready() -> void:
	_setup_environment()
	_create_sea()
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
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.48, 0.45, 0.42)
	env.ambient_light_energy = 0.5
	env.ssao_enabled = true
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	$WorldEnvironment.environment = env
	var sun := $DirectionalLight3D as DirectionalLight3D
	sun.rotation_degrees = Vector3(-40, -35, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 220.0


func _create_sea() -> void:
	_sea = MeshInstance3D.new()
	_sea.name = "Sea"
	var plane := PlaneMesh.new()
	plane.size = Vector2(1500.0, 1500.0)
	_sea.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.16, 0.3, 0.38)
	mat.roughness = 0.15
	mat.metallic_specular = 0.6
	_sea.material_override = mat
	add_child(_sea)


# --- Ships ---------------------------------------------------------------------------------------

## Look for a ship like _new_ship_look in GameState gives AI ships: light new wood, own ornaments,
## one paint color with random stripes, flag and sail colors. Uses the global RNG (seeded by the caller).
static func random_look() -> ShipLook:
	var look := ShipLook.create_new()
	look.stem_ornament_seed = randi() & 0x7fffffff
	var n := ShipLook.PAINT_COLOR_COUNT
	look.top_strake_color = randi() % n
	look.stem_ornament_color = look.top_strake_color if randf() < 0.6 else randi() % n
	look.flag_color = randi() % n
	look.sail_color_1 = randi() % n
	look.sail_color_2 = randi() % n
	look.top_strake_stripes = ShipLook.random_stripes(look.top_strake_color)
	return look


## Ship node from rom and look, with oars out and rowing or under sail; holds: barrels shown.
static func build_ship(rom: int, look: ShipLook, rowing: bool, holds: int) -> Node3D:
	var n: int = ShipMaterials.TOP_STRAKE_COLORS.size()
	var flag_color: Color = ShipMaterials.TOP_STRAKE_COLORS[maxi(0, look.flag_color) % n]
	var ship := ShipGenerator.create_ship_from_rom(rom, false, true, false, 7, flag_color, false,
		look.stem_ornament_seed, look.wood_seed, look.wood_type)
	var audio := ship.get_node_or_null("OceanAudio")
	if audio:
		ship.remove_child(audio)
		audio.free()
	ShipAppearance.apply_color_overrides(ship, ShipAppearance.look_overrides(look))
	var oars := ship.find_child("Oars", true, false) as Node3D
	if oars:
		oars.visible = rowing
	var sail := ship.find_child("Sail", true, false) as Node3D
	if sail:
		sail.visible = not rowing
	ShipCrewPlacer.set_rowing(ship, rowing)
	ShipCargoPlacer.show_cargo(ship, holds)
	ship.set_meta("rom", rom)
	return ship


func _clear_ships() -> void:
	for child in _ships.get_children():
		_ships.remove_child(child)
		child.queue_free()


func _rebuild() -> void:
	_clear_ships()
	_seed_label.text = "Seed: %d" % _seed
	seed(_seed)
	match _mode:
		Mode.SIZES_MODE:
			_title.text = "Skipsgenerator – størrelser (1–25 rom, fullt lastet)"
			var depth := _build_sizes()
			_set_camera(Vector3(0, 0, 0), depth * 1.0, 32.0, Vector2(30.0, depth * 0.6), 35.0)
		Mode.RANDOM_MODE:
			_title.text = "Skipsgenerator – tilfeldige skip (minst til størst)"
			_build_random_grid()
			_set_camera(Vector3.ZERO, 85.0, 50.0, Vector2(CELL_X * GRID * 0.5, CELL_Z * GRID * 0.5))
		Mode.AGE_MODE:
			_title.text = "Skipsgenerator – alder (%d rom, nybygd lyst, mørkere hvert år)" % WOOD_ROM
			_build_ages()
			_set_camera(Vector3.ZERO, 42.0, 45.0, WOOD_CELL * 2.0, 15.0)
		Mode.WOOD_MODE:
			_title.text = "Skipsgenerator – treverk (%d rom, lys lakk til svart tjære)" % WOOD_ROM
			_build_wood()
			_set_camera(Vector3.ZERO, 42.0, 45.0, WOOD_CELL * 2.0, 15.0)


## Ships side by side along Z, smallest in front; returns the depth of the row.
func _place_side_by_side(ships: Array[Node3D], texts: Array[String]) -> float:
	var depth := 0.0
	for ship in ships:
		depth += float(ship.get_meta("hull_extent").y) + SIDE_GAP
	var z := -depth * 0.5
	for i in ships.size():
		var beam := float(ships[i].get_meta("hull_extent").y)
		z += beam * 0.5 + SIDE_GAP * 0.5
		ships[i].position = Vector3(0.0, 0.0, z)
		_ships.add_child(ships[i])
		_label(ships[i], texts[i], Vector3(-float(ships[i].get_meta("hull_extent").x) * 0.5 - 1.5, 1.0, 0.0))
		z += beam * 0.5 + SIDE_GAP * 0.5
	return depth


func _build_sizes() -> float:
	var look := random_look()
	var ships: Array[Node3D] = []
	var texts: Array[String] = []
	for rom in SIZES:
		ships.append(build_ship(rom, look, true, rom))
		texts.append(_describe(rom))
	return _place_side_by_side(ships, texts)


func _build_wood() -> void:
	var look := random_look()
	look.top_strake_stripes = []
	for wood_type in ShipLook.WOOD_TYPE_COUNT:
		look.wood_type = wood_type
		var ship := build_ship(WOOD_ROM, look, true, WOOD_ROM)
		ship.position = Vector3((wood_type % 3 - 1) * WOOD_CELL.x, 0.0, (wood_type / 3 - 1) * WOOD_CELL.y)
		_ships.add_child(ship)
		_label(ship, "%d: %s" % [wood_type, ShipLook.wood_type_name(wood_type)], Vector3(0.0, _mast_height(ship) + 0.5, 0.0))


func _build_ages() -> void:
	var look := random_look()
	look.top_strake_stripes = []
	for i in AGES.size():
		var ship := build_ship(WOOD_ROM, look, true, WOOD_ROM)
		ShipAppearance.apply_hull_age(ship, AGES[i])
		ship.set_meta("age_years", AGES[i])
		ship.position = Vector3((i % 3 - 1) * WOOD_CELL.x, 0.0, (i / 3 - 1) * WOOD_CELL.y)
		_ships.add_child(ship)
		_label(ship, "%d år" % AGES[i], Vector3(0.0, _mast_height(ship) + 0.5, 0.0))


func _build_random_grid() -> void:
	var specs: Array = []
	for i in GRID * GRID:
		specs.append({"rom": randi_range(1, 15), "look": random_look(), "rowing": randf() < 0.5,
			"age": randi_range(0, MAX_AGE)})
	specs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.rom < b.rom)
	for i in specs.size():
		var s: Dictionary = specs[i]
		var holds := randi_range(0, s.rom)
		var ship := build_ship(s.rom, s.look, s.rowing, holds)
		ShipAppearance.apply_hull_age(ship, s.age)
		ship.set_meta("age_years", s.age)
		ship.position = Vector3(((i % GRID) - (GRID - 1) * 0.5) * CELL_X, 0.0, ((i / GRID) - (GRID - 1) * 0.5) * CELL_Z)
		_ships.add_child(ship)
		var dims := ShipGenerator.get_ship_dimensions_from_rom(s.rom)
		_label(ship, "%d: %s, %d rom\n%d år, %s, %d/%d tønner" % [i + 1, ShipGenerator.get_ship_type_name(dims.length), s.rom,
			s.age, "årer" if s.rowing else "seil", holds, s.rom],
			Vector3(0.0, _mast_height(ship) + 0.5, 0.0))


func _describe(rom: int) -> String:
	var dims := ShipGenerator.get_ship_dimensions_from_rom(rom)
	return "%s – %d rom, %.1f m, %d mann" % [ShipGenerator.get_ship_type_name(dims.length), rom, dims.length,
		ShipCrewSpec.crew(rom)]


func _mast_height(ship: Node3D) -> float:
	var top := 0.0
	for mi in ship.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh and m.is_visible_in_tree():
			var aabb: AABB = ship.global_transform.affine_inverse() * m.global_transform * m.get_aabb() \
				if m.is_inside_tree() else m.transform * m.get_aabb()
			top = maxf(top, aabb.end.y)
	return clampf(top, 2.0, 30.0)


func _label(ship: Node3D, text: String, at: Vector3) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 16
	label.pixel_size = 0.001
	label.fixed_size = true
	label.outline_size = 5
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	if at.x < 0.0:
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	label.position = at
	ship.add_child(label)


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
	for m in [[Mode.SIZES_MODE, "Størrelser"], [Mode.RANDOM_MODE, "Tilfeldige"], [Mode.AGE_MODE, "Alder"], [Mode.WOOD_MODE, "Treverk"]]:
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


func _set_camera(focus: Vector3, distance: float, pitch: float, bounds: Vector2, yaw: float = 0.0) -> void:
	_camera_controller.set_pan_bounds(-bounds.x, bounds.x, -bounds.y, bounds.y)
	_camera_controller.min_distance = 4.0
	_camera_controller.max_distance = 240.0
	_camera_controller.focus_on(focus)
	_camera_controller.distance = distance
	_camera_controller.pitch = pitch
	_camera_controller.yaw = yaw


func _go_to_start_screen() -> void:
	get_tree().change_scene_to_file("res://start_screen/start_screen.tscn")


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_go_to_start_screen()
